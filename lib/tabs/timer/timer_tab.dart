import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/data/sound_catalog.dart';
import 'package:tablet_clock/data/timer_store.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/theme/clock_theme.dart';
import 'package:tablet_clock/widgets/round_control.dart';
import 'package:tablet_clock/widgets/time_wheel.dart';

class TimerTab extends StatefulWidget {
  const TimerTab({super.key, required this.state});

  final ClockState state;

  @override
  State<TimerTab> createState() => _TimerTabState();
}

class _TimerTabState extends State<TimerTab> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) async {
      if (!mounted) return;
      final active = widget.state.timer.active;
      if (active == null) return;
      setState(() {});
      if (active.running) {
        await widget.state.maybeFireTimer(widget.state.deviceZone.now());
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  TimerStore get t => widget.state.timer;

  @override
  Widget build(BuildContext context) {
    final active = t.active;
    if (active != null) {
      return _RunningTimer(state: widget.state);
    }
    return _IdleTimer(state: widget.state);
  }
}

class _IdleTimer extends StatelessWidget {
  const _IdleTimer({required this.state});

  final ClockState state;

  @override
  Widget build(BuildContext context) {
    final t = state.timer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 12),
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Row(
              children: [
                Expanded(
                  child: TimeWheel(
                    min: 0,
                    max: 23,
                    value: t.pickerHours,
                    unit: '小时',
                    onChanged: (v) => t.setPicker(hours: v).then((_) => state.bump()),
                  ),
                ),
                Expanded(
                  child: TimeWheel(
                    min: 0,
                    max: 59,
                    value: t.pickerMinutes,
                    unit: '分钟',
                    onChanged: (v) => t.setPicker(minutes: v).then((_) => state.bump()),
                  ),
                ),
                Expanded(
                  child: TimeWheel(
                    min: 0,
                    max: 59,
                    value: t.pickerSeconds,
                    unit: '秒',
                    onChanged: (v) => t.setPicker(seconds: v).then((_) => state.bump()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RowTile(
                  title: '标签',
                  value: t.label,
                  onTap: () async {
                    final value = await _prompt(context, '标签', t.label);
                    if (value != null) {
                      t.label = value;
                      state.bump();
                    }
                  },
                ),
                _RowTile(
                  title: '提示音',
                  value: soundById(t.soundId).labelZh,
                  onTap: () async {
                    final picked = await showModalBottomSheet<String>(
                      context: context,
                      backgroundColor: ClockColors.surface,
                      builder: (context) {
                        return ListView(
                          children: [
                            for (final s in kClockSounds)
                              ListTile(
                                title: Text(s.labelZh, style: const TextStyle(fontSize: 20)),
                                onTap: () => Navigator.pop(context, s.id),
                              ),
                          ],
                        );
                      },
                    );
                    if (picked != null) {
                      t.soundId = picked;
                      state.bump();
                    }
                  },
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 12, bottom: 6),
                  child: Text('最近', style: TextStyle(color: ClockColors.secondary, fontSize: 16)),
                ),
                Expanded(
                  child: t.recents.isEmpty
                      ? const Text('暂无', style: TextStyle(color: ClockColors.secondary))
                      : ListView(
                          children: [
                            for (final r in t.recents)
                              GestureDetector(
                                onLongPress: () async {
                                  await t.removeRecent(r.durationSec, r.label);
                                  state.bump();
                                },
                                onTap: () async {
                                  await t.applyRecent(r);
                                  state.bump();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(
                                    '${formatDurationSec(r.durationSec)}  ${r.label}',
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: RoundControl(
                    key: const ValueKey('timer-play'),
                    label: '开始',
                    icon: Icons.play_arrow_rounded,
                    color: ClockColors.orange,
                    filled: true,
                    enabled: t.pickerTotalSec > 0,
                    onPressed: t.pickerTotalSec == 0
                        ? null
                        : () async {
                            await t.start(state.deviceZone.now());
                            state.markTimerConsumed();
                            await state.saveTimer();
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RunningTimer extends StatelessWidget {
  const _RunningTimer({required this.state});

  final ClockState state;

  @override
  Widget build(BuildContext context) {
    final t = state.timer;
    final active = t.active!;
    final remaining = active.remainingMs(state.deviceZone.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
      child: Column(
        children: [
          Text(
            active.label,
            style: const TextStyle(color: ClockColors.secondary, fontSize: 22),
          ),
          const Spacer(),
          Text(
            formatTimerRemaining(remaining),
            style: const TextStyle(
              fontSize: 96,
              fontWeight: FontWeight.w200,
              letterSpacing: 2,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              RoundControl(
                label: '取消',
                color: ClockColors.secondary,
                filled: true,
                onPressed: () async {
                  await t.cancel();
                  state.markTimerConsumed();
                  await state.saveTimer();
                },
              ),
              if (active.running)
                RoundControl(
                  label: '暂停',
                  color: ClockColors.orange,
                  filled: true,
                  onPressed: () async {
                    await t.pause(state.deviceZone.now());
                    await state.saveTimer();
                  },
                )
              else
                RoundControl(
                  label: '继续',
                  color: ClockColors.orange,
                  filled: true,
                  onPressed: () async {
                    await t.resume(state.deviceZone.now());
                    await state.saveTimer();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.title,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 20)),
            const Spacer(),
            Text(value, style: const TextStyle(color: ClockColors.secondary, fontSize: 20)),
            const Icon(Icons.chevron_right, color: ClockColors.secondary),
          ],
        ),
      ),
    );
  }
}

Future<String?> _prompt(BuildContext context, String title, String current) {
  final controller = TextEditingController(text: current);
  return showDialog<String>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: ClockColors.surface,
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: ClockColors.text, fontSize: 20),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('完成', style: TextStyle(color: ClockColors.orange)),
          ),
        ],
      );
    },
  );
}
