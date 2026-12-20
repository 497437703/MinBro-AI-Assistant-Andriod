import 'dart:convert';

import 'package:tablet_clock/data/json_store.dart';
import 'package:tablet_clock/data/sound_catalog.dart';

const kTimerRecentsKey = 'timer_recents';
const kTimerActiveKey = 'timer_active';

class TimerRecent {
  const TimerRecent({
    required this.durationSec,
    required this.label,
  });

  final int durationSec;
  final String label;

  Map<String, dynamic> toJson() => {
        'durationSec': durationSec,
        'label': label,
      };

  factory TimerRecent.fromJson(Map<String, dynamic> json) {
    return TimerRecent(
      durationSec: json['durationSec'] as int,
      label: json['label'] as String? ?? '计时器',
    );
  }
}

class ActiveTimer {
  const ActiveTimer({
    required this.id,
    required this.durationSec,
    required this.endsAtEpochMillis,
    required this.remainingWhenPaused,
    required this.running,
    required this.label,
    required this.soundId,
  });

  final String id;
  final int durationSec;
  final int? endsAtEpochMillis;
  final int? remainingWhenPaused;
  final bool running;
  final String label;
  final String soundId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'durationSec': durationSec,
        'endsAtEpochMillis': endsAtEpochMillis,
        'remainingWhenPaused': remainingWhenPaused,
        'running': running,
        'label': label,
        'soundId': soundId,
      };

  factory ActiveTimer.fromJson(Map<String, dynamic> json) {
    return ActiveTimer(
      id: json['id'] as String? ?? 'timer',
      durationSec: json['durationSec'] as int,
      endsAtEpochMillis: json['endsAtEpochMillis'] as int?,
      remainingWhenPaused: json['remainingWhenPaused'] as int?,
      running: json['running'] as bool? ?? false,
      label: json['label'] as String? ?? '计时器',
      soundId: json['soundId'] as String? ?? kDefaultSoundId,
    );
  }

  int remainingMs(DateTime now) {
    if (running) {
      final ends = endsAtEpochMillis ?? now.millisecondsSinceEpoch;
      return (ends - now.millisecondsSinceEpoch).clamp(0, durationSec * 1000);
    }
    return remainingWhenPaused ?? durationSec * 1000;
  }
}

class TimerStore {
  TimerStore(this._store);

  final JsonStore _store;
  List<TimerRecent> recents = const [];
  ActiveTimer? active;
  int pickerHours = 0;
  int pickerMinutes = 0;
  int pickerSeconds = 0;
  String label = '计时器';
  String soundId = kDefaultSoundId;

  int get pickerTotalSec =>
      pickerHours * 3600 + pickerMinutes * 60 + pickerSeconds;

  Future<void> load() async {
    final recentsRaw = await _store.read(kTimerRecentsKey);
    if (recentsRaw != null && recentsRaw.isNotEmpty) {
      final decoded = jsonDecode(recentsRaw);
      final list = decoded is Map<String, dynamic> ? decoded['recents'] : decoded;
      if (list is List) {
        recents = list
            .map((e) => TimerRecent.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    }
    final activeRaw = await _store.read(kTimerActiveKey);
    if (activeRaw != null && activeRaw.isNotEmpty) {
      final decoded = jsonDecode(activeRaw);
      if (decoded is Map<String, dynamic> && decoded['active'] != null) {
        active = ActiveTimer.fromJson(
          Map<String, dynamic>.from(decoded['active'] as Map),
        );
      } else if (decoded is Map<String, dynamic> && decoded.containsKey('durationSec')) {
        active = ActiveTimer.fromJson(decoded);
      }
    }
  }

  String? encodeActive() {
    final a = active;
    if (a == null) return null;
    return jsonEncode(a.toJson());
  }

  Future<void> setPicker({int? hours, int? minutes, int? seconds}) async {
    pickerHours = hours ?? pickerHours;
    pickerMinutes = minutes ?? pickerMinutes;
    pickerSeconds = seconds ?? pickerSeconds;
  }

  Future<void> applyRecent(TimerRecent recent) async {
    final d = recent.durationSec;
    pickerHours = d ~/ 3600;
    pickerMinutes = (d % 3600) ~/ 60;
    pickerSeconds = d % 60;
    label = recent.label;
  }

  Future<void> start(DateTime now) async {
    final total = pickerTotalSec;
    if (total <= 0) return;
    await _pushRecent(TimerRecent(durationSec: total, label: label));
    active = ActiveTimer(
      id: 'timer',
      durationSec: total,
      endsAtEpochMillis: now.millisecondsSinceEpoch + total * 1000,
      remainingWhenPaused: null,
      running: true,
      label: label,
      soundId: soundId,
    );
    await _persistActive();
  }

  Future<void> pause(DateTime now) async {
    final a = active;
    if (a == null || !a.running) return;
    active = ActiveTimer(
      id: a.id,
      durationSec: a.durationSec,
      endsAtEpochMillis: null,
      remainingWhenPaused: a.remainingMs(now),
      running: false,
      label: a.label,
      soundId: a.soundId,
    );
    await _persistActive();
  }

  Future<void> resume(DateTime now) async {
    final a = active;
    if (a == null || a.running) return;
    final remaining = a.remainingWhenPaused ?? a.durationSec * 1000;
    active = ActiveTimer(
      id: a.id,
      durationSec: a.durationSec,
      endsAtEpochMillis: now.millisecondsSinceEpoch + remaining,
      remainingWhenPaused: null,
      running: true,
      label: a.label,
      soundId: a.soundId,
    );
    await _persistActive();
  }

  Future<void> cancel() async {
    active = null;
    await _persistActive();
  }

  Future<void> addMinute(DateTime now) async {
    final a = active;
    if (a == null) return;
    if (a.running) {
      final ends = a.endsAtEpochMillis ?? now.millisecondsSinceEpoch;
      active = ActiveTimer(
        id: a.id,
        durationSec: a.durationSec + 60,
        endsAtEpochMillis: ends + 60000,
        remainingWhenPaused: null,
        running: true,
        label: a.label,
        soundId: a.soundId,
      );
    } else {
      active = ActiveTimer(
        id: a.id,
        durationSec: a.durationSec + 60,
        endsAtEpochMillis: null,
        remainingWhenPaused: (a.remainingWhenPaused ?? 0) + 60000,
        running: false,
        label: a.label,
        soundId: a.soundId,
      );
    }
    await _persistActive();
  }

  Future<void> removeRecent(int durationSec, String label) async {
    recents = recents
        .where((r) => !(r.durationSec == durationSec && r.label == label))
        .toList();
    await _persistRecents();
  }

  Future<void> _pushRecent(TimerRecent recent) async {
    recents = [
      recent,
      ...recents.where(
        (r) => r.durationSec != recent.durationSec || r.label != recent.label,
      ),
    ].take(8).toList();
    await _persistRecents();
  }

  Future<void> _persistRecents() async {
    await _store.write(
      kTimerRecentsKey,
      jsonEncode({
        'v': 1,
        'recents': recents.map((r) => r.toJson()).toList(),
      }),
    );
  }

  Future<void> _persistActive() async {
    await _store.write(
      kTimerActiveKey,
      jsonEncode({
        'v': 1,
        'active': active?.toJson(),
      }),
    );
  }
}

String formatTimerRemaining(int ms) {
  final totalSec = (ms / 1000).ceil().clamp(0, 24 * 3600);
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatDurationSec(int sec) {
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  final s = sec % 60;
  if (h > 0) return '$h小时$m分$s秒';
  if (m > 0 && s > 0) return '$m分$s秒';
  if (m > 0) return '$m分钟';
  return '$s秒';
}
