import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/data/device_zone.dart';
import 'package:tablet_clock/data/world_clock_store.dart';

void main() {
  test('DeviceZone.unknown never names 上海', () {
    final zone = DeviceZone.unknown();
    expect(zone.displayName, isNot(equals('上海')));
    expect(zone.ianaId, isNot(equals('Asia/Shanghai')));
  });

  test('local world-clock sources do not pin 上海 or Asia/Shanghai', () {
    const files = [
      'lib/main.dart',
      'lib/app.dart',
      'lib/data/world_clock_store.dart',
      'lib/data/device_zone.dart',
      'lib/tabs/world_clock/world_clock_tab.dart',
      'lib/state/clock_state.dart',
      'lib/assistant/backend_store.dart',
      'lib/assistant/weather.dart',
    ];
    for (final path in files) {
      final text = File(path).readAsStringSync();
      expect(text.contains('上海'), isFalse, reason: path);
      expect(text.contains('Asia/Shanghai'), isFalse, reason: path);
    }
  });

  test('default world cities key has no baked-in city', () {
    expect(kWorldClockCitiesKey, 'world_clock_cities');
  });
}
