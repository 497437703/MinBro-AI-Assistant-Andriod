import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/data/city_catalog.dart';
import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/world_clock_store.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('default city list is empty — local row is not a pinned city', () async {
    final store = WorldClockStore(MemoryJsonStore());
    await store.load();
    expect(store.cities, isEmpty);
  });

  test('persists user-picked cities', () async {
    final memory = MemoryJsonStore();
    final store = WorldClockStore(memory);
    await store.add(
      const WorldCity(id: '1', label: '纽约', ianaId: 'America/New_York'),
    );
    final reloaded = WorldClockStore(memory);
    await reloaded.load();
    expect(reloaded.cities.single.ianaId, 'America/New_York');
    expect(memory.data[kWorldClockCitiesKey], contains('"v":1'));
  });

  test('relative line is today/yesterday against device now', () {
    final device = DateTime(2026, 12, 20, 8, 0); // UTC+8-like local midnight-ish
    final sameDay = DateTime(2026, 12, 20, 19, 0);
    expect(relativeLine(cityNow: sameDay, deviceNow: device), contains('今天'));
    final yesterday = DateTime(2026, 12, 19, 19, 0);
    expect(relativeLine(cityNow: yesterday, deviceNow: device), contains('昨天'));
  });

  test('IANA conversion for New York does not use a hardcoded 上海 zone', () {
    final location = tz.getLocation('America/New_York');
    final utc = DateTime.utc(2026, 6, 15, 12);
    final there = tz.TZDateTime.from(utc, location);
    expect(there.timeZoneName, isNot(equals('CST')));
    expect(there.hour, isNot(utc.add(const Duration(hours: 8)).hour));
  });

  test('catalog can include 上海 as a pickable city', () {
    expect(kCityCatalog.any((c) => c.labelZh == '上海'), isTrue);
    expect(searchCities('纽约').first.labelZh, '纽约');
  });
}
