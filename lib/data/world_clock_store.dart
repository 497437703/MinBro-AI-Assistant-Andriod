import 'dart:convert';

import 'package:tablet_clock/data/json_store.dart';

const kWorldClockCitiesKey = 'world_clock_cities';

class WorldCity {
  const WorldCity({
    required this.id,
    required this.label,
    required this.ianaId,
  });

  final String id;
  final String label;
  final String ianaId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'ianaId': ianaId,
      };

  factory WorldCity.fromJson(Map<String, dynamic> json) {
    return WorldCity(
      id: json['id'] as String,
      label: json['label'] as String,
      ianaId: json['ianaId'] as String,
    );
  }
}

class WorldClockStore {
  WorldClockStore(this._store);

  final JsonStore _store;
  List<WorldCity> cities = const [];

  Future<void> load() async {
    final raw = await _store.read(kWorldClockCitiesKey);
    if (raw == null || raw.isEmpty) {
      cities = const [];
      return;
    }
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic> && decoded['cities'] is List) {
      cities = (decoded['cities'] as List)
          .map((e) => WorldCity.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      return;
    }
    if (decoded is List) {
      cities = decoded
          .map((e) => WorldCity.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
  }

  Future<void> add(WorldCity city) async {
    if (cities.any((c) => c.ianaId == city.ianaId && c.label == city.label)) {
      return;
    }
    cities = [...cities, city];
    await _persist();
  }

  Future<void> remove(String id) async {
    cities = cities.where((c) => c.id != id).toList();
    await _persist();
  }

  Future<void> _persist() async {
    await _store.write(
      kWorldClockCitiesKey,
      jsonEncode({
        'v': 1,
        'cities': cities.map((c) => c.toJson()).toList(),
      }),
    );
  }
}

/// Relative caption vs the tablet's wall clock. Offsets come from the two
/// DateTimes' timezone offsets — never a pinned city.
String relativeLine({
  required DateTime cityNow,
  required DateTime deviceNow,
}) {
  final cityDate = DateTime(cityNow.year, cityNow.month, cityNow.day);
  final localDate = DateTime(deviceNow.year, deviceNow.month, deviceNow.day);
  final dayDiff = cityDate.difference(localDate).inDays;
  final offsetMin =
      cityNow.timeZoneOffset.inMinutes - deviceNow.timeZoneOffset.inMinutes;
  final sign = offsetMin >= 0 ? '+' : '';
  final hours = offsetMin / 60;
  final hoursLabel = hours == hours.roundToDouble()
      ? '$sign${hours.toInt()}小时'
      : '$sign${hours.toStringAsFixed(1)}小时';
  if (dayDiff == 0) return '今天 $hoursLabel';
  if (dayDiff == 1) return '明天 $hoursLabel';
  if (dayDiff == -1) return '昨天 $hoursLabel';
  const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return '${weekdays[cityNow.weekday - 1]} $hoursLabel';
}

String formatHmm(DateTime t) {
  final h = t.hour.toString().padLeft(2, '0');
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m';
}
