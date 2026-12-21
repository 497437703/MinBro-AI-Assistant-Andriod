import 'dart:async';

import 'package:flutter/services.dart';

class InstalledApp {
  const InstalledApp({required this.packageName, required this.label});

  final String packageName;
  final String label;
}

/// Asks Android to list or open an installed app. Never a web page.
class AppLauncher {
  const AppLauncher({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('cn.wumin.clock/apps');

  final MethodChannel _channel;

  Future<bool> launch({
    required String name,
    required List<String> labels,
    required List<String> packages,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('launch', {
        'name': name,
        'labels': labels,
        'packages': packages,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Native calls this when the clock is in front again after another app.
  /// Also pulls a return that arrived before this listener, or survived
  /// recreation, and was not yet shown.
  void listen(void Function(String packageName, String label) onReturned) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'returned') return null;
      _emit(call.arguments, onReturned);
      return null;
    });
    unawaited(_pullPending(onReturned));
  }

  Future<void> _pullPending(
    void Function(String packageName, String label) onReturned,
  ) async {
    try {
      final raw = await _channel.invokeMethod<Object?>('pending');
      _emit(raw, onReturned);
    } catch (_) {}
  }

  void _emit(
    Object? args,
    void Function(String packageName, String label) onReturned,
  ) {
    if (args is! Map) return;
    final packageName = (args['package'] as String? ?? '').trim();
    final label = (args['label'] as String? ?? '').trim();
    if (packageName.isEmpty) return;
    onReturned(packageName, label.isEmpty ? packageName : label);
  }

  /// Tell native the return dialog is actually on screen.
  Future<void> shown() async {
    try {
      await _channel.invokeMethod<bool>('shown');
    } catch (_) {}
  }

  /// [end] is the user's choice. Keep leaves the other app in the background.
  Future<void> choose({required bool end}) async {
    try {
      await _channel.invokeMethod<bool>('choose', {'action': end ? 'end' : 'keep'});
    } catch (_) {}
  }

  Future<List<InstalledApp>> installed() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('installed');
      if (raw == null) return const [];
      final apps = <InstalledApp>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final packageName = (item['package'] as String? ?? '').trim();
        final label = (item['label'] as String? ?? '').trim();
        if (packageName.isEmpty || label.isEmpty) continue;
        apps.add(InstalledApp(packageName: packageName, label: label));
      }
      return apps;
    } catch (_) {
      return const [];
    }
  }

  Future<Uint8List?> icon(String packageName) async {
    try {
      final raw = await _channel.invokeMethod<Uint8List>('icon', {
        'package': packageName,
      });
      if (raw == null || raw.isEmpty) return null;
      return raw;
    } catch (_) {
      return null;
    }
  }
}
