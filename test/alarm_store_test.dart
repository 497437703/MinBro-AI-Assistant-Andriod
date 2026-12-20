import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/data/alarm_store.dart';
import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/sound_catalog.dart';

void main() {
  test('persists alarms as schema v1 JSON', () async {
    final memory = MemoryJsonStore();
    final store = AlarmStore(memory);
    await store.upsert(
      const ClockAlarm(
        id: 'a1',
        hour: 6,
        minute: 30,
        enabled: true,
        repeatDays: 0,
        label: '起床',
        soundId: kDefaultSoundId,
        snooze: true,
      ),
    );
    final reloaded = AlarmStore(memory);
    await reloaded.load();
    expect(reloaded.alarms, hasLength(1));
    expect(reloaded.alarms.single.hour, 6);
    expect(reloaded.alarms.single.minute, 30);
    expect(memory.data[kClockAlarmsKey], contains('"v":1'));
  });

  test('one-shot alarm uses next device-local hour:minute', () {
    final alarm = ClockAlarm(
      id: 'a',
      hour: 7,
      minute: 0,
      enabled: true,
      repeatDays: 0,
      label: '',
      soundId: kDefaultSoundId,
      snooze: true,
    );
    final now = DateTime(2026, 12, 20, 6, 59);
    expect(nextAlarmOccurrence(alarm, now), DateTime(2026, 12, 20, 7));
    final later = DateTime(2026, 12, 20, 7, 0, 1);
    expect(nextAlarmOccurrence(alarm, later), DateTime(2026, 12, 21, 7));
  });

  test('weekday mask matches 工作日 and skips Sunday', () {
    const weekdays = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5);
    expect(repeatSubtitle(weekdays), '工作日');
    final alarm = ClockAlarm(
      id: 'a',
      hour: 8,
      minute: 0,
      enabled: true,
      repeatDays: weekdays,
      label: '上班',
      soundId: kDefaultSoundId,
      snooze: true,
    );
    // 2026-12-20 is Sunday.
    final sunday = DateTime(2026, 12, 20, 9);
    expect(nextAlarmOccurrence(alarm, sunday), DateTime(2026, 12, 21, 8));
  });

  test('disabled alarms are not upcoming', () {
    final alarms = [
      ClockAlarm(
        id: 'off',
        hour: 6,
        minute: 0,
        enabled: false,
        repeatDays: 0,
        label: '',
        soundId: kDefaultSoundId,
        snooze: true,
      ),
    ];
    expect(nextUpcoming(alarms, DateTime(2026, 12, 20, 5)), isNull);
  });
}
