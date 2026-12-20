import 'package:tablet_clock/assistant/models.dart';

/// On-device answers. These never call Doubao or Xiaozhi.
String? answerClock(String raw, DateTime now) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return null;
  if (RegExp(r'几点|现在时间|什么时间|报时|几点了').hasMatch(text)) {
    return '现在是${now.hour}点${now.minute}分';
  }
  if (RegExp(r'几号|星期几|周几|什么日期|今天日期').hasMatch(text)) {
    const weeks = ['一', '二', '三', '四', '五', '六', '日'];
    return '今天是${now.month}月${now.day}日，星期${weeks[now.weekday - 1]}';
  }
  return null;
}

String? answerWeather(String raw, {required String city, WeatherNow? weather}) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (!RegExp(r'天气').hasMatch(text)) return null;
  final place = city.trim().isEmpty ? '这里' : city.trim();
  if (weather == null) return '$place的天气暂时没有。';
  return '$place现在${weather.temperatureC}度，${weather.summary}。';
}

String? answerTodayAgenda(String raw, List<AgendaEvent> events) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  final asks = RegExp(
    r'今天有(什么|哪些)(日程|安排|行程)|今日日程|今天的日程|有什么安排|有哪些安排',
  ).hasMatch(text);
  final mutates = RegExp(r'添加|删除|修改|创建|新建|记一下|改到|取消').hasMatch(text);
  if (!asks || mutates) return null;
  if (events.isEmpty) return '今天没有日程。';
  final lines = events.map((event) {
    final minute = event.start.minute.toString().padLeft(2, '0');
    return '${event.start.hour}点$minute分 ${event.title}';
  });
  return '今天有${events.length}条日程。${lines.join('，')}';
}
