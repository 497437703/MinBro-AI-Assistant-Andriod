enum AgendaOp { create, update, delete }

class AgendaCommand {
  const AgendaCommand({
    required this.op,
    this.title,
    this.start,
    this.allToday = false,
  });

  final AgendaOp op;
  final String? title;
  final DateTime? start;
  final bool allToday;
}

final _agendaCue = RegExp(r'日程|提醒|日历|待办|行程|记一下|安排一个');

AgendaCommand? parseAgendaCommand(String raw, {required DateTime now}) {
  var text = raw.trim().replaceAll(RegExp(r'[。！？!?，,、]'), '');
  text = text.replaceFirst(RegExp(r'^(请|帮我|给我|麻烦)'), '');
  if (text.isEmpty) return null;
  if (!_agendaCue.hasMatch(text) &&
      !RegExp(r'^(添加|新建|创建|删除|取消|去掉|删掉|修改|改到|改成|更改)').hasMatch(text)) {
    return null;
  }
  // Avoid swallowing weather / HA as calendar.
  if (RegExp(r'天气|开灯|关灯|窗帘|空调|净化|热水器|插座').hasMatch(text) &&
      !_agendaCue.hasMatch(text)) {
    return null;
  }

  final delete = RegExp(r'^(删除|取消|去掉|删掉)').hasMatch(text);
  final update = !delete &&
      RegExp(r'^(修改|更改)|改到|改成|改成|改一下').hasMatch(text);
  // A bare 日程/行程 is not a create. Questions never create an event.
  final create = !delete &&
      !update &&
      RegExp(r'^(添加|新建|创建|安排|记)').hasMatch(text);
  if (!delete && !update && !create) return null;
  final question = RegExp(r'[？?]').hasMatch(raw) ||
      RegExp(r'什么|哪些|怎么样|如何|是不是|有没有|哪天|几点|几条|吗|呢').hasMatch(text);
  if (question && !delete && !update) return null;

  final allToday = delete &&
      RegExp(r'全部|所有|今天的日程|今日日程').hasMatch(text);

  var rest = text
      .replaceFirst(
        RegExp(
          r'^(添加|新建|创建|安排|记一下|记|删除|取消|去掉|删掉|修改|更改)(一个)?',
        ),
        '',
      )
      .replaceAll(RegExp(r'的?(日程|提醒|日历|待办|行程)'), ' ')
      .replaceFirst(RegExp(r'^把'), '')
      .trim();

  final when = _parseWhen(rest, now);
  if (when != null) {
    rest = when.cleaned;
  }
  rest = rest
      .replaceAll(RegExp(r'改到|改成|改为|到时候|今天|明日|明天|后天|上午|下午|晚上|早上|中午'), ' ')
      .replaceAll(RegExp(r'\d{1,2}点半?|\d{1,2}:\d{2}|[零一二三四五六七八九十两]+点半?'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (rest == '一个' || rest == '一下') rest = '';

  if (delete) {
    return AgendaCommand(
      op: AgendaOp.delete,
      title: allToday ? null : (rest.isEmpty ? null : rest),
      allToday: allToday,
    );
  }
  if (update) {
    if (rest.isEmpty && when == null) return null;
    return AgendaCommand(
      op: AgendaOp.update,
      title: rest.isEmpty ? null : rest,
      start: when?.at,
    );
  }
  if (rest.isEmpty && when == null) return null;
  return AgendaCommand(
    op: AgendaOp.create,
    title: rest.isEmpty ? '提醒' : rest,
    start: when?.at ?? DateTime(now.year, now.month, now.day, now.hour, now.minute),
  );
}

class _When {
  const _When(this.at, this.cleaned);
  final DateTime at;
  final String cleaned;
}

_When? _parseWhen(String text, DateTime now) {
  var day = DateTime(now.year, now.month, now.day);
  var working = text;
  if (working.contains('后天')) {
    day = day.add(const Duration(days: 2));
    working = working.replaceAll('后天', '');
  } else if (working.contains('明天') || working.contains('明日')) {
    day = day.add(const Duration(days: 1));
    working = working.replaceAll(RegExp(r'明天|明日'), '');
  } else {
    working = working.replaceAll('今天', '');
  }

  var hour = now.hour;
  var minute = 0;
  var foundClock = false;
  var period = 0; // 0 none, 1 am, 2 pm
  if (RegExp(r'下午|晚上|傍晚').hasMatch(working)) period = 2;
  if (RegExp(r'上午|早上|清晨').hasMatch(working)) period = 1;
  if (working.contains('中午')) {
    hour = 12;
    minute = 0;
    foundClock = true;
  }

  final colon = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(working);
  final hant = RegExp(r'([零一二三四五六七八九十两\d]{1,3})点(半|([零一二三四五六七八九十两\d]{1,3})分?)?')
      .firstMatch(working);
  if (colon != null) {
    hour = int.parse(colon.group(1)!);
    minute = int.parse(colon.group(2)!);
    foundClock = true;
  } else if (hant != null) {
    hour = _num(hant.group(1)!);
    if (hant.group(2) == '半') {
      minute = 30;
    } else if (hant.group(3) != null) {
      minute = _num(hant.group(3)!);
    }
    foundClock = true;
  }

  if (!foundClock && period == 0 && !text.contains('后天') &&
      !text.contains('明天') && !text.contains('明日') &&
      !text.contains('今天')) {
    return null;
  }
  if (period == 2 && hour < 12) hour += 12;
  if (period == 1 && hour == 12) hour = 0;
  hour = hour.clamp(0, 23);
  minute = minute.clamp(0, 59);
  return _When(DateTime(day.year, day.month, day.day, hour, minute), working);
}

int _num(String raw) {
  final direct = int.tryParse(raw);
  if (direct != null) return direct;
  const digits = {
    '零': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  if (raw == '十') return 10;
  if (raw.startsWith('十')) {
    return 10 + (digits[raw.substring(1)] ?? 0);
  }
  if (raw.endsWith('十') && raw.length == 2) {
    return (digits[raw[0]] ?? 0) * 10;
  }
  if (raw.length == 3 && raw[1] == '十') {
    return (digits[raw[0]] ?? 0) * 10 + (digits[raw[2]] ?? 0);
  }
  var acc = 0;
  for (final ch in raw.split('')) {
    acc = acc * 10 + (digits[ch] ?? 0);
  }
  return acc;
}

String formatAgendaTime(DateTime start) {
  final h = start.hour.toString().padLeft(2, '0');
  final m = start.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

