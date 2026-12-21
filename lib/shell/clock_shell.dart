import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/ui/assistant_tab.dart';
import 'package:tablet_clock/native/app_launcher.dart';
import 'package:tablet_clock/assistant/ui/settings_screen.dart';
import 'package:tablet_clock/ring/ring_screen.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/tabs/alarm/alarm_tab.dart';
import 'package:tablet_clock/tabs/stopwatch/stopwatch_tab.dart';
import 'package:tablet_clock/tabs/timer/timer_tab.dart';
import 'package:tablet_clock/tabs/world_clock/world_clock_tab.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class ClockShell extends StatefulWidget {
  const ClockShell({super.key, required this.state});

  final ClockState state;

  static const _tabs = [
    (icon: Icons.record_voice_over, label: '助手'),
    (icon: Icons.language, label: '世界时钟'),
    (icon: Icons.alarm, label: '闹钟'),
    (icon: Icons.timer, label: '秒表'),
    (icon: Icons.hourglass_bottom, label: '计时器'),
  ];

  @override
  State<ClockShell> createState() => _ClockShellState();
}

class _ClockShellState extends State<ClockShell> with WidgetsBindingObserver {
  Timer? _tick;
  final AppLauncher _apps = const AppLauncher();
  bool _askingReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apps.listen(_askReturn);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      unawaited(widget.state.tickClock());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.state.assistant.onClockForeground());
    }
  }

  Future<void> _askReturn(String packageName, String label) async {
    if (!mounted || _askingReturn) return;
    _askingReturn = true;
    final end = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _ReturnDialog(
          label: label,
          onShown: () {
            unawaited(_apps.shown());
          },
        );
      },
    );
    _askingReturn = false;
    if (!mounted || end == null) return;
    await _apps.choose(end: end);
    if (!mounted || !end) return;
    widget.state.selectTab(0);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: ClockColors.bg,
          body: Stack(
            children: [
              Column(
                children: [
                  Expanded(
                    child: IndexedStack(
                      index: state.tabIndex,
                      children: [
                        AssistantTab(
                          assistant: state.assistant,
                          bridge: state.bridge,
                          now: () => state.clockNow,
                        ),
                        WorldClockTab(state: state),
                        AlarmTab(state: state),
                        StopwatchTab(state: state),
                        TimerTab(state: state),
                      ],
                    ),
                  ),
                  _TabBar(
                    index: state.tabIndex,
                    onSelect: state.selectTab,
                    onSettings: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AssistantSettingsScreen(
                            assistant: state.assistant,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              if (state.isRinging)
                Positioned.fill(
                  child: RingScreen(
                    kind: state.ringKind ?? 'alarm',
                    id: state.ringId ?? '',
                    label: state.ringLabel ?? '',
                    soundId: state.ringSoundId ?? 'radar',
                    bridge: state.bridge,
                    onClosed: () {
                      unawaited(state.closeRing());
                      state.markTimerConsumed();
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ReturnDialog extends StatefulWidget {
  const _ReturnDialog({required this.label, required this.onShown});

  final String label;
  final VoidCallback onShown;

  @override
  State<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<_ReturnDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onShown();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        key: const ValueKey('assistant-app-return'),
        backgroundColor: ClockColors.surface,
        title: const Text('回到时钟'),
        content: Text('${widget.label} 还在运行。可以让它在后台继续，也可以结束它。'),
        actions: [
          TextButton(
            key: const ValueKey('assistant-app-keep'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('留在后台'),
          ),
          TextButton(
            key: const ValueKey('assistant-app-end'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('结束应用'),
          ),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.index,
    required this.onSelect,
    required this.onSettings,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 76,
      decoration: const BoxDecoration(
        color: ClockColors.bg,
        border: Border(top: BorderSide(color: ClockColors.hairline)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < ClockShell._tabs.length; i++)
            Expanded(
              child: _TabButton(
                key: ValueKey('tab-$i'),
                icon: ClockShell._tabs[i].icon,
                label: ClockShell._tabs[i].label,
                selected: i == index,
                onTap: () => onSelect(i),
              ),
            ),
          Expanded(
            child: _TabButton(
              key: const ValueKey('assistant-settings'),
              icon: Icons.settings,
              label: '设置',
              selected: false,
              onTap: onSettings,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? ClockColors.orange : ClockColors.secondary;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64, minWidth: 64),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
