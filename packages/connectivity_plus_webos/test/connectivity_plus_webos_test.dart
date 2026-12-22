// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:connectivity_plus_webos/connectivity_plus_webos.dart';
import 'package:webos_luna/webos_luna.dart';

class _FakeLuna implements Luna {
  final replies = StreamController<Json>.broadcast();
  Json reply = {};

  @override
  Future<Json> call(String uri, Json payload) async => reply;

  @override
  Stream<Json> subscribe(String uri, Json payload) => replies.stream;
}

Json status({String wired = 'disconnected', String wifi = 'disconnected'}) => {
  'returnValue': true,
  'wired': {'state': wired, 'plugged': true},
  'wifi': {'state': wifi, 'tetheringEnabled': false},
  'wifiDirect': {'state': 'disconnected'},
};

void main() {
  final luna = _FakeLuna();
  final plugin = ConnectivityPlusWebos(luna);

  test('checks the connection', () async {
    luna.reply = status(wired: 'connected');
    expect(await plugin.checkConnectivity(), [ConnectivityResult.ethernet]);
    luna.reply = status(wired: 'connected', wifi: 'connected');
    expect(await plugin.checkConnectivity(), [
      ConnectivityResult.ethernet,
      ConnectivityResult.wifi,
    ]);
    luna.reply = status(wifi: 'connecting');
    expect(await plugin.checkConnectivity(), [ConnectivityResult.none]);
  });

  test('a refused call is an error', () {
    luna.reply = {'returnValue': false, 'errorText': 'Denied'};
    expect(plugin.checkConnectivity(), throwsStateError);
  });

  test('reports changes once and goes on after an error', () async {
    final events = <Object>[];
    final first = plugin.onConnectivityChanged.listen(
      events.add,
      onError: events.add,
    );
    await pumpEventQueue();
    luna.replies.add(status(wired: 'connected'));
    luna.replies.add(status(wired: 'connected'));
    luna.replies.add({'returnValue': false});
    luna.replies.add(status());
    await pumpEventQueue();
    expect(events, [
      [ConnectivityResult.ethernet],
      isStateError,
      [ConnectivityResult.none],
    ]);
    await first.cancel();
    expect(luna.replies.hasListener, isFalse);

    // the stream can be listened to again
    final second = plugin.onConnectivityChanged.listen(events.add);
    await pumpEventQueue();
    luna.replies.add(status(wifi: 'connected'));
    await pumpEventQueue();
    expect(events.last, [ConnectivityResult.wifi]);
    await second.cancel();
  });
}
