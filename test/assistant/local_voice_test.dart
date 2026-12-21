import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_clock/assistant/local_voice.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/volc_tts.dart';

void main() {
  final now = DateTime(2026, 12, 20, 15, 4);

  test('clock and date stay on device', () {
    expect(answerClock('现在几点', now), '现在是15点4分');
    expect(answerClock('今天几号', now), '今天是12月20日，星期日');
    expect(answerClock('打开灯', now), isNull);
    expect(answerClock('几点开会', now), isNull);
  });

  test('weather stays on device', () {
    final weather = WeatherNow(
      query: '北京',
      place: '北京',
      temperatureC: 3,
      weatherCode: 0,
      fetchedAt: now,
    );
    expect(
      answerWeather('今天天气怎么样', city: '北京', weather: weather),
      '北京现在3度，${weather.summary}。',
    );
    expect(answerWeather('现在几点', city: '北京', weather: weather), isNull);
    expect(answerWeather('天气', city: '北京'), '北京的天气暂时没有。');
    expect(answerWeather('明天天气', city: '北京', weather: weather), isNull);
  });

  test('today agenda is listed without a model', () {
    final events = [
      AgendaEvent(
        id: '1',
        title: '开会',
        start: DateTime(2026, 12, 20, 15, 0),
      ),
    ];
    expect(answerTodayAgenda('今天有什么日程', events), '今天有1条日程。15点00分 开会');
    expect(answerTodayAgenda('今天有什么日程？', events), '今天有1条日程。15点00分 开会');
    expect(answerTodayAgenda('今天的日程有哪些', events), '今天有1条日程。15点00分 开会');
    expect(answerTodayAgenda('看看今天的日程', events), '今天有1条日程。15点00分 开会');
    expect(answerTodayAgenda('今天有什么日程', const []), '今天没有日程。');
    expect(answerTodayAgenda('添加日程 开会', events), isNull);
    expect(answerTodayAgenda('明天有什么安排', events), isNull);
  });

  test('today agenda uses the device day, including overnight and all-day', () {
    final today = DateTime(2026, 12, 21, 9);
    final point = AgendaEvent(
      id: '1',
      title: '开会',
      start: DateTime(2026, 12, 21, 15),
    );
    final overnight = AgendaEvent(
      id: '2',
      title: '夜班',
      start: DateTime(2026, 12, 20, 22),
      end: DateTime(2026, 12, 21, 6),
    );
    final allDay = AgendaEvent(
      id: '3',
      title: '全天',
      start: DateTime(2026, 12, 21),
      end: DateTime(2026, 12, 22),
    );
    final tomorrow = AgendaEvent(
      id: '4',
      title: '明天',
      start: DateTime(2026, 12, 22, 9),
    );
    expect(agendaCoversLocalDay(point, today), isTrue);
    expect(agendaCoversLocalDay(overnight, today), isTrue);
    expect(agendaCoversLocalDay(allDay, today), isTrue);
    final multiDay = AgendaEvent(
      id: '5',
      title: '出差',
      start: DateTime(2026, 12, 21),
      end: DateTime(2026, 12, 24),
    );
    expect(agendaCoversLocalDay(multiDay, DateTime(2026, 12, 23, 8)), isTrue);
    expect(agendaCoversLocalDay(multiDay, DateTime(2026, 12, 24, 8)), isFalse);
    expect(agendaCoversLocalDay(tomorrow, today), isFalse);
    expect(agendaCoversLocalDay(overnight, DateTime(2026, 12, 22, 1)), isFalse);
  });

  test('volc tts stream joins audio and drops empty lines', () {
    final payload = [
      jsonEncode({'code': 0, 'data': base64Encode([1, 2, 3])}),
      jsonEncode({'code': 0, 'data': base64Encode([4])}),
      jsonEncode({'code': 20000000, 'message': 'OK', 'data': null}),
    ].join('\n');
    expect(chunkSpeech('甲。乙。', limit: 2), ['甲。', '乙。']);
    expect(chunkSpeech('一二三四五', limit: 3), ['一二三', '四五']);
    expect(decodeVolcTtsStream(payload), [1, 2, 3, 4]);
    expect(decodeVolcTtsStream('{"code":3001,"message":"fail"}'), isNull);
    expect(kVolcTtsUrl, contains('openspeech.bytedance.com'));
    expect(kVolcTtsResource, 'seed-tts-2.0');
  });
}
