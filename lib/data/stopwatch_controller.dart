class StopwatchSnapshot {
  const StopwatchSnapshot({
    required this.running,
    required this.startedElapsed,
    required this.accumulated,
    required this.laps,
  });

  final bool running;
  final int startedElapsed;
  final int accumulated;
  final List<int> laps;

  int elapsed(int nowElapsed) {
    if (running) {
      return accumulated + (nowElapsed - startedElapsed);
    }
    return accumulated;
  }
}

class StopwatchController {
  StopwatchSnapshot snapshot = const StopwatchSnapshot(
    running: false,
    startedElapsed: 0,
    accumulated: 0,
    laps: [],
  );

  void start(int nowElapsed) {
    if (snapshot.running) return;
    snapshot = StopwatchSnapshot(
      running: true,
      startedElapsed: nowElapsed,
      accumulated: snapshot.accumulated,
      laps: snapshot.laps,
    );
  }

  void stop(int nowElapsed) {
    if (!snapshot.running) return;
    snapshot = StopwatchSnapshot(
      running: false,
      startedElapsed: 0,
      accumulated: snapshot.elapsed(nowElapsed),
      laps: snapshot.laps,
    );
  }

  void reset() {
    snapshot = const StopwatchSnapshot(
      running: false,
      startedElapsed: 0,
      accumulated: 0,
      laps: [],
    );
  }

  void lap(int nowElapsed) {
    if (!snapshot.running) return;
    final total = snapshot.elapsed(nowElapsed);
    snapshot = StopwatchSnapshot(
      running: true,
      startedElapsed: snapshot.startedElapsed,
      accumulated: snapshot.accumulated,
      laps: [...snapshot.laps, total],
    );
  }
}

String formatStopwatch(int ms) {
  final cs = (ms ~/ 10) % 100;
  final s = (ms ~/ 1000) % 60;
  final m = (ms ~/ 60000) % 60;
  final h = ms ~/ 3600000;
  String two(int n) => n.toString().padLeft(2, '0');
  if (h > 0) return '$h:${two(m)}:${two(s)}.${two(cs)}';
  return '${two(m)}:${two(s)}.${two(cs)}';
}

int lapDelta(List<int> laps, int index) {
  final current = laps[index];
  final previous = index == 0 ? 0 : laps[index - 1];
  return current - previous;
}
