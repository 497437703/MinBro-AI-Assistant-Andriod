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

String formatCivilTime(DateTime now, {bool seconds = true}) {
  final hour = now.hour.toString().padLeft(2, '0');
  final minute = now.minute.toString().padLeft(2, '0');
  if (!seconds) return '$hour:$minute';
  final second = now.second.toString().padLeft(2, '0');
  return '$hour:$minute:$second';
}

String formatCivilDate(DateTime now) {
  final weekday = kWeekdaysZh[now.weekday - 1];
  return '${now.month}月${now.day}日 $weekday';
}

/// Prefer Android `Calendar.getInstance()` civil fields when present so the
/// assistant clock matches the tablet status bar even if Dart's clock is wrong.
DateTime resolveDeviceLocal({
  required DateTime dartNow,
  DateTime? nativeNow,
}) {
  return nativeNow ?? dartNow;
}
