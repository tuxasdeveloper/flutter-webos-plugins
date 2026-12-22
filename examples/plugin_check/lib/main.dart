// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webos_db8/webos_db8.dart';
import 'package:webos_luna/webos_luna.dart';

/// Uses each plugin the way any Flutter app does, and shows and logs what came
/// back. The launch parameter `url` opens a link.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CheckApp());
}

final _checks = <String, Future<String> Function()>{
  'Luna service bus': () async {
    final reply = await LunaBus.instance!.call(
      'luna://com.webos.service.applicationmanager/getForegroundAppInfo',
      {},
    );
    _expect(reply['returnValue'] == true, '$reply');
    return 'In front: ${reply['appId']}';
  },
  'db8': () async {
    const kind = 'com.webos.notificationhistory:1';
    final db = Db8();
    final page = await db.find(const Db8Query(kind, limit: 1), count: true);
    try {
      await db.find(const Db8Query('com.webos.settings.system:1', limit: 1));
      throw StateError('Could read a kind that the recipe does not list');
    } on Db8Exception catch (e) {
      _expect(e.code == Db8Exception.permissionDenied, '$e');
    }
    return '${page.count} objects in $kind';
  },
  'package_info_plus': () async {
    final info = await PackageInfo.fromPlatform();
    _expect(info.packageName == Platform.environment['APP_ID'], '${info.data}');
    return '${info.appName}, ${info.packageName} ${info.version}';
  },
  'device_info_plus': () async {
    final info = await DeviceInfoPlugin().linuxInfo;
    _expect(info.id == 'webos', '${info.data}');
    return info.prettyName;
  },
  'path_provider': () async {
    final folders = [
      await getApplicationSupportDirectory(),
      await getApplicationDocumentsDirectory(),
      await getApplicationCacheDirectory(),
      await getTemporaryDirectory(),
    ];
    for (final folder in folders) {
      final file = File('${folder.path}/plugin-check');
      await file.writeAsString('x');
      await file.delete();
    }
    return folders.map((folder) => folder.path).join('\n');
  },
  'shared_preferences': () async {
    final preferences = await SharedPreferences.getInstance();
    final starts = (preferences.getInt('starts') ?? 0) + 1;
    _expect(await preferences.setInt('starts', starts), 'not saved');
    return 'Start number $starts';
  },
  'sqflite': () async {
    final database = await openDatabase(
      'check.db',
      version: 1,
      onCreate: (db, _) =>
          db.execute('CREATE TABLE starts (id INTEGER PRIMARY KEY, time TEXT)'),
    );
    await database.insert('starts', {'time': DateTime.now().toString()});
    final rows = await database.rawQuery(
      'SELECT count(*) AS n, sqlite_version() AS v FROM starts',
    );
    final path = database.path;
    await database.close();
    return '${rows.single['n']} rows, SQLite ${rows.single['v']}\n$path';
  },
  'url_launcher': () async {
    _expect(await canLaunchUrl(Uri.parse('https://example.com')), 'no https');
    final url = launchParameters()['url'] as String?;
    if (url == null) return 'Ready';
    _expect(await launchUrl(Uri.parse(url)), 'not opened');
    return 'Opened $url';
  },
};

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

class CheckApp extends StatefulWidget {
  const CheckApp({super.key});

  @override
  State<CheckApp> createState() => _CheckAppState();
}

class _CheckAppState extends State<CheckApp> {
  final _results = <String, (bool, String)>{};

  @override
  void initState() {
    super.initState();
    _run();
    Connectivity().onConnectivityChanged.listen(
      (state) => _show(
        'connectivity_plus',
        true,
        state.map((result) => result.name).join(', '),
      ),
      onError: (Object e) => _show('connectivity_plus', false, '$e'),
    );
  }

  Future<void> _run() async {
    for (final MapEntry(key: name, value: check) in _checks.entries) {
      try {
        _show(name, true, await check().timeout(const Duration(seconds: 10)));
      } catch (e) {
        _show(name, false, '$e');
      }
    }
  }

  void _show(String name, bool passed, String text) {
    stdout.writeln('${passed ? 'PASS' : 'FAIL'} $name: $text');
    if (mounted) setState(() => _results[name] = (passed, text));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(),
    home: Scaffold(
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 80, vertical: 40),
        children: [
          for (final MapEntry(key: name, value: (passed, text))
              in _results.entries)
            ListTile(
              leading: Icon(
                passed ? Icons.check_circle : Icons.error,
                color: passed ? Colors.green : Colors.red,
              ),
              title: Text(name),
              subtitle: Text(text),
            ),
        ],
      ),
    ),
  );
}
