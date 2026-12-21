import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tablet_clock/assistant/album.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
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
    expect(store.prefs.weatherCity, '北京');
  });

  test('weather labels and default city 北京', () {
    expect(weatherLabel(0), '晴');
    expect(weatherLabel(61), '小雨');
    final prefs = AssistantPrefs();
    expect(prefs.weatherCity, '北京');
    expect(prefs.weatherCity, isNot(equals('上海')));
  });

  test('album defaults to bundled family photo until 网盘 loads', () async {
    final prefs = AssistantPrefs();
    expect(prefs.baiduAlbumPath, '/照片/全家福');
    expect(kDefaultAlbumAsset, 'assets/album/family.jpg');
    expect(AlbumPhoto.family.asset, kDefaultAlbumAsset);

    final listed = await const BaiduAlbumClient().listFolder('/照片/全家福');
    expect(listed.oauthBlocked, isTrue);
    expect(listed.photos, hasLength(1));
    expect(listed.photos.single.asset, kDefaultAlbumAsset);
    expect(listed.status, isEmpty);

    final signedIn = BaiduAlbumClient(
      client: MockClient((request) async {
        if (request.url.queryParameters['method'] == 'list') {
          return http.Response(
            jsonEncode({
              'errno': 0,
              'list': [
                {
                  'server_filename': 'a.jpg',
                  'category': 3,
                  'thumbs': {'url3': 'https://thumb.example/a.jpg'},
                },
                {
                  'server_filename': 'b.jpg',
                  'category': 3,
                  'thumbs': {'url3': 'https://thumb.example/b.jpg'},
                },
              ],
            }),
            200,
          );
        }
        return http.Response.bytes([1, 2, 3, 4], 200);
      }),
    );
    final photos = await signedIn.listFolder(
      '/照片/全家福',
      accessToken: 'token',
    );
    expect(photos.oauthBlocked, isFalse);
    expect(photos.status, isEmpty);
    expect(photos.photos, hasLength(2));
    expect(photos.photos.every((photo) => photo.bytes != null), isTrue);
  });

  test('spoken end and silence resume wake, and leaving stops the mic', () async {
    final voice = _FakeVoice();
    final state = AssistantState.memory(voice: voice);
    state.conversationOpen = true;
    await state.submitUserText('再见');
    expect(state.conversationOpen, isFalse);
    expect(voice.stopped, isTrue);
    expect(voice.startedWake, isTrue);

    voice.startedWake = false;
    state.conversationOpen = true;
    state.listenIdle = const Duration(milliseconds: 30);
    await state.submitUserText('现在几点');
    expect(state.conversationOpen, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(state.conversationOpen, isFalse);
    expect(voice.startedWake, isTrue);

    voice
      ..startedWake = false
      ..stopped = false;
    state.wakeReady = true;
    await state.pauseForOtherApp();
    expect(voice.stopped, isTrue);
    expect(voice.startedWake, isFalse);
    voice.onRecordingStarted?.call();
    expect(state.wakeReady, isFalse);
    await state.onClockForeground();
    expect(voice.startedWake, isTrue);
    expect(state.wakeReady, isFalse);
  });

  test('partial speech resets the idle timer and a bare wake phrase arms it', () async {
    final voice = _FakeVoice();
    final state = AssistantState.memory(voice: voice);
    state.conversationOpen = true;
    state.phase = TalkPhase.listening;
    state.listenIdle = const Duration(milliseconds: 40);
    state.noteSpeech('现在', isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    state.noteSpeech('现在几点', isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(state.conversationOpen, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(state.conversationOpen, isFalse);

    state.conversationOpen = true;
    state.listenIdle = const Duration(milliseconds: 40);
    await state.submitUserText('小智');
    expect(state.conversationOpen, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(state.conversationOpen, isFalse);
  });

  test('partials during a reply do not end the conversation', () async {
    final voice = _GatedVoice();
    final state = AssistantState.memory(voice: voice);
    state.listenIdle = const Duration(milliseconds: 30);
    final wake = state.onWake();
    await Future<void>.delayed(Duration.zero);
    state.noteSpeech('嗯', isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(state.conversationOpen, isTrue);
    voice.release();
    await wake;
    expect(state.conversationOpen, isTrue);

    voice.rearm();
    final reply = state.submitUserText('现在几点');
    await Future<void>.delayed(Duration.zero);
    state.noteSpeech('现在', isFinal: false);
    state.noteSpeech('几点', isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(state.conversationOpen, isTrue);
    voice.release();
    await reply;
    expect(state.conversationOpen, isTrue);
    state.noteSpeech('再问', isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(state.conversationOpen, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(state.conversationOpen, isFalse);
  });

  test('leaving during wake startup does not start the microphone', () async {
    final voice = _SlowVoice();
    final state = AssistantState.memory(voice: voice);
    await state.pauseForOtherApp();
    final pending = state.onClockForeground();
    await Future<void>.delayed(Duration.zero);
    await state.pauseForOtherApp();
    voice.release();
    await pending;
    expect(voice.startedWake, isFalse);
    voice.onRecordingStarted?.call();
    expect(state.wakeReady, isFalse);
  });

  test('wake starts before the album folder is downloaded', () async {
    final order = <String>[];
    final state = AssistantState.memory(
      voice: _OrderVoice(order),
      album: _OrderAlbum(order),
      startBackground: true,
    );
    state.prefs.weatherCity = '';
    state.wakeStartDelay = Duration.zero;
    await state.bootstrapAfterFirstFrame();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(order, ['wake', 'album']);
  });

  test('HA states keep lights, covers, fan, heater, switch, climate', () {
    final devices = devicesFromStates([
      {
        'entity_id': 'fan.zhimi_airpurifier',
        'state': 'on',
        'attributes': {'friendly_name': '小米空气净化器'},
      },
      {
        'entity_id': 'water_heater.smith',
        'state': 'on',
        'attributes': {'friendly_name': '史密斯热水器', 'temperature': 48},
      },
      {
        'entity_id': 'switch.balcony_pump',
        'state': 'off',
        'attributes': {'friendly_name': '阳台浇水'},
      },
      {
        'entity_id': 'climate.haier_ac',
        'state': 'cool',
        'attributes': {
          'friendly_name': '海尔空调',
          'current_temperature': 26,
          'temperature': 24,
        },
      },
    ]);
    expect(devices, hasLength(4));
    expect(devices.map((d) => d.kind), containsAll([
      HomeDeviceKind.airPurifier,
      HomeDeviceKind.waterHeater,
      HomeDeviceKind.outlet,
      HomeDeviceKind.climate,
    ]));
  });

  test('home commands parse climate and outlet', () {
    final ac = parseHomeCommand('打开空调');
    expect(ac, isNotNull);
    expect(ac!.kind, HomeDeviceKind.climate);
    final pump = parseHomeCommand('打开阳台插座');
    expect(pump, isNotNull);
    expect(pump!.kind, HomeDeviceKind.outlet);
    expect(pump.name, '阳台');
  });
}

class _FakeVoice extends VoiceBridge {
  bool stopped = false;
  bool startedWake = false;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> startWake(String phrase, {String encoded = ''}) async {
    startedWake = true;
    return true;
  }

  @override
  Future<bool> startConversation() async => true;

  @override
  Future<void> speak(String text, {int timeoutMs = 4000}) async {}

  @override
  Future<void> stopSpeak() async {}

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

class _GatedVoice extends _FakeVoice {
  Completer<void> _gate = Completer<void>();

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  void rearm() {
    if (_gate.isCompleted) _gate = Completer<void>();
  }

  @override
  Future<void> speak(String text, {int timeoutMs = 4000}) async {
    await _gate.future;
  }
}

class _SlowVoice extends _FakeVoice {
  final Completer<void> _gate = Completer<void>();

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  @override
  Future<bool> isAvailable() async {
    await _gate.future;
    return true;
  }
}

class _OrderVoice extends _FakeVoice {
  _OrderVoice(this.order);

  final List<String> order;

  @override
  Future<bool> startWake(String phrase, {String encoded = ''}) async {
    order.add('wake');
    return super.startWake(phrase, encoded: encoded);
  }
}

class _OrderAlbum extends BaiduAlbumClient {
  _OrderAlbum(this.order);

  final List<String> order;

  @override
  Future<BaiduAlbumResult> listFolder(
    String folderPath, {
    String accessToken = '',
  }) async {
    order.add('album');
    return const BaiduAlbumResult(
      photos: [AlbumPhoto.family],
      status: '',
      oauthBlocked: true,
    );
  }
}
