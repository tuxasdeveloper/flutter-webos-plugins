// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:webos_luna/webos_luna.dart';

const _getStatus = 'luna://com.webos.service.connectionmanager/getStatus';

/// connectivity_plus with the webOS connection manager. The Linux version of
/// the plugin needs NetworkManager, which webOS does not have.
///
/// As on other platforms, a connection says nothing about internet access.
class ConnectivityPlusWebos extends ConnectivityPlatform {
  ConnectivityPlusWebos([this._luna]);

  static void registerWith() {
    ConnectivityPlatform.instance = ConnectivityPlusWebos();
  }

  final Luna? _luna;

  Luna get _bus =>
      _luna ?? LunaBus.instance ?? (throw StateError('No Luna service bus'));

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      _results(await _bus.call(_getStatus, {}));

  /// Begins with the current state. The connection manager also reports changes
  /// that make no difference here, such as a new IP address.
  @override
  late final Stream<List<ConnectivityResult>> onConnectivityChanged =
      Stream<List<ConnectivityResult>>.multi((listener) {
        final replies = _bus
            .subscribe(_getStatus, {})
            .map(_results)
            .distinct(listEquals)
            .listen(listener.add, onError: listener.addError);
        listener.onCancel = replies.cancel;
      }, isBroadcast: true);

  static List<ConnectivityResult> _results(Json status) {
    if (status['returnValue'] != true) {
      throw StateError('Connection manager: ${status['errorText']}');
    }
    bool connected(String type) =>
        (status[type] as Json?)?['state'] == 'connected';
    final results = [
      if (connected('wired')) ConnectivityResult.ethernet,
      if (connected('wifi')) ConnectivityResult.wifi,
    ];
    return results.isEmpty ? [ConnectivityResult.none] : results;
  }
}
