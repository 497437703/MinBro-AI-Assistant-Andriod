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
    required List<String> labels,
    required List<String> packages,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('launch', {
        'labels': labels,
        'packages': packages,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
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
