// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:webos_luna/webos_luna.dart';

/// Reads the objects in a db8 database.
///
/// db8 lets an app read a kind only if the kind's owner or a permission file
/// allows it. The recipe of an app lists the kinds in WEBOS_FLUTTER_DB8_READ.
class Db8 {
  /// The [service] is `com.palm.db`, or another database such as
  /// `com.palm.tempdb` or `com.webos.mediadb`.
  Db8({Luna? luna, this.service = 'com.palm.db'}) : _luna = luna;

  final String service;
  final Luna? _luna;

  Luna get _bus =>
      _luna ??
      LunaBus.instance ??
      (throw const Db8Exception(-1, 'No Luna service bus'));

  /// The first page of the objects that match. With [count], the page has the
  /// number of all matches.
  ///
  /// db8 needs an index for the properties in [Db8Query.where] and
  /// [Db8Query.orderBy].
  Future<Db8Page> find(Db8Query query, {bool count = false}) =>
      _page('find', query, count: count);

  /// Like [find], and also takes [Db8Query.filter] and [Db8Operator.search].
  /// It is slower. The page always has the number of matches.
  Future<Db8Page> search(Db8Query query) => _page('search', query);

  /// All objects that match, which are read page by page as they are used.
  Stream<Json> findAll(Db8Query query) async* {
    Db8Query? next = query;
    while (next != null) {
      final page = await find(next);
      yield* Stream.fromIterable(page.results);
      next = page.next == null ? null : query.atPage(page.next!);
    }
  }

  /// The objects with these ids. Ids that do not exist are left out.
  Future<List<Json>> get(List<String> ids) async =>
      _results(await _bus.call('luna://$service/get', {'ids': ids}));

  /// The first page of the objects that match, now and after each change.
  ///
  /// The stream ends after an error.
  Stream<Db8Page> watch(Db8Query query) {
    late final StreamController<Db8Page> pages;
    StreamSubscription<Json>? replies;

    // db8 reports only one change for each find.
    void find() {
      final payload = {'query': query.toJson(), 'watch': true};
      replies = _bus.subscribe('luna://$service/find', payload).listen((reply) {
        if (reply['fired'] == true) {
          replies?.cancel();
          find();
          return;
        }
        try {
          pages.add(Db8Page._(reply));
        } on Db8Exception catch (e) {
          pages.addError(e);
          replies?.cancel();
          pages.close();
        }
      });
    }

    pages = StreamController(onListen: find, onCancel: () => replies?.cancel());
    return pages.stream;
  }

  Future<Db8Page> _page(
    String method,
    Db8Query query, {
    bool count = false,
  }) async => Db8Page._(
    await _bus.call('luna://$service/$method', {
      'query': query.toJson(),
      if (count) 'count': true,
    }),
  );
}

/// What to read.
class Db8Query {
  const Db8Query(
    this.from, {
    this.select,
    this.where = const [],
    this.filter = const [],
    this.orderBy,
    this.descending = false,
    this.limit,
    this.includeDeleted = false,
    this.page,
  });

  /// The kind, such as `com.example.note:1`.
  final String from;

  /// The properties to read; all if null.
  final List<String>? select;

  final List<Db8Condition> where;

  /// More conditions, which need no index. Only for [Db8.search].
  final List<Db8Condition> filter;

  final String? orderBy;
  final bool descending;

  /// The size of a page. db8 allows no more than 500, which is the default.
  final int? limit;

  final bool includeDeleted;

  /// Where to go on, from [Db8Page.next].
  final String? page;

  Db8Query atPage(String page) => Db8Query(
    from,
    select: select,
    where: where,
    filter: filter,
    orderBy: orderBy,
    descending: descending,
    limit: limit,
    includeDeleted: includeDeleted,
    page: page,
  );

  Json toJson() => {
    'from': from,
    'select': ?select,
    if (where.isNotEmpty) 'where': [for (final c in where) c.toJson()],
    if (filter.isNotEmpty) 'filter': [for (final c in filter) c.toJson()],
    'orderBy': ?orderBy,
    if (descending) 'desc': true,
    'limit': ?limit,
    if (includeDeleted) 'incDel': true,
    'page': ?page,
  };
}

enum Db8Operator {
  equal('='),
  notEqual('!='),
  less('<'),
  lessOrEqual('<='),
  greater('>'),
  greaterOrEqual('>='),
  startsWith('%'),

  /// Only in [Db8Query.filter].
  contains('%%'),

  /// Words of a text. Only in [Db8Query.where] of [Db8.search], for a property
  /// with a tokenized index.
  search('?');

  const Db8Operator(this.symbol);

  final String symbol;
}

/// A condition for one property, by default that it has this value. With a
/// list, [Db8Operator.equal] means any value in the list.
class Db8Condition {
  const Db8Condition(
    this.property,
    this.value, [
    this.operator = Db8Operator.equal,
  ]);

  final String property;
  final Object? value;
  final Db8Operator operator;

  Json toJson() => {'prop': property, 'op': operator.symbol, 'val': value};
}

class Db8Page {
  Db8Page._(Json reply)
    : results = _results(reply),
      next = reply['next'] as String?,
      count = reply['count'] as int?;

  final List<Json> results;

  /// For [Db8Query.page]; null on the last page.
  final String? next;

  /// The number of matches on all pages, if db8 counted them.
  final int? count;
}

List<Json> _results(Json reply) {
  if (reply['returnValue'] != true) {
    throw Db8Exception(
      reply['errorCode'] as int? ?? -1,
      reply['errorText'] as String? ?? 'Unknown error',
    );
  }
  return (reply['results'] as List).cast<Json>();
}

class Db8Exception implements Exception {
  const Db8Exception(this.code, this.message);

  /// The app may not read the kind.
  static const permissionDenied = -3963;

  static const kindNotRegistered = -3970;

  /// The kind has no index for the query.
  static const noIndexForQuery = -3965;

  final int code;
  final String message;

  @override
  String toString() => 'Db8Exception: $message ($code)';
}
