import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/calendar_command.dart';
import 'package:tablet_clock/assistant/civil_time.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/ui/circular_album.dart';
import 'package:tablet_clock/native/alarm_bridge.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

/// Landscape kiosk home: left ~2/3 circular album + live clock, right 1/3
/// 今日日程. Speak the wake word, then talk — no text field.
/// Settings is a small gear at the bottom-right. 家教 and 物联 are not here.
class AssistantTab extends StatefulWidget {
  const AssistantTab({
    super.key,
    required this.assistant,
    this.bridge,
    this.now,
  });

  final AssistantState assistant;
  final AlarmBridge? bridge;

  /// Tests inject a fixed civil time. Production uses device local.
  final DateTime Function()? now;

  @override
  State<AssistantTab> createState() => _AssistantTabState();
}

class _AssistantTabState extends State<AssistantTab> {
  Timer? _tick;
  final _civil = CivilClock();
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.assistant.addListener(_onChange);
    _civil.accept(_dartNow());
    _now = _civil.now();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_civil.hasAnchor) {
        setState(() => _now = _civil.now());
      }
      unawaited(_syncNow());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(widget.assistant.bootstrapAfterFirstFrame());
      unawaited(_syncNow());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.assistant.removeListener(_onChange);
    super.dispose();
  }

  DateTime _displayNow() => widget.now?.call() ?? _now;

  DateTime _dartNow() => widget.now?.call() ?? DateTime.now();

  Future<void> _syncNow() async {
    if (widget.now != null) {
      if (!mounted) return;
      setState(() => _now = widget.now!());
      return;
    }
    DateTime? native;
    try {
      native = await widget.bridge?.wallClock();
    } catch (_) {
      native = null;
    }
    _civil.accept(native);
    if (!_civil.hasAnchor) {
      _civil.accept(_dartNow());
    }
    if (!_civil.hasAnchor) {
      _civil.accept(widget.assistant.weatherNow?.wallTime);
    }
    if (!mounted) return;
    setState(() => _now = _civil.now());
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _editCity() async {
    final controller = TextEditingController(
      text: widget.assistant.prefs.weatherCity,
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: ClockColors.surface,
          title: const Text('天气城市'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '北京',
              helperText: '只用于天气，不是时区',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('保存', style: TextStyle(color: ClockColors.orange)),
            ),
          ],
        );
      },
    );
    final city = controller.text.trim();
    controller.dispose();
    if (ok != true) return;
    await widget.assistant.setWeatherCity(city.isEmpty ? '北京' : city);
  }

  Widget _clockBlock(AssistantState assistant, ChatTurn? last) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatCivilTime(_displayNow()),
          key: const ValueKey('assistant-time'),
          style: const TextStyle(
            fontSize: 108,
            height: 0.95,
            fontWeight: FontWeight.w300,
            letterSpacing: -3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          formatCivilDate(_displayNow()),
          key: const ValueKey('assistant-date'),
          style: const TextStyle(
            color: ClockColors.secondary,
            fontSize: 26,
          ),
        ),
        const SizedBox(height: 10),
        InkWell(
          key: const ValueKey('assistant-weather-city'),
          onTap: _editCity,
          child: Text(
            _weatherChip(),
            style: const TextStyle(
              color: ClockColors.orange,
              fontSize: 18,
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 420,
          child: Text(
            last == null ? assistant.statusLine : last.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ClockColors.secondary,
              fontSize: 18,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: const ValueKey('assistant-mic'),
              tooltip: assistant.conversationOpen ? '结束对话' : '开始对话',
              onPressed: assistant.toggleConversation,
              iconSize: 32,
              icon: Icon(
                assistant.conversationOpen ? Icons.mic : Icons.mic_none,
                color: assistant.phase == TalkPhase.listening
                    ? ClockColors.orange
                    : ClockColors.secondary,
              ),
            ),
            IconButton(
              tooltip: '新对话',
              onPressed: assistant.newConversation,
              iconSize: 32,
              icon: const Icon(
                Icons.add_comment_outlined,
                color: ClockColors.secondary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _agendaPane(AssistantState assistant) {
    final events = List<AgendaEvent>.from(assistant.todayEvents)
      ..sort((a, b) => a.start.compareTo(b.start));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ClockColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '今日日程',
              key: ValueKey('assistant-today-agenda'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: events.isEmpty
                  ? const Text(
                      '没有日程',
                      style: TextStyle(
                        color: ClockColors.secondary,
                        fontSize: 16,
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: events.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final event = events[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatAgendaTime(event.start),
                              style: const TextStyle(
                                color: ClockColors.orange,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              event.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    key: const ValueKey('assistant-agenda-add'),
                    onPressed: () => _addTodayEvent(context, assistant),
                    icon: const Icon(Icons.add, color: ClockColors.orange),
                    label: const Text('添加日程'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    key: const ValueKey('assistant-agenda-sync'),
                    onPressed: () {
                      unawaited(assistant.syncTodayAgenda());
                    },
                    icon: const Icon(Icons.sync, color: ClockColors.orange),
                    label: const Text('同步'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _weatherChip() {
    final city = widget.assistant.prefs.weatherCity.trim().isEmpty
        ? '北京'
        : widget.assistant.prefs.weatherCity.trim();
    final now = widget.assistant.weatherNow;
    if (now != null) {
      return '$city  ${now.temperatureC}°  ${now.summary}';
    }
    if (widget.assistant.weatherFailed) return '$city  天气暂时不可用';
    return '$city  点这里设置城市';
  }

  @override
  Widget build(BuildContext context) {
    final assistant = widget.assistant;
    final turns = assistant.session?.turns ?? const <ChatTurn>[];
    final last = turns.isEmpty ? null : turns.last;
    return Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 28, 8),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final widthCap = box.maxWidth * 2 / 3 - 48;
                    final cap = math.min(
                      box.maxHeight,
                      math.min(400.0, widthCap),
                    );
                    final floor = math.min(240.0, cap);
                    final side = (box.maxHeight * 0.62).clamp(floor, cap);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              CircularAlbum(
                                photos: assistant.albumPhotos,
                                size: side,
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: _clockBlock(assistant, last),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 1,
                          child: _agendaPane(assistant),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
    );
  }
}

Future<void> _addTodayEvent(BuildContext context, AssistantState assistant) async {
  final title = TextEditingController();
  var when = assistant.wallNow;
  final added = await showDialog<bool>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setLocal) {
          return AlertDialog(
            backgroundColor: ClockColors.surface,
            title: const Text('添加今日日程'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: title,
                  autofocus: true,
                  style: const TextStyle(fontSize: 20),
                  decoration: const InputDecoration(
                    hintText: '标题',
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.fromDateTime(when),
                      );
                      if (picked == null) return;
                      setLocal(() {
                        when = DateTime(
                          when.year,
                          when.month,
                          when.day,
                          picked.hour,
                          picked.minute,
                        );
                      });
                    },
                    child: Text(
                      '时间 ${formatAgendaTime(when)}',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
              ],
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
          );
        },
      );
    },
  );
  final text = title.text.trim();
  title.dispose();
  if (added != true || text.isEmpty) return;
  await assistant.addTodayEvent(title: text, start: when);
}
