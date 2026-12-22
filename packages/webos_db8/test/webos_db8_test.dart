// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:test/test.dart';
import 'package:webos_db8/webos_db8.dart';
import 'package:webos_luna/webos_luna.dart';

class _FakeLuna implements Luna {
  final calls = <(String, Json)>[];
  final replies = <Json>[];
  final watches = <StreamController<Json>>[];

  @override
  Future<Json> call(String uri, Json payload) async {
    calls.add((uri, payload));
    return replies.removeAt(0);
  }

  @override
  Stream<Json> subscribe(String uri, Json payload) {
    calls.add((uri, payload));
    watches.add(StreamController());
    return watches.last.stream;
  }
}

Json page(List<int> numbers, {String? next, int? count}) => {
  'returnValue': true,
  'results': [
    for (final n in numbers) {'_id': '$n'},
  ],
  'next': ?next,
  'count': ?count,
};

const denied = {
  'returnValue': false,
  'errorCode': -3963,
  'errorText': 'db: permission denied',
};

final isDenied = isA<Db8Exception>().having(
  (e) => e.code,
  'code',
  Db8Exception.permissionDenied,
);

void main() {
  late _FakeLuna luna;
  late Db8 db;
  setUp(() => db = Db8(luna: luna = _FakeLuna()));

  test('sends the query', () async {
    luna.replies.add(page([1, 2], next: 'p2', count: 7));
    final result = await db.find(
      const Db8Query(
        'com.example.note:1',
        select: ['title'],
        where: [
          Db8Condition('folder', ['a', 'b']),
          Db8Condition('time', 5, Db8Operator.greater),
        ],
        orderBy: 'time',
        descending: true,
        limit: 2,
      ),
      count: true,
    );
    final (uri, payload) = luna.calls.single;
    expect(uri, 'luna://com.palm.db/find');
    expect(payload, {
      'query': {
        'from': 'com.example.note:1',
        'select': ['title'],
        'where': [
          {
            'prop': 'folder',
            'op': '=',
            'val': ['a', 'b'],
          },
          {'prop': 'time', 'op': '>', 'val': 5},
        ],
        'orderBy': 'time',
        'desc': true,
        'limit': 2,
      },
      'count': true,
    });
    expect(result.results.map((r) => r['_id']), ['1', '2']);
    expect((result.next, result.count), ('p2', 7));
  });

  test('sends only what is set', () async {
    luna.replies.add(page([]));
    final result = await Db8(
      luna: luna,
      service: 'com.palm.tempdb',
    ).search(const Db8Query('a:1'));
    final (uri, payload) = luna.calls.single;
    expect(uri, 'luna://com.palm.tempdb/search');
    expect(payload, {
      'query': {'from': 'a:1'},
    });
    expect(result.results, isEmpty);
    expect((result.next, result.count), (null, null));
  });

  test('reads all pages', () async {
    luna.replies.addAll([
      page([1, 2], next: 'p2'),
      page([3]),
    ]);
    final all = await db.findAll(const Db8Query('a:1', limit: 2)).toList();
    expect(all.map((r) => r['_id']), ['1', '2', '3']);
    expect(luna.calls.last.$2['query'], {
      'from': 'a:1',
      'limit': 2,
      'page': 'p2',
    });
  });

  test('reads only the pages that are used', () async {
    luna.replies.add(page([1, 2], next: 'p2'));
    final first = await db.findAll(const Db8Query('a:1')).first;
    expect(first['_id'], '1');
    expect(luna.calls, hasLength(1));
  });

  test('gets by id', () async {
    luna.replies.add(page([4]));
    expect(await db.get(['4', '5']), [
      {'_id': '4'},
    ]);
    expect(luna.calls.single.$2, {
      'ids': ['4', '5'],
    });
  });

  test('reports errors', () {
    luna.replies.addAll([denied, denied, denied]);
    expect(db.find(const Db8Query('a:1')), throwsA(isDenied));
    expect(db.get(['1']), throwsA(isDenied));
    expect(db.findAll(const Db8Query('a:1')).toList(), throwsA(isDenied));
  });

  test('watches for changes', () async {
    final seen = <int>[];
    final watch = db
        .watch(const Db8Query('a:1'))
        .listen((page) => seen.add(page.results.length));
    luna.watches[0].add(page([1]));
    await pumpEventQueue();
    luna.watches[0].add({'returnValue': true, 'fired': true});
    await pumpEventQueue();
    expect(luna.watches[0].hasListener, isFalse);
    luna.watches[1].add(page([1, 2]));
    await pumpEventQueue();
    expect(seen, [1, 2]);
    expect(luna.calls.last.$2['watch'], isTrue);

    await watch.cancel();
    expect(luna.watches[1].hasListener, isFalse);
    expect(luna.watches, hasLength(2));
  });

  test('a watch ends after an error', () async {
    final result = expectLater(
      db.watch(const Db8Query('a:1')),
      emitsInOrder([emitsError(isDenied), emitsDone]),
    );
    await pumpEventQueue();
    luna.watches.single.add(denied);
    await result;
    expect(luna.watches.single.hasListener, isFalse);
  });
}
