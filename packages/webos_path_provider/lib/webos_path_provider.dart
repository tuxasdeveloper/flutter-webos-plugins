// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:path_provider_linux/path_provider_linux.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:xdg_directories/xdg_directories.dart' as xdg;

/// path_provider with the folders that the Linux version cannot find on webOS,
/// which has no xdg-user-dir. The other folders are in the app's own data and
/// cache folders, which the launcher script sets.
class WebosPathProvider extends PathProviderLinux {
  static void registerWith() {
    PathProviderPlatform.instance = WebosPathProvider();
  }

  /// webOS has no documents folder for the user, so the app gets its own.
  @override
  Future<String?> getApplicationDocumentsPath() async {
    final folder = Directory('${xdg.dataHome.path}/documents');
    await folder.create(recursive: true);
    return folder.path;
  }

  @override
  Future<String?> getDownloadsPath() async => '/media/internal/downloads';
}
