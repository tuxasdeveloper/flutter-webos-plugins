// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:xdg_directories/xdg_directories.dart' as xdg;

/// sqflite with the SQLite library of the system. The databases are in the
/// app's data folder; sqflite_common_ffi alone puts them in the current folder,
/// which is the app's program folder and can be read-only.
class WebosSqflite {
  static void registerWith() {
    // sets the path before it returns
    databaseFactoryFfi.setDatabasesPath('${xdg.dataHome.path}/databases');
    databaseFactory = databaseFactoryFfi;
  }
}
