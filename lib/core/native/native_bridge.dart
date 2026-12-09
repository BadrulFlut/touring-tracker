import 'dart:async';

import 'package:flutter/services.dart';

import 'app_failure.dart';

/// Satu-satunya pintu Flutter ke native.
///
/// - [call]  -> MethodChannel `touring_tracker/native` ("group.create", ...)
/// - [watch] -> stream yang di-multiplex lewat EventChannel `touring_tracker/events`
///
/// Semua logika (Firebase, lokasi, FCM) ada di Kotlin; Flutter hanya consumer.
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  static const _methods = MethodChannel('touring_tracker/native');
  static const _events = EventChannel('touring_tracker/events');

  final _controllers = <String, StreamController<Object?>>{};
  StreamSubscription<dynamic>? _eventSub;
  int _nextId = 0;

  /// Dipanggil sekali sebelum runApp supaya sink event siap sebelum subscribe pertama.
  void init() {
    _eventSub ??= _events.receiveBroadcastStream().listen(_onEvent);
  }

  Future<T?> call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Stream dari native. Listener Firebase di native hidup selama stream ini didengarkan.
  Stream<T> watch<T>(String kind, {Map<String, Object?>? args, required T Function(Object? raw) map}) {
    final id = 's${_nextId++}';
    late final StreamController<Object?> controller;
    controller = StreamController<Object?>(
      onListen: () async {
        init();
        _controllers[id] = controller;
        try {
          await _methods.invokeMethod('stream.subscribe', {'id': id, 'kind': kind, 'args': args});
        } catch (e) {
          controller.addError(AppFailure.from(e));
        }
      },
      onCancel: () async {
        _controllers.remove(id);
        await _methods.invokeMethod('stream.cancel', {'id': id});
      },
    );
    return controller.stream.map(map);
  }

  void _onEvent(dynamic event) {
    if (event is! Map) return;
    final controller = _controllers[event['id']];
    if (controller == null) return;
    if (event['type'] == 'error') {
      controller.addError(AppFailure('${event['code']}', '${event['message']}'));
    } else {
      controller.add(event['data']);
    }
  }
}
