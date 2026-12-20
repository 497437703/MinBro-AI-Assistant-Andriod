import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/timer_store.dart';

void main() {
  test('start persists recents and a running active timer', () async {
    final memory = MemoryJsonStore();
    final store = TimerStore(memory);
    store.pickerMinutes = 5;
    store.label = '煮面';
    final now = DateTime(2026, 12, 20, 10);
    await store.start(now);
    expect(store.active, isNotNull);
    expect(store.active!.running, isTrue);
    expect(store.active!.durationSec, 300);
    expect(
      store.active!.endsAtEpochMillis,
      now.millisecondsSinceEpoch + 300000,
    );
    expect(store.recents.first.durationSec, 300);
    expect(store.recents.first.label, '煮面');

    final reloaded = TimerStore(memory);
    await reloaded.load();
    expect(reloaded.active!.label, '煮面');
    expect(reloaded.recents, isNotEmpty);
  });

  test('pause and resume keep remaining time', () async {
    final store = TimerStore(MemoryJsonStore());
    store.pickerSeconds = 10;
    final t0 = DateTime.fromMillisecondsSinceEpoch(1_000_000);
    await store.start(t0);
    final t1 = DateTime.fromMillisecondsSinceEpoch(1_004_000);
    await store.pause(t1);
    expect(store.active!.running, isFalse);
    expect(store.active!.remainingWhenPaused, 6000);
    final t2 = DateTime.fromMillisecondsSinceEpoch(2_000_000);
    await store.resume(t2);
    expect(store.active!.running, isTrue);
    expect(store.active!.endsAtEpochMillis, 2_006_000);
  });

  test('play is a no-op at 0:00:00', () async {
    final store = TimerStore(MemoryJsonStore());
    await store.start(DateTime.now());
    expect(store.active, isNull);
  });

  test('format remaining uses M:SS under an hour', () {
    expect(formatTimerRemaining(59000), '00:59');
    expect(formatTimerRemaining(3661000), '1:01:01');
  });
}
