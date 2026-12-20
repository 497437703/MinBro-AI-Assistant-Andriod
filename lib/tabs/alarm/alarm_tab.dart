import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/data/alarm_store.dart';
import 'package:tablet_clock/data/sound_catalog.dart';
import 'package:tablet_clock/data/world_clock_store.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/theme/clock_theme.dart';
import 'package:tablet_clock/widgets/time_wheel.dart';

class AlarmTab extends StatefulWidget {
  const AlarmTab({super.key, required this.state});

  final ClockState state;

  @override
  State<AlarmTab> createState() => _AlarmTabState();
}

class _AlarmTabState extends State<AlarmTab> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _edit(ClockAlarm alarm) async {
    final result = await showGeneralDialog<ClockAlarm>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: Colors.black54,
      pageBuilder: (context, _, _) {
        return AlarmEditSheet(alarm: alarm);
      },
    );
    if (result == null) return;
    await widget.state.alarms.upsert(result);
    await widget.state.saveAlarms();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.state.deviceZone.now();
    final next = nextUpcoming(widget.state.alarms.alarms, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: widget.state.toggleAlarmEditing,
                child: Text(
                  widget.state.alarmEditing ? '完成' : '编辑',
                  style: const TextStyle(color: ClockColors.orange, fontSize: 20),
                ),
              ),
              const Spacer(),
              const Text('闹钟', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(
                onPressed: () => _edit(newAlarm(now: now)),
                iconSize: 32,
                tooltip: '添加闹钟',
                icon: const Icon(Icons.add, color: ClockColors.orange),
              ),
            ],
          ),
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '下次 ${formatHmm(next)}',
                style: const TextStyle(color: ClockColors.secondary, fontSize: 16),
              ),
            ),
          Expanded(
            child: widget.state.alarms.alarms.isEmpty
                ? const Center(
                    child: Text(
                      '没有闹钟',
                      style: TextStyle(color: ClockColors.secondary, fontSize: 22),
                    ),
                  )
                : ListView.builder(
                    itemCount: widget.state.alarms.alarms.length,
                    itemBuilder: (context, i) {
                      final alarm = widget.state.alarms.alarms[i];
                      return _AlarmRow(
                        alarm: alarm,
                        editing: widget.state.alarmEditing,
                        onToggle: (v) async {
                          await widget.state.alarms.upsert(alarm.copyWith(enabled: v));
                          await widget.state.saveAlarms();
                        },
                        onEdit: () => _edit(alarm),
                        onDelete: () async {
                          await widget.state.alarms.remove(alarm.id);
                          await widget.state.saveAlarms();
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AlarmRow extends StatelessWidget {
  const _AlarmRow({
    required this.alarm,
    required this.editing,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final ClockAlarm alarm;
  final bool editing;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: editing ? null : onEdit,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: ClockColors.hairline)),
        ),
        child: Row(
          children: [
            if (editing)
              IconButton(
                onPressed: onDelete,
                icon: const Icon(Icons.remove_circle, color: ClockColors.red, size: 32),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alarm.timeLabel,
                    style: TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.w300,
                      height: 1,
                      color: alarm.enabled ? ClockColors.text : ClockColors.secondary,
                    ),
                  ),
                  if (alarm.subtitle.isNotEmpty)
                    Text(
                      alarm.subtitle,
                      style: const TextStyle(color: ClockColors.secondary, fontSize: 18),
                    ),
                ],
              ),
            ),
            Transform.scale(
              scale: 1.15,
              child: CupertinoSwitch(
                value: alarm.enabled,
                activeTrackColor: ClockColors.orange,
                onChanged: onToggle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AlarmEditSheet extends StatefulWidget {
  const AlarmEditSheet({super.key, required this.alarm});

  final ClockAlarm alarm;

  @override
  State<AlarmEditSheet> createState() => _AlarmEditSheetState();
}

class _AlarmEditSheetState extends State<AlarmEditSheet> {
  late int hour;
  late int minute;
  late int repeatDays;
  late String label;
  late String soundId;
  late bool snooze;
  late final TextEditingController _labelController;

  @override
  void initState() {
    super.initState();
    hour = widget.alarm.hour;
    minute = widget.alarm.minute;
    repeatDays = widget.alarm.repeatDays;
    label = widget.alarm.label;
    soundId = widget.alarm.soundId;
    snooze = widget.alarm.snooze;
    _labelController = TextEditingController(text: label);
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: ClockColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消', style: TextStyle(color: ClockColors.orange, fontSize: 18)),
                    ),
                    const Spacer(),
                    const Text('闹钟', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(
                          context,
                          widget.alarm.copyWith(
                            hour: hour,
                            minute: minute,
                            repeatDays: repeatDays,
                            label: label,
                            soundId: soundId,
                            snooze: snooze,
                            enabled: true,
                          ),
                        );
                      },
                      child: const Text('存储', style: TextStyle(color: ClockColors.orange, fontSize: 18)),
                    ),
                  ],
                ),
                SizedBox(
                  height: 180,
                  child: Row(
                    children: [
                      Expanded(
                        child: TimeWheel(
                          min: 0,
                          max: 23,
                          value: hour,
                          unit: '小时',
                          onChanged: (v) => setState(() => hour = v),
                        ),
                      ),
                      Expanded(
                        child: TimeWheel(
                          min: 0,
                          max: 59,
                          value: minute,
                          unit: '分钟',
                          onChanged: (v) => setState(() => minute = v),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < 7; i++)
                      ChoiceChip(
                        label: Text(const ['日', '一', '二', '三', '四', '五', '六'][i]),
                        selected: repeatDays & (1 << i) != 0,
                        selectedColor: ClockColors.orange,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              repeatDays |= 1 << i;
                            } else {
                              repeatDays &= ~(1 << i);
                            }
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _labelController,
                  style: const TextStyle(color: ClockColors.text, fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: '标签',
                    labelStyle: TextStyle(color: ClockColors.secondary),
                  ),
                  onChanged: (v) => label = v,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('提示音'),
                  trailing: Text(
                    soundById(soundId).labelZh,
                    style: const TextStyle(color: ClockColors.secondary, fontSize: 18),
                  ),
                  onTap: () async {
                    final picked = await showModalBottomSheet<String>(
                      context: context,
                      backgroundColor: ClockColors.surface,
                      builder: (context) {
                        return ListView(
                          children: [
                            for (final s in kClockSounds)
                              ListTile(
                                title: Text(s.labelZh),
                                onTap: () => Navigator.pop(context, s.id),
                              ),
                          ],
                        );
                      },
                    );
                    if (picked != null) setState(() => soundId = picked);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('稍后提醒'),
                  subtitle: const Text('贪睡 9 分钟', style: TextStyle(color: ClockColors.secondary)),
                  value: snooze,
                  activeThumbColor: ClockColors.orange,
                  onChanged: (v) => setState(() => snooze = v),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
