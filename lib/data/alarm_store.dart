import 'dart:convert';
import 'dart:math';

import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/sound_catalog.dart';

const kClockAlarmsKey = 'clock_alarms';

class ClockAlarm {
  const ClockAlarm({
    required this.id,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.repeatDays,
    required this.label,
    required this.soundId,
    required this.snooze,
  });

  final String id;
  final int hour;
  final int minute;
  final bool enabled;
  final int repeatDays;
  final String label;
  final String soundId;
  final bool snooze;

  ClockAlarm copyWith({
    int? hour,
    int? minute,
    bool? enabled,
    int? repeatDays,
    String? label,
    String? soundId,
    bool? snooze,
  }) {
    return ClockAlarm(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
      repeatDays: repeatDays ?? this.repeatDays,
      label: label ?? this.label,
      soundId: soundId ?? this.soundId,
      snooze: snooze ?? this.snooze,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
        'repeatDays': repeatDays,
        'label': label,
        'soundId': soundId,
        'snooze': snooze,
      };

  factory ClockAlarm.fromJson(Map<String, dynamic> json) {
    return ClockAlarm(
      id: json['id'] as String,
      hour: json['hour'] as int,
      minute: json['minute'] as int,
      enabled: json['enabled'] as bool? ?? true,
      repeatDays: json['repeatDays'] as int? ?? 0,
      label: json['label'] as String? ?? '',
      soundId: json['soundId'] as String? ?? kDefaultSoundId,
      snooze: json['snooze'] as bool? ?? true,
    );
  }

  String get timeLabel {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String get subtitle {
    final days = repeatSubtitle(repeatDays);
    if (label.isEmpty) return days;
    if (days.isEmpty) return label;
    return '$label, $days';
  }
}

class AlarmStore {
  AlarmStore(this._store);

  final JsonStore _store;
  List<ClockAlarm> alarms = const [];

  Future<void> load() async {
    final raw = await _store.read(kClockAlarmsKey);
    if (raw == null || raw.isEmpty) {
      alarms = const [];
      return;
    }
    final decoded = jsonDecode(raw);
    final list = decoded is Map<String, dynamic> ? decoded['alarms'] : decoded;
    if (list is! List) {
      alarms = const [];
      return;
    }
    alarms = list
        .map((e) => ClockAlarm.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  String encode() => jsonEncode(alarms.map((a) => a.toJson()).toList());

  Future<void> upsert(ClockAlarm alarm) async {
    final next = [...alarms];
    final i = next.indexWhere((a) => a.id == alarm.id);
    if (i >= 0) {
      next[i] = alarm;
    } else {
      next.add(alarm);
    }
    next.sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
    alarms = next;
    await _persist();
  }

  Future<void> remove(String id) async {
    alarms = alarms.where((a) => a.id != id).toList();
    await _persist();
  }

  Future<void> _persist() async {
    await _store.write(
      kClockAlarmsKey,
      jsonEncode({'v': 1, 'alarms': alarms.map((a) => a.toJson()).toList()}),
    );
  }
}

ClockAlarm newAlarm({DateTime? now}) {
  final n = now ?? DateTime.now();
  return ClockAlarm(
    id: 'a-${n.microsecondsSinceEpoch}-${Random().nextInt(1 << 20)}',
    hour: n.hour,
    minute: n.minute,
    enabled: true,
    repeatDays: 0,
    label: '',
    soundId: kDefaultSoundId,
    snooze: true,
  );
}

/// Next fire of [alarm] in the device-local calendar. Hour/minute are civil
/// time, not UTC.
DateTime? nextAlarmOccurrence(ClockAlarm alarm, DateTime now) {
  if (!alarm.enabled) return null;
  if (alarm.repeatDays == 0) {
    var candidate = DateTime(now.year, now.month, now.day, alarm.hour, alarm.minute);
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }
  for (var offset = 0; offset <= 7; offset++) {
    final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
    final bit = day.weekday % 7; // DateTime.sunday = 7 → 0
    if (alarm.repeatDays & (1 << bit) == 0) continue;
    final candidate = DateTime(day.year, day.month, day.day, alarm.hour, alarm.minute);
    if (candidate.isAfter(now)) return candidate;
  }
  return null;
}

DateTime? nextUpcoming(List<ClockAlarm> alarms, DateTime now) {
  DateTime? best;
  for (final alarm in alarms) {
    final n = nextAlarmOccurrence(alarm, now);
    if (n == null) continue;
    if (best == null || n.isBefore(best)) best = n;
  }
  return best;
}

String repeatSubtitle(int mask) {
  if (mask == 0) return '';
  if (mask == 127) return '每天';
  const weekdayBits = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5);
  if (mask == weekdayBits) return '工作日';
  const labels = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
  final parts = <String>[];
  for (var i = 0; i < 7; i++) {
    if (mask & (1 << i) != 0) parts.add(labels[i]);
  }
  return parts.join('、');
}
