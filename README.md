# flutter-webos-plugins

Flutter packages for apps on [webOS OSE](https://www.webosose.org): calls to the
Luna service bus, the db8 database, and webOS versions of common plugins.

They are for webOS OSE, not for LG's webOS TV, and contain none of LG's
[plugins for webOS TV](https://github.com/lg-flutter-webos/plugins).

> The packages pass their tests on a computer. They have not been tested on a
> webOS device yet.

## Packages

| Package | What it does |
|---|---|
| [`webos_luna`](packages/webos_luna) | Calls webOS services and reads the app's launch parameters |
| [`webos_db8`](packages/webos_db8) | Reads db8, the webOS database |
| [`connectivity_plus_webos`](packages/connectivity_plus_webos) | `connectivity_plus` with the webOS connection manager |
| [`path_provider_webos`](packages/path_provider_webos) | `path_provider` with a documents folder for each app |
| [`sqflite_webos`](packages/sqflite_webos) | `sqflite` with the SQLite library of the system |
| [`url_launcher_webos`](packages/url_launcher_webos) | `url_launcher` with the webOS browser |

`shared_preferences`, `package_info_plus` and `device_info_plus` need no webOS
version.

[`native/webos-flutter-luna`](native/webos-flutter-luna) is the C library that
`webos_luna` loads. [`examples/plugin_check`](examples/plugin_check) uses all
packages and shows whether they work.

## Use

The packages are made for apps that the `webos_flutter_app` class of the
meta-webos-flutter layer builds into a webOS image. The class adds the packages,
installs the native library, and writes the Luna permissions. In the app's
recipe:

    WEBOS_FLUTTER_PLUGINS = "connectivity_plus path_provider sqflite url_launcher"

The app then uses the plugins as on any other platform. It needs `webos_luna` and
`webos_db8` in its `pubspec.yaml` only to call them itself:

    dependencies:
      webos_db8: any
      webos_luna: any

### Luna services

    import 'package:webos_luna/webos_luna.dart';

    final luna = LunaBus.instance;   // null if webOS did not start the app
    final reply = await luna?.call(
      'luna://com.webos.service.connectionmanager/getStatus', {});

The recipe lists the permission groups of the methods:

    WEBOS_FLUTTER_APP_PERMISSIONS = "networkconnection.query"

### db8

    import 'package:webos_db8/webos_db8.dart';

    final db = Db8();
    final page = await db.find(const Db8Query(
      'com.webos.notificationhistory:1',
      orderBy: 'timestamp',
      descending: true,
      limit: 20,
    ));
    for (final notification in page.results) {
      print(notification['timestamp']);
    }

- `find` reads one page, and `findAll` reads every page as it is needed.
- `watch` gives the first page again after each change.
- `search` takes conditions that need no index.
- `get` reads objects by id.

The package only reads. db8 lets an app read a kind only with a permission, so
the recipe lists the kinds:

    WEBOS_FLUTTER_DB8_READ = "com.webos.notificationhistory:1"

db8 applies one rule for each kind and app. If the owner of a kind has made a rule
for all apps (`"caller": "*"`), db8 can use that one instead.

## Tests

    cd packages/webos_db8 && dart test
    cd packages/connectivity_plus_webos && flutter test
    cd packages/url_launcher_webos && flutter test

## Licence

Apache-2.0
