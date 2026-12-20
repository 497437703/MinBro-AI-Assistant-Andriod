import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tablet_clock/assistant/backend_store.dart';
import 'package:tablet_clock/assistant/dify_client.dart';
import 'package:tablet_clock/assistant/home_assistant.dart';
import 'package:tablet_clock/assistant/home_command.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/openai_client.dart';
import 'package:tablet_clock/assistant/tutor.dart';
import 'package:tablet_clock/assistant/voice_bridge.dart';
import 'package:tablet_clock/assistant/xiaozhi_client.dart';
import 'package:tablet_clock/data/json_store.dart';

void main() {
  test('wake phrase match ignores spaces', () {
    expect(containsWakePhrase('你好 小智', '小智'), isTrue);
    expect(containsWakePhrase('hello', '小智'), isFalse);
    expect(containsWakePhrase('', '小智'), isFalse);
  });

  test('home commands parse lights and curtains', () {
    final light = parseHomeCommand('打开灯');
    expect(light, isNotNull);
    expect(light!.kind, HomeDeviceKind.light);
    expect(light.action, HomeDeviceAction.turnOn);

    final cover = parseHomeCommand('关上窗帘');
    expect(cover, isNotNull);
    expect(cover!.kind, HomeDeviceKind.cover);
    expect(cover.action, HomeDeviceAction.turnOff);

    expect(parseHomeCommand('今天天气怎么样'), isNull);
  });

  test('HA states keep only lights and covers', () {
    final devices = devicesFromStates([
      {
        'entity_id': 'light.kitchen',
        'state': 'on',
        'attributes': {'friendly_name': '厨房灯'},
      },
      {
        'entity_id': 'cover.living',
        'state': 'closed',
        'attributes': {'friendly_name': '客厅窗帘'},
      },
      {
        'entity_id': 'sensor.temp',
        'state': '21',
        'attributes': {'friendly_name': '温度'},
      },
    ]);
    expect(devices, hasLength(2));
    expect(devices.first.name, '厨房灯');
    expect(devices.first.isOn, isTrue);
    expect(devices.last.kind, HomeDeviceKind.cover);
  });

  test('tutor prefers Dify then Xiaozhi then local knowledge', () {
    final auto = resolveTutor(
      preference: 'auto',
      difyIds: const ['d1'],
      xiaozhiIds: const ['x1'],
    );
    expect(auto.source, TutorSource.dify);

    final noDify = resolveTutor(
      preference: 'auto',
      difyIds: const [],
      xiaozhiIds: const ['x1'],
    );
    expect(noDify.source, TutorSource.xiaozhi);

    final local = resolveTutor(
      preference: 'auto',
      difyIds: const [],
      xiaozhiIds: const [],
    );
    expect(local.source, TutorSource.local);
  });

  test('local knowledge quotes matching paragraphs', () {
    const docs = [
      KnowledgeDoc(
        id: '1',
        title: '分数',
        body: '分子在上面。\n分母在下面。',
      ),
    ];
    final hits = searchKnowledge('什么是分母', docs);
    expect(hits, isNotEmpty);
    expect(hits.first.excerpt, contains('分母'));
  });

  test('OpenAI-compatible client posts chat/completions', () async {
    late Uri seen;
    late Map<String, dynamic> body;
    final client = OpenAiCompatClient(
      apiKey: 'sk-test',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
      httpClient: MockClient((request) async {
        seen = request.url;
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'ok-hello'},
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final answer = await client.send(message: 'hi', sessionId: 's1');
    expect(answer, 'ok-hello');
    expect(seen.path, '/v1/chat/completions');
    expect(body['model'], 'gpt-4o-mini');
  });

  test('Dify client posts chat-messages and stores conversation id', () async {
    final ids = <String, String>{};
    final client = DifyClient(
      apiKey: 'dify-key',
      apiUrl: 'https://api.dify.ai/v1',
      userId: 'clock-user',
      conversationIds: ids,
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/chat-messages');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'answer': 'workflow-ok',
              'conversation_id': 'c-1',
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final answer = await client.send(message: '题', sessionId: 'sess');
    expect(answer, 'workflow-ok');
    expect(ids['sess'], 'c-1');
  });

  test('xiaozhi hello is separate WS payload, not HTTP chat', () {
    final hello = xiaozhiHello('zh-CN');
    expect(hello['type'], 'hello');
    expect(hello['transport'], 'websocket');
    expect(hello['language'], 'zh-CN');
  });

  test('backend store keeps Xiaozhi apart from HTTP models', () async {
    final store = BackendStore(MemoryJsonStore());
    await store.upsert(
      AssistantBackend(
        id: 'd1',
        kind: BackendKind.dify,
        name: '家教',
        apiKey: 'k',
        baseUrl: 'https://api.dify.ai/v1',
      ),
    );
    await store.upsert(
      AssistantBackend(
        id: 'x1',
        kind: BackendKind.xiaozhi,
        name: '客厅',
        baseUrl: 'wss://example/ws',
        macAddress: 'aa:bb:cc:dd:ee:ff',
      ),
    );
    expect(store.prefs.httpModels, hasLength(1));
    expect(store.prefs.xiaozhi, hasLength(1));
    expect(store.prefs.weatherCity, isEmpty);
  });

  test('weather labels and empty default city', () {
    expect(weatherLabel(0), '晴');
    expect(weatherLabel(61), '小雨');
    final prefs = AssistantPrefs();
    expect(prefs.weatherCity, isEmpty);
    expect(prefs.weatherCity, isNot(equals('上海')));
  });
}
