import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/assistant/civil_time.dart';

void main() {
  test('civil clock formats fields, including seconds', () {
    final now = DateTime(2026, 12, 20, 16, 5, 9);
    expect(formatCivilTime(now), '16:05:09');
    expect(formatCivilDate(now), '12月20日 星期日');
  });

  test('native wall clock wins even if Dart looks fine', () {
    final dart = DateTime(1970, 1, 1, 8, 19);
    final native = DateTime(2026, 12, 20, 11, 21, 3);
    expect(resolveDeviceLocal(dartNow: dart, nativeNow: native), native);
    expect(formatCivilDate(native), isNot(contains('1月1日')));
  });

  test('epoch 1月1日 08:xx is rejected, never shown', () {
    final epoch = DateTime(1970, 1, 1, 8, 52, 57);
    expect(isPlausibleCivil(epoch), isFalse);
    expect(formatCivilDate(epoch), '时间同步中');
    expect(formatCivilTime(epoch), '--:--:--');
    expect(formatCivilDate(epoch), isNot(contains('1月1日')));
    expect(civilFromFields(year: 1970, month: 1, day: 1, hour: 8, minute: 52), isNull);
  });

  test('parseWallClock reads ISO text, list, and map', () {
    expect(
      parseWallClock('2026-12-20T16:05:09'),
      DateTime(2026, 12, 20, 16, 5, 9),
    );
    expect(
      parseWallClock('2026-12-20 16:05:09'),
      DateTime(2026, 12, 20, 16, 5, 9),
    );
    expect(
      parseWallClock('1970-01-01T08:52:57'),
      isNull,
    );
    expect(
      parseWallClock([2026, 12, 20, 16, 5, 9, 7]),
      DateTime(2026, 12, 20, 16, 5, 9),
    );
    expect(
      parseWallClock({
        'year': 2026,
        'month': 12,
        'day': 20,
        'hour': 16,
        'minute': 5,
        'second': 9,
      }),
      DateTime(2026, 12, 20, 16, 5, 9),
    );
  });

  test('CivilClock ticks from a plausible anchor', () {
    var elapsed = 0;
    final clock = CivilClock(elapsedMillis: () => elapsed);
    expect(clock.hasAnchor, isFalse);
    clock.accept(DateTime(1970, 1, 1, 8, 52));
    expect(clock.hasAnchor, isFalse);
    clock.accept(DateTime(2026, 12, 20, 11, 52, 0));
    expect(clock.hasAnchor, isTrue);
    elapsed = 1500;
    expect(clock.now(), DateTime(2026, 12, 20, 11, 52, 1, 500));
  });
}
