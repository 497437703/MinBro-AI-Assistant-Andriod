import 'package:flutter/services.dart';

class AlarmBridge {
  AlarmBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('cn.wumin.clock/alarm');

  final MethodChannel _channel;

  static const noop = AlarmBridge._noop();

  const AlarmBridge._noop() : _channel = const MethodChannel('cn.wumin.clock/noop');

  Future<void> scheduleAll({
    required String alarmsJson,
    String? timerJson,
  }) async {
    try {
      await _channel.invokeMethod<void>('scheduleAll', {
        'alarmsJson': alarmsJson,
        'timerJson': timerJson,
      });
    } on MissingPluginException {
      // Widget tests and desktop have no Kotlin layer.
    }
  }

  Future<void> dismissRing() async {
    try {
      await _channel.invokeMethod<void>('dismissRing');
    } on MissingPluginException {
      // ignore
    }
  }

  Future<void> snooze({
    required String id,
    required String label,
    required String soundId,
    int minutes = 9,
  }) async {
    try {
      await _channel.invokeMethod<void>('snooze', {
        'id': id,
        'label': label,
        'soundId': soundId,
        'minutes': minutes,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  Future<void> ringNow({
    required String kind,
    required String id,
    required String label,
    required String soundId,
  }) async {
    try {
      await _channel.invokeMethod<void>('ringNow', {
        'kind': kind,
        'id': id,
        'label': label,
        'soundId': soundId,
      });
    } on MissingPluginException {
      // ignore
    }
  }

  Future<int> elapsedRealtime() async {
    try {
      final value = await _channel.invokeMethod<int>('elapsedRealtime');
      if (value != null) return value;
    } on MissingPluginException {
      // Fall through to Dart monotonic clock.
    }
    return DateTime.now().millisecondsSinceEpoch;
  }

  Future<String?> localTimezoneId() async {
    try {
      return await _channel.invokeMethod<String>('localTimezoneId');
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> localTimezoneDisplayName() async {
    try {
      return await _channel.invokeMethod<String>('localTimezoneDisplayName');
    } on MissingPluginException {
      return null;
    }
  }
}

/// Monotonic elapsed millis. On Android this is SystemClock.elapsedRealtime.
class ElapsedClock {
  ElapsedClock({this._nowMillis});

  final int Function()? _nowMillis;
  final Stopwatch _fallback = Stopwatch()..start();

  int now() {
    final custom = _nowMillis;
    if (custom != null) return custom();
    return _fallback.elapsedMilliseconds;
  }
}
