/// Device-local civil clock. Formats [DateTime] fields only — never a
/// year-start default, never a hardcoded calendar, never `intl` locale data
/// (which can fall back to 1 January).
const kWeekdaysZh = [
  '星期一',
  '星期二',
  '星期三',
  '星期四',
  '星期五',
  '星期六',
  '星期日',
];

/// Dart/Java epoch on this tablet looks like 1970-01-01 08:xx (UTC+8).
bool isPlausibleCivil(DateTime now) => now.year >= 2022 && now.year < 2100;

String formatCivilTime(DateTime now, {bool seconds = true}) {
  if (!isPlausibleCivil(now)) return seconds ? '--:--:--' : '--:--';
  final hour = now.hour.toString().padLeft(2, '0');
  final minute = now.minute.toString().padLeft(2, '0');
  if (!seconds) return '$hour:$minute';
  final second = now.second.toString().padLeft(2, '0');
  return '$hour:$minute:$second';
}

String formatCivilDate(DateTime now) {
  if (!isPlausibleCivil(now)) return '时间同步中';
  final weekday = kWeekdaysZh[now.weekday - 1];
  return '${now.month}月${now.day}日 $weekday';
}

DateTime? parseWallClock(Object? raw) {
  if (raw is String) {
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?',
    ).firstMatch(raw.trim());
    if (match != null) {
      return civilFromFields(
        year: int.tryParse(match[1]!),
        month: int.tryParse(match[2]!),
        day: int.tryParse(match[3]!),
        hour: int.tryParse(match[4]!) ?? 0,
        minute: int.tryParse(match[5]!) ?? 0,
        second: int.tryParse(match[6] ?? '0') ?? 0,
      );
    }
    return null;
  }
  if (raw is List && raw.length >= 6) {
    int? at(int i) {
      final v = raw[i];
      if (v is num) return v.toInt();
      return int.tryParse('$v');
    }

    return civilFromFields(
      year: at(0),
      month: at(1),
      day: at(2),
      hour: at(3) ?? 0,
      minute: at(4) ?? 0,
      second: at(5) ?? 0,
    );
  }
  if (raw is Map) {
    int? n(Object key) {
      final v = raw[key];
      if (v is num) return v.toInt();
      return int.tryParse('$v');
    }

    return civilFromFields(
      year: n('year'),
      month: n('month'),
      day: n('day'),
      hour: n('hour') ?? 0,
      minute: n('minute') ?? 0,
      second: n('second') ?? 0,
    );
  }
  return null;
}

DateTime? civilFromFields({
  required int? year,
  required int? month,
  required int? day,
  int hour = 0,
  int minute = 0,
  int second = 0,
}) {
  if (year == null || month == null || day == null) return null;
  if (year < 2022 || year > 2099) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  try {
    final value = DateTime(year, month, day, hour, minute, second);
    return isPlausibleCivil(value) ? value : null;
  } catch (_) {
    return null;
  }
}

DateTime? parseIsoCivil(String? raw) => parseWallClock(raw);

/// Prefer Android `Calendar.getInstance()` civil fields when present so the
/// assistant clock matches the tablet status bar even if Dart's clock is epoch.
DateTime resolveDeviceLocal({
  required DateTime dartNow,
  DateTime? nativeNow,
}) {
  if (nativeNow != null && isPlausibleCivil(nativeNow)) return nativeNow;
  if (isPlausibleCivil(dartNow)) return dartNow;
  return nativeNow ?? dartNow;
}

/// Wall clock that ticks from a plausible anchor + elapsed time.
/// Never displays Unix-epoch 1月1日 just because [DateTime.now] is 1970.
class CivilClock {
  CivilClock({int Function()? elapsedMillis})
      : _elapsedMillis = elapsedMillis ?? _stopwatchElapsed;

  static final Stopwatch _watch = Stopwatch()..start();

  static int _stopwatchElapsed() => _watch.elapsedMilliseconds;

  final int Function() _elapsedMillis;
  DateTime? _anchor;
  int _anchorElapsed = 0;

  bool get hasAnchor => _anchor != null;

  DateTime now() {
    final anchor = _anchor;
    if (anchor != null) {
      final delta = _elapsedMillis() - _anchorElapsed;
      return anchor.add(Duration(milliseconds: delta < 0 ? 0 : delta));
    }
    final dart = DateTime.now();
    if (isPlausibleCivil(dart)) return dart;
    return dart;
  }

  void accept(DateTime? candidate) {
    if (candidate == null || !isPlausibleCivil(candidate)) return;
    _anchor = candidate;
    _anchorElapsed = _elapsedMillis();
  }
}
