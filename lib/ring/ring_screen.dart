import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tablet_clock/native/alarm_bridge.dart';
import 'package:tablet_clock/theme/clock_theme.dart';
import 'package:tablet_clock/widgets/round_control.dart';

class RingScreen extends StatelessWidget {
  RingScreen({
    super.key,
    required this.kind,
    required this.id,
    required this.label,
    required this.soundId,
    this.onClosed,
    AlarmBridge? bridge,
  }) : bridge = bridge ?? AlarmBridge.noop;

  final String kind;
  final String id;
  final String label;
  final String soundId;
  final VoidCallback? onClosed;
  final AlarmBridge bridge;

  factory RingScreen.fromRoute(String route, {AlarmBridge? bridge}) {
    final uri = Uri.parse(route);
    return RingScreen(
      kind: uri.queryParameters['kind'] ?? 'alarm',
      id: uri.queryParameters['id'] ?? '',
      label: uri.queryParameters['label'] ?? '',
      soundId: uri.queryParameters['sound'] ?? 'radar',
      bridge: bridge ?? AlarmBridge(),
    );
  }

  bool get isTimer => kind == 'timer';

  String get title => isTimer ? '计时器' : '闹钟';

  @override
  Widget build(BuildContext context) {
    final shown = label.isEmpty ? title : label;
    return Scaffold(
      backgroundColor: ClockColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Column(
            children: [
              const Spacer(),
              Text(
                title,
                style: const TextStyle(color: ClockColors.secondary, fontSize: 22),
              ),
              const SizedBox(height: 12),
              Text(
                shown,
                style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w400),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  RoundControl(
                    label: '关闭',
                    color: ClockColors.secondary,
                    filled: true,
                    onPressed: () async {
                      await bridge.dismissRing();
                      onClosed?.call();
                      if (onClosed == null) await SystemNavigator.pop();
                    },
                  ),
                  if (!isTimer)
                    RoundControl(
                      label: '稍后提醒',
                      color: ClockColors.orange,
                      filled: true,
                      onPressed: () async {
                        await bridge.snooze(
                          id: id,
                          label: label,
                          soundId: soundId,
                        );
                        onClosed?.call();
                        if (onClosed == null) await SystemNavigator.pop();
                      },
                    )
                  else
                    RoundControl(
                      label: '+1 分钟',
                      color: ClockColors.orange,
                      filled: true,
                      onPressed: () async {
                        await bridge.snooze(
                          id: id,
                          label: label,
                          soundId: soundId,
                          minutes: 1,
                        );
                        onClosed?.call();
                        if (onClosed == null) await SystemNavigator.pop();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
