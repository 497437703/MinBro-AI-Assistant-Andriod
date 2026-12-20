import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/civil_time.dart';
import 'package:tablet_clock/data/alarm_store.dart';
import 'package:tablet_clock/data/device_zone.dart';
import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/stopwatch_controller.dart';
import 'package:tablet_clock/data/timer_store.dart';
import 'package:tablet_clock/data/world_clock_store.dart';
import 'package:tablet_clock/native/alarm_bridge.dart';

class ClockState extends ChangeNotifier {
  ClockState({
    required this.store,
    required this.alarms,
    required this.timer,
    required this.world,
    required this.stopwatch,
    required this.deviceZone,
    required this.bridge,
    required this.assistant,
    ElapsedClock? elapsed,
    CivilClock? civil,
  })  : elapsed = elapsed ?? ElapsedClock(),
        civil = civil ?? CivilClock() {
    this.civil.accept(clockNow);
  }

  final JsonStore store;
  final AlarmStore alarms;
  final TimerStore timer;
  final WorldClockStore world;
  final StopwatchController stopwatch;
  final DeviceZone deviceZone;
  final AlarmBridge bridge;
  final AssistantState assistant;
  final ElapsedClock elapsed;
  final CivilClock civil;

  int tabIndex = 0;
  bool alarmEditing = false;
  bool timerFired = false;
  String? ringKind;
  String? ringId;
  String? ringLabel;
  String? ringSoundId;
  DateTime clockNow = DateTime.now();

  bool get isRinging => ringId != null;

  static Future<ClockState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = PrefsJsonStore(prefs);
    final bridge = AlarmBridge();
    final assistant = await AssistantState.load(store);
    final state = ClockState(
      store: store,
      alarms: AlarmStore(store),
      timer: TimerStore(store),
      world: WorldClockStore(store),
      stopwatch: StopwatchController(),
      deviceZone: await DeviceZone.detect(bridge: bridge),
      bridge: bridge,
      assistant: assistant,
    );
    state.bridge.attach();
    state.bridge.onRing = state._onNativeRing;
    await state.alarms.load();
    await state.timer.load();
    await state.world.load();
    await state.syncNative();
    await state.wallNow();
    return state;
  }

  static ClockState memory({DeviceZone? zone, AlarmBridge? bridge}) {
    final store = MemoryJsonStore();
    return ClockState(
      store: store,
      alarms: AlarmStore(store),
      timer: TimerStore(store),
      world: WorldClockStore(store),
      stopwatch: StopwatchController(),
      deviceZone: zone ?? DeviceZone.unknown(),
      bridge: bridge ?? AlarmBridge.noop,
      assistant: AssistantState.memory(store: store),
      elapsed: ElapsedClock(),
    );
  }

  void bump() => notifyListeners();

  void selectTab(int index) {
    tabIndex = index;
    notifyListeners();
  }

  void toggleAlarmEditing() {
    alarmEditing = !alarmEditing;
    notifyListeners();
  }

  Future<void> saveAlarms() async {
    await syncNative();
    notifyListeners();
  }

  Future<void> saveWorld() async {
    notifyListeners();
  }

  Future<void> saveTimer() async {
    await syncNative();
    notifyListeners();
  }

  Future<void> syncNative() async {
    await bridge.scheduleAll(
      alarmsJson: alarms.encode(),
      timerJson: timer.encodeActive(),
    );
  }

  int _nativeTicks = 0;

  Future<DateTime> wallNow() async {
    try {
      civil.accept(await bridge.wallClock());
    } catch (_) {}
    // Do not use currentTimeMillis / DateTime.fromMillisecondsSinceEpoch —
    // on this tablet those are Unix epoch (1月1日 08:xx) even when the
    // status-bar clock is correct. Only civil fields/text are trusted.
    if (!civil.hasAnchor) {
      civil.accept(DateTime.now());
    }
    if (!civil.hasAnchor) {
      civil.accept(assistant.weatherNow?.wallTime);
    }
    clockNow = civil.now();
    return clockNow;
  }

  Future<void> tickClock() async {
    _nativeTicks++;
    if (!civil.hasAnchor || _nativeTicks >= 4) {
      _nativeTicks = 0;
      await wallNow();
    } else {
      clockNow = civil.now();
    }
    final now = clockNow;
    if (timer.active?.running == true) {
      await maybeFireTimer(now);
    }
    notifyListeners();
  }

  Future<void> maybeFireTimer(DateTime now) async {
    final active = timer.active;
    if (active == null || !active.running || timerFired) return;
    if (active.remainingMs(now) > 0) return;
    timerFired = true;
    showRing(
      kind: 'timer',
      id: active.id,
      label: active.label,
      soundId: active.soundId,
    );
    await bridge.ringNow(
      kind: 'timer',
      id: active.id,
      label: active.label,
      soundId: active.soundId,
    );
  }

  void _onNativeRing(String kind, String id, String label, String soundId) {
    showRing(kind: kind, id: id, label: label, soundId: soundId);
  }

  void showRing({
    required String kind,
    required String id,
    required String label,
    required String soundId,
  }) {
    ringKind = kind;
    ringId = id;
    ringLabel = label;
    ringSoundId = soundId;
    notifyListeners();
  }

  Future<void> closeRing() async {
    await bridge.dismissRing();
    ringKind = null;
    ringId = null;
    ringLabel = null;
    ringSoundId = null;
    notifyListeners();
  }

  void markTimerConsumed() {
    timerFired = false;
  }
}
