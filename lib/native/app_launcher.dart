import 'package:flutter/services.dart';

/// Asks Android to open an installed app. A missing app returns false.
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
}
