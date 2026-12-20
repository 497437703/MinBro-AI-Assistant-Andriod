import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:tablet_clock/native/alarm_bridge.dart';
import 'package:timezone/timezone.dart' as tz;

class DeviceZone {
  const DeviceZone({
    required this.ianaId,
    required this.displayName,
  });

  /// IANA id reported by the tablet. Empty when unknown — never guessed
  /// and never pinned to a city name.
  final String ianaId;
  final String displayName;

  DateTime now() => DateTime.now();

  static Future<DeviceZone> detect({AlarmBridge? bridge}) async {
    String? iana;
    String? display;
    try {
      iana = await FlutterTimezone.getLocalTimezone();
    } catch (_) {
      iana = null;
    }
    iana ??= await bridge?.localTimezoneId();
    display = await bridge?.localTimezoneDisplayName();
    display ??= _displayFor(iana) ?? DateTime.now().timeZoneName;
    return DeviceZone(
      ianaId: iana ?? '',
      displayName: display,
    );
  }

  static DeviceZone unknown() {
    return DeviceZone(
      ianaId: '',
      displayName: DateTime.now().timeZoneName,
    );
  }

  static String? _displayFor(String? iana) {
    if (iana == null || iana.isEmpty) return null;
    try {
      tz.getLocation(iana);
      return iana;
    } catch (_) {
      return iana;
    }
  }
}

DateTime cityNow(String ianaId, DateTime deviceNow) {
  try {
    final location = tz.getLocation(ianaId);
    return tz.TZDateTime.from(deviceNow, location);
  } catch (_) {
    return deviceNow;
  }
}
