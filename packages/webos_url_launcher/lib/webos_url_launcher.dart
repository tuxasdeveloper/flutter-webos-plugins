// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:webos_luna/webos_luna.dart';

/// url_launcher with the webOS browser, which opens http and https links.
class WebosUrlLauncher extends UrlLauncherPlatform {
  WebosUrlLauncher([this._luna]);

  static void registerWith() {
    UrlLauncherPlatform.instance = WebosUrlLauncher();
  }

  static const _browser = 'com.webos.app.enactbrowser';

  final Luna? _luna;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async =>
      const {'http', 'https'}.contains(Uri.tryParse(url)?.scheme);

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    final luna = _luna ?? LunaBus.instance;
    if (luna == null || !await canLaunch(url)) return false;
    final reply = await luna.call(
      'luna://com.webos.service.applicationmanager/launch',
      {
        'id': _browser,
        'params': {'target': url},
      },
    );
    return reply['returnValue'] == true;
  }

  /// The older call, which apps no longer make through url_launcher 6.
  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) => launchUrl(url, const LaunchOptions());

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async =>
      mode == PreferredLaunchMode.platformDefault ||
      mode == PreferredLaunchMode.externalApplication;

  @override
  Future<bool> supportsCloseForMode(PreferredLaunchMode mode) async => false;
}
