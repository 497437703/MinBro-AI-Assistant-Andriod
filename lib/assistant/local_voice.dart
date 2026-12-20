import 'package:tablet_clock/assistant/models.dart';

/// On-device answers. These never call Doubao or Xiaozhi.
String? answerClock(String raw, DateTime now) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return null;
  // "几点开会" is a question for Doubao, not the current clock.
  if (RegExp(r'开会|安排|日程|提醒|明天|后天|闹钟').hasMatch(text)) return null;
  final asksTime = RegExp(r'^几点了?$|现在几点了?|现在时间|什么时间|^报时$').hasMatch(text);
  if (asksTime) {
    return '现在是${now.hour}点${now.minute}分';
  }
  if (RegExp(r'明天|后天|下周').hasMatch(text)) return null;
  if (RegExp(r'^今天几号$|今天星期几|今天周几|^什么日期$|^今天日期$').hasMatch(text)) {
    const weeks = ['一', '二', '三', '四', '五', '六', '日'];
    return '今天是${now.month}月${now.day}日，星期${weeks[now.weekday - 1]}';
  }
  return null;
}

String? answerWeather(String raw, {required String city, WeatherNow? weather}) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (RegExp(r'明天|后天|未来|预报|周[一二三四五六日天]').hasMatch(text)) return null;
  final asksToday = RegExp(r'^今天天气|^今日天气|^现在天气|今天天气怎么样|^天气怎么样$|^天气如何$|^天气$')
      .hasMatch(text);
  if (!asksToday) return null;
  final place = city.trim().isEmpty ? '这里' : city.trim();
  if (weather == null) return '$place的天气暂时没有。';
  return '$place现在${weather.temperatureC}度，${weather.summary}。';
}

String? answerTodayAgenda(String raw, List<AgendaEvent> events) {
  final text = raw
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'[。！？!?，,、.]'), '');
  if (text.isEmpty) return null;
  if (RegExp(r'明天|后天|下周|周末').hasMatch(text)) return null;
  final mutates = RegExp(r'添加|删除|修改|创建|新建|记一下|改到|改成|取消|安排一个').hasMatch(text);
  if (mutates) return null;
  final today = RegExp(r'今天|今日').hasMatch(text);
  final agenda = RegExp(r'日程|安排|行程').hasMatch(text);
  if (!today || !agenda) return null;
  final listing = RegExp(r'什么|哪些|吗|呢|有没有|几条|看看|查看|读|报').hasMatch(text) ||
      RegExp(r'^(今天|今日)(的)?(日程|安排|行程)$').hasMatch(text);
  if (!listing) return null;
  if (events.isEmpty) return '今天没有日程。';
  final lines = events.map((event) {
    final minute = event.start.minute.toString().padLeft(2, '0');
    return '${event.start.hour}点$minute分 ${event.title}';
  });
  return '今天有${events.length}条日程。${lines.join('，')}';
}
