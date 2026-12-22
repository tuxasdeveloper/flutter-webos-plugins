// Copyright (c) 2026 Tux Developer
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

typedef Json = Map<String, dynamic>;

/// The parameters that the app was launched with.
Json launchParameters() {
  try {
    final parameters = jsonDecode(
      Platform.environment['WEBOS_LAUNCH_PARAMS'] ?? '{}',
    );
    return parameters is Json ? parameters : {};
  } on FormatException {
    return {};
  }
}

/// The Luna service bus.
abstract class Luna {
  /// The first reply to a call. Failures are replies with `returnValue` false.
  Future<Json> call(String uri, Json payload);

  /// All replies to a call, which is sent with `"subscribe": true` and
  /// cancelled with the stream's subscription.
  Stream<Json> subscribe(String uri, Json payload);
}

typedef _ReplyNative = Void Function(Int64 id, Pointer<Uint8> json);

/// The bus through libwebos-flutter-luna.
///
/// The app's recipe has to list the permission groups of the methods it calls
/// in WEBOS_FLUTTER_APP_PERMISSIONS.
class LunaBus implements Luna {
  LunaBus._(DynamicLibrary library)
    : _send = library
          .lookupFunction<
            Void Function(Int64, Pointer<Uint8>, Pointer<Uint8>, Int),
            void Function(int, Pointer<Uint8>, Pointer<Uint8>, int)
          >('webos_luna_call'),
      _cancel = library
          .lookupFunction<Void Function(Int64), void Function(int)>(
            'webos_luna_cancel',
          ),
      _alloc = library
          .lookupFunction<
            Pointer<Uint8> Function(Size),
            Pointer<Uint8> Function(int)
          >('webos_luna_alloc'),
      _free = library
          .lookupFunction<
            Void Function(Pointer<Uint8>),
            void Function(Pointer<Uint8>)
          >('webos_luna_free');

  /// The app's connection to the bus, or null if the app could not join it.
  ///
  /// The app and its plugins share it, because a name can join only once. The
  /// name is the one that the application manager gave the app.
  static final LunaBus? instance = _open();

  static LunaBus? _open() {
    final name =
        Platform.environment['LS2_NAME'] ?? Platform.environment['APP_ID'];
    if (name == null) {
      stderr.writeln('luna: not started by the application manager');
      return null;
    }
    final DynamicLibrary library;
    try {
      library = DynamicLibrary.open('libwebos-flutter-luna.so.1');
    } on ArgumentError catch (e) {
      stderr.writeln('luna: $e');
      return null;
    }
    final bus = LunaBus._(library);
    final callback = NativeCallable<_ReplyNative>.listener(bus._onReply);
    final open = library
        .lookupFunction<
          Int Function(Pointer<Uint8>, Pointer<NativeFunction<_ReplyNative>>),
          int Function(Pointer<Uint8>, Pointer<NativeFunction<_ReplyNative>>)
        >('webos_luna_open');
    final result = bus._withStrings([
      name,
    ], (s) => open(s[0], callback.nativeFunction));
    if (result != 0) {
      callback.close();
      return null;
    }
    return bus;
  }

  final void Function(int, Pointer<Uint8>, Pointer<Uint8>, int) _send;
  final void Function(int) _cancel;
  final Pointer<Uint8> Function(int) _alloc;
  final void Function(Pointer<Uint8>) _free;

  final _receivers = <int, void Function(Json)>{};
  var _lastId = 0;

  @override
  Future<Json> call(String uri, Json payload) {
    final id = ++_lastId;
    final reply = Completer<Json>();
    _receivers[id] = (json) {
      _receivers.remove(id);
      reply.complete(json);
    };
    _sendCall(id, uri, payload, subscribe: false);
    return reply.future;
  }

  @override
  Stream<Json> subscribe(String uri, Json payload) {
    final id = ++_lastId;
    late final StreamController<Json> replies;
    replies = StreamController<Json>(
      onListen: () {
        _receivers[id] = replies.add;
        _sendCall(id, uri, {...payload, 'subscribe': true}, subscribe: true);
      },
      onCancel: () {
        _receivers.remove(id);
        _cancel(id);
      },
    );
    return replies.stream;
  }

  void _sendCall(int id, String uri, Json payload, {required bool subscribe}) {
    _withStrings([
      uri,
      jsonEncode(payload),
    ], (s) => _send(id, s[0], s[1], subscribe ? 1 : 0));
  }

  void _onReply(int id, Pointer<Uint8> json) {
    var length = 0;
    while (json[length] != 0) {
      length++;
    }
    final text = utf8.decode(json.asTypedList(length), allowMalformed: true);
    _free(json);
    // A reply can still be on its way when the call is cancelled.
    final receiver = _receivers[id];
    if (receiver == null) return;
    Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException catch (e) {
      stderr.writeln('luna: $e');
    }
    receiver(value is Json ? value : {'returnValue': false});
  }

  T _withStrings<T>(
    List<String> strings,
    T Function(List<Pointer<Uint8>>) body,
  ) {
    final native = <Pointer<Uint8>>[];
    try {
      for (final string in strings) {
        final bytes = utf8.encode(string);
        final memory = _alloc(bytes.length + 1);
        memory.asTypedList(bytes.length + 1)
          ..setAll(0, bytes)
          ..[bytes.length] = 0;
        native.add(memory);
      }
      return body(native);
    } finally {
      native.forEach(_free);
    }
  }
}
