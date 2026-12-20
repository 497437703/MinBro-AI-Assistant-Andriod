import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/data/stopwatch_controller.dart';

void main() {
  test('elapsedRealtime-style ticks do not use wall clock', () {
    final sw = StopwatchController();
    sw.start(1_000);
    expect(sw.snapshot.elapsed(1_250), 250);
    sw.lap(1_400);
    expect(sw.snapshot.laps, [400]);
    sw.stop(2_000);
    expect(sw.snapshot.elapsed(9_999), 1_000);
    sw.start(5_000);
    expect(sw.snapshot.elapsed(5_100), 1_100);
    sw.reset();
    expect(sw.snapshot.elapsed(8_000), 0);
  });

  test('format shows hundredths and hours after 59:59', () {
    expect(formatStopwatch(12340), '00:12.34');
    expect(formatStopwatch(3600000), '1:00:00.00');
  });

  test('lap delta is versus previous lap', () {
    expect(lapDelta([100, 250, 400], 0), 100);
    expect(lapDelta([100, 250, 400], 1), 150);
  });
}
