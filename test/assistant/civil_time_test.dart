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
}
