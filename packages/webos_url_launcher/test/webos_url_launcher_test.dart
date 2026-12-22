// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:webos_luna/webos_luna.dart';
import 'package:webos_url_launcher/webos_url_launcher.dart';

class _FakeLuna implements Luna {
  final calls = <(String, Json)>[];
  Json reply = {'returnValue': true};

  @override
  Future<Json> call(String uri, Json payload) async {
    calls.add((uri, payload));
    return reply;
  }

  @override
  Stream<Json> subscribe(String uri, Json payload) =>
      throw UnimplementedError();
}

void main() {
  test('opens web links in the browser', () async {
    final luna = _FakeLuna();
    final plugin = WebosUrlLauncher(luna);
    const url = 'https://example.com/a?b=c';

    expect(await plugin.launchUrl(url, const LaunchOptions()), isTrue);
    final (uri, payload) = luna.calls.single;
    expect(uri, 'luna://com.webos.service.applicationmanager/launch');
    expect(payload, {
      'id': 'com.webos.app.enactbrowser',
      'params': {'target': url},
    });

    luna.reply = {'returnValue': false};
    expect(await plugin.launchUrl(url, const LaunchOptions()), isFalse);
  });

  test('refuses other links', () async {
    final luna = _FakeLuna();
    final plugin = WebosUrlLauncher(luna);
    for (final url in ['mailto:a@example.com', 'file:///etc/passwd', '', ':']) {
      expect(await plugin.canLaunch(url), isFalse);
      expect(await plugin.launchUrl(url, const LaunchOptions()), isFalse);
    }
    expect(luna.calls, isEmpty);
  });
}
