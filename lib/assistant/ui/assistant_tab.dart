import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/civil_time.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/ui/circular_album.dart';
import 'package:tablet_clock/assistant/ui/settings_screen.dart';
import 'package:tablet_clock/native/alarm_bridge.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

/// Landscape kiosk home: compact circular photo album, live device clock,
/// weather city, one input row. Settings is a small gear at the bottom-right.
/// 家教 and 物联 are not here.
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
  final _input = TextEditingController();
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
    _input.dispose();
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
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 56, 8),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final album = (box.maxHeight * 0.34).clamp(112.0, 156.0);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        CircularAlbum(
                          photos: assistant.albumPhotos,
                          size: album,
                        ),
                        const SizedBox(width: 28),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Column(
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
                                    width: 520,
                                    child: Text(
                                      last == null
                                          ? assistant.statusLine
                                          : last.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: ClockColors.secondary,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  SizedBox(
                                    width: 520,
                                    child: Text(
                                      assistant.albumStatus,
                                      key: const ValueKey('assistant-album-status'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: ClockColors.secondary,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('assistant-input'),
                      controller: _input,
                      onSubmitted: (_) => _sendField(),
                      style: const TextStyle(color: ClockColors.text, fontSize: 18),
                      decoration: InputDecoration(
                        hintText: assistant.conversationOpen
                            ? '正在听，也可以打字'
                            : '输入要说的话，或说唤醒词',
                        hintStyle: const TextStyle(color: ClockColors.secondary),
                        filled: true,
                        fillColor: ClockColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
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
        ),
        Positioned(
          right: 4,
          bottom: 4,
          child: IconButton(
            key: const ValueKey('assistant-settings'),
            tooltip: '设置',
            iconSize: 22,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings, size: 22, color: ClockColors.secondary),
          ),
        ),
      ],
    );
  }
}
