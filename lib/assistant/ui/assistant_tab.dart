import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/ui/character_face.dart';
import 'package:tablet_clock/assistant/ui/settings_screen.dart';
import 'package:tablet_clock/assistant/ui/tutor_screen.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class AssistantTab extends StatefulWidget {
  const AssistantTab({super.key, required this.assistant});

  final AssistantState assistant;

  @override
  State<AssistantTab> createState() => _AssistantTabState();
}

class _AssistantTabState extends State<AssistantTab> {
  Timer? _tick;
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.assistant.addListener(_onChange);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.assistant.bootstrapAfterFirstFrame();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.assistant.removeListener(_onChange);
    _input.dispose();
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _sendField() async {
    final text = _input.text;
    _input.clear();
    await widget.assistant.submitUserText(text);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssistantSettingsScreen(assistant: widget.assistant),
      ),
    );
    await widget.assistant.refreshSidePanels();
  }

  Future<void> _openTutor() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TutorScreen(assistant: widget.assistant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assistant = widget.assistant;
    final now = DateTime.now();
    final time = DateFormat('HH:mm').format(now);
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final date = '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
    final backend = assistant.prefs.active;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 280,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: assistant.onWake,
                        child: CharacterFace(mood: assistant.mood, size: 220),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        assistant.statusLine,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: ClockColors.secondary,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        assistant.wakeReady
                            ? '唤醒词「${assistant.prefs.wakePhrase}」'
                            : '唤醒未开启',
                        style: const TextStyle(
                          color: ClockColors.secondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        time,
                        style: const TextStyle(
                          fontSize: 88,
                          height: 1,
                          fontWeight: FontWeight.w300,
                          letterSpacing: -2,
                        ),
                      ),
                      Text(
                        date,
                        style: const TextStyle(
                          color: ClockColors.secondary,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _weatherLine(assistant),
                        style: const TextStyle(
                          color: ClockColors.text,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        backend == null
                            ? '尚未配置模型 · 打开设置'
                            : '${backend.kind.label} · ${backend.displayName}',
                        style: const TextStyle(
                          color: ClockColors.secondary,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(child: _Transcript(session: assistant.session)),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 280,
                  child: _SideColumn(
                    events: assistant.todayEvents,
                    devices: assistant.devices,
                    onToggle: assistant.toggleDevice,
                    onAddEvent: () => _addEvent(assistant),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _ActionChip(
                key: const ValueKey('assistant-tutor'),
                label: '家教',
                onTap: _openTutor,
              ),
              const SizedBox(width: 8),
              _ActionChip(
                label: '新对话',
                onTap: () {
                  assistant.newConversation();
                },
              ),
              const SizedBox(width: 8),
              _ActionChip(
                key: const ValueKey('assistant-settings'),
                label: '设置',
                onTap: _openSettings,
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onLongPressStart: (_) => assistant.beginHoldTalk(),
                onLongPressEnd: (_) => assistant.endHoldTalk(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: assistant.phase == TalkPhase.listening
                        ? ClockColors.orange
                        : ClockColors.surface,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    assistant.phase == TalkPhase.listening ? '松手发送' : '按住说话',
                    style: TextStyle(
                      color: assistant.phase == TalkPhase.listening
                          ? ClockColors.bg
                          : ClockColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('assistant-input'),
                  controller: _input,
                  onSubmitted: (_) => _sendField(),
                  style: const TextStyle(color: ClockColors.text, fontSize: 16),
                  decoration: InputDecoration(
                    hintText: '输入要说的话',
                    hintStyle: const TextStyle(color: ClockColors.secondary),
                    filled: true,
                    fillColor: ClockColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    suffixIcon: IconButton(
                      onPressed: _sendField,
                      icon: const Icon(Icons.send, color: ClockColors.orange),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _weatherLine(AssistantState assistant) {
    final city = assistant.prefs.weatherCity.trim();
    if (city.isEmpty) return '天气城市未设置（不影响时钟时区）';
    final now = assistant.weatherNow;
    if (now != null) return '${now.place} ${now.temperatureC}° ${now.summary}';
    if (assistant.weatherFailed) return '$city 天气暂时不可用';
    return '$city 正在更新天气';
  }

  Future<void> _addEvent(AssistantState assistant) async {
    final title = TextEditingController();
    final picked = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ClockColors.surface,
        title: const Text('添加今日日程'),
        content: TextField(
          controller: title,
          autofocus: true,
          decoration: const InputDecoration(hintText: '标题'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    final text = title.text.trim();
    title.dispose();
    if (picked != true || text.isEmpty) return;
    final now = DateTime.now();
    await assistant.agenda.add(
      title: text,
      start: DateTime(now.year, now.month, now.day, now.hour, now.minute),
    );
    await assistant.refreshSidePanels();
  }
}

class _Transcript extends StatelessWidget {
  const _Transcript({required this.session});

  final ChatSession? session;

  @override
  Widget build(BuildContext context) {
    final turns = session?.turns ?? const <ChatTurn>[];
    if (turns.isEmpty) {
      return const Align(
        alignment: Alignment.topLeft,
        child: Text(
          '对话会显示在这里。点角色、唤醒词或输入框都可以开始。',
          style: TextStyle(color: ClockColors.secondary, fontSize: 16),
        ),
      );
    }
    return ListView.builder(
      itemCount: turns.length,
      itemBuilder: (context, index) {
        final turn = turns[index];
        final mine = turn.role == SessionRole.user;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFF2A2418) : ClockColors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(turn.text, style: const TextStyle(fontSize: 16)),
          ),
        );
      },
    );
  }
}

class _SideColumn extends StatelessWidget {
  const _SideColumn({
    required this.events,
    required this.devices,
    required this.onToggle,
    required this.onAddEvent,
  });

  final List<AgendaEvent> events;
  final List<HaDevice> devices;
  final Future<void> Function(HaDevice device) onToggle;
  final VoidCallback onAddEvent;

  @override
  Widget build(BuildContext context) {
    final lights = devices.where((d) => d.kind == HomeDeviceKind.light);
    final covers = devices.where((d) => d.kind == HomeDeviceKind.cover);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('今日日程', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const Spacer(),
            IconButton(
              onPressed: onAddEvent,
              tooltip: '添加日程',
              icon: const Icon(Icons.add, color: ClockColors.orange),
            ),
          ],
        ),
        if (events.isEmpty)
          const Text('没有日程', style: TextStyle(color: ClockColors.secondary))
        else
          ...events.take(4).map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${DateFormat('HH:mm').format(e.start)}  ${e.title}',
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
        const SizedBox(height: 16),
        const Text('灯', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        if (lights.isEmpty)
          const Text('未连接 Home Assistant', style: TextStyle(color: ClockColors.secondary, fontSize: 14))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final device in lights)
                _DeviceChip(device: device, onTap: () => onToggle(device)),
            ],
          ),
        const SizedBox(height: 14),
        const Text('窗帘', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        if (covers.isEmpty)
          const Text('没有窗帘实体', style: TextStyle(color: ClockColors.secondary, fontSize: 14))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final device in covers)
                _DeviceChip(device: device, onTap: () => onToggle(device)),
            ],
          ),
      ],
    );
  }
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({required this.device, required this.onTap});

  final HaDevice device;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: device.isOn ? const Color(0xFF3A2E14) : ClockColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          '${device.isOn ? '开' : '关'} ${device.name}',
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: ClockColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(label, style: const TextStyle(fontSize: 16)),
      ),
    );
  }
}
