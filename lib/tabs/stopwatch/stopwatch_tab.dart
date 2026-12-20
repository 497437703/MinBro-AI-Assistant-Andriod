import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/data/stopwatch_controller.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/theme/clock_theme.dart';
import 'package:tablet_clock/widgets/round_control.dart';

class StopwatchTab extends StatefulWidget {
  const StopwatchTab({super.key, required this.state});

  final ClockState state;

  @override
  State<StopwatchTab> createState() => _StopwatchTabState();
}

class _StopwatchTabState extends State<StopwatchTab> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (widget.state.stopwatch.snapshot.running && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  int get _now => widget.state.elapsed.now();

  @override
  Widget build(BuildContext context) {
    final sw = widget.state.stopwatch;
    final snap = sw.snapshot;
    final elapsed = snap.elapsed(_now);
    final idle = !snap.running && snap.accumulated == 0;
    final running = snap.running;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 12),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  formatStopwatch(elapsed),
                  style: const TextStyle(
                    fontSize: 84,
                    fontWeight: FontWeight.w200,
                    letterSpacing: 2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 36),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (idle)
                      RoundControl(
                        label: '复位',
                        color: ClockColors.secondary,
                        enabled: false,
                        onPressed: null,
                      )
                    else if (running)
                      RoundControl(
                        label: '计次',
                        color: ClockColors.secondary,
                        filled: true,
                        onPressed: () {
                          sw.lap(_now);
                          setState(() {});
                        },
                      )
                    else
                      RoundControl(
                        label: '复位',
                        color: ClockColors.secondary,
                        filled: true,
                        onPressed: () {
                          sw.reset();
                          setState(() {});
                        },
                      ),
                    const SizedBox(width: 48),
                    if (running)
                      RoundControl(
                        label: '停止',
                        color: ClockColors.red,
                        filled: true,
                        onPressed: () {
                          sw.stop(_now);
                          setState(() {});
                        },
                      )
                    else
                      RoundControl(
                        label: '开始',
                        color: ClockColors.orange,
                        filled: true,
                        onPressed: () {
                          sw.start(_now);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          Container(width: 1, color: ClockColors.hairline),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(left: 24),
              child: snap.laps.isEmpty
                  ? const Center(
                      child: Text(
                        '计次',
                        style: TextStyle(color: ClockColors.secondary, fontSize: 20),
                      ),
                    )
                  : ListView.builder(
                      itemCount: snap.laps.length,
                      itemBuilder: (context, i) {
                        final index = snap.laps.length - 1 - i;
                        final total = snap.laps[index];
                        final delta = lapDelta(snap.laps, index);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 88,
                                child: Text(
                                  '计次 ${index + 1}',
                                  style: const TextStyle(
                                    color: ClockColors.secondary,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  formatStopwatch(delta),
                                  style: const TextStyle(fontSize: 22),
                                ),
                              ),
                              Text(
                                formatStopwatch(total),
                                style: const TextStyle(
                                  color: ClockColors.secondary,
                                  fontSize: 20,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
