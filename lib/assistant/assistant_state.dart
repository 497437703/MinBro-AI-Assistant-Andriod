import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:tablet_clock/assistant/album.dart';
import 'package:tablet_clock/assistant/backend_store.dart';
import 'package:tablet_clock/assistant/civil_time.dart';
import 'package:tablet_clock/assistant/calendar_command.dart';
import 'package:tablet_clock/assistant/dify_client.dart';
import 'package:tablet_clock/assistant/home_assistant.dart';
import 'package:tablet_clock/assistant/home_command.dart';
import 'package:tablet_clock/assistant/knowledge_store.dart';
import 'package:tablet_clock/assistant/local_voice.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/openai_client.dart';
import 'package:tablet_clock/assistant/session_store.dart';
import 'package:tablet_clock/assistant/tutor.dart';
import 'package:tablet_clock/assistant/voice_bridge.dart';
import 'package:tablet_clock/assistant/volc_tts.dart';
import 'package:tablet_clock/assistant/wake_keywords.dart';
import 'package:tablet_clock/assistant/weather.dart';
import 'package:tablet_clock/assistant/xiaozhi_client.dart';
import 'package:tablet_clock/data/json_store.dart';

enum TalkPhase { idle, listening, thinking, speaking }

class AssistantState extends ChangeNotifier {
  AssistantState({
    required this.backends,
    required this.sessions,
    required this.knowledge,
    required this.agenda,
    required this.home,
    required this.weather,
    required this.voice,
    this.startBackground = false,
    this.httpClient,
    BaiduAlbumClient? album,
  }) : album = album ?? const BaiduAlbumClient() {
    _bindVoice();
  }

  final BackendStore backends;
  final SessionStore sessions;
  final KnowledgeStore knowledge;
  final AgendaStore agenda;
  final HomeAssistantClient home;
  final WeatherClient weather;
  final VoiceBridge voice;
  final BaiduAlbumClient album;
  final bool startBackground;
  final http.Client? httpClient;

  /// Sherpa starts after the clock is on screen. Tests can shorten this.
  Duration wakeStartDelay = const Duration(seconds: 2);

  TalkPhase phase = TalkPhase.idle;
  FaceMood mood = FaceMood.calm;
  String statusLine = '时钟已就绪';
  bool conversationOpen = false;
  WeatherNow? weatherNow;
  bool weatherFailed = false;
  List<AgendaEvent> todayEvents = const [];
  List<HaDevice> devices = const [];
  List<KnowledgeDoc> docs = const [];
  List<AlbumPhoto> albumPhotos = const [AlbumPhoto.family];
  ChatSession? session;
  bool wakeReady = false;

  /// Phrase that is actually being recorded. Saving the Doubao key must not
  /// tear this down and restart a silent recorder.
  String? _wakeArmedPhrase;
  String? lastError;
  bool _bootstrapped = false;
  bool _clockInFront = true;
  Timer? _listenTimer;

  /// After a reply, wait this long with no new speech, then end and resume wake.
  Duration listenIdle = const Duration(seconds: 8);

  /// True from the moment a reply or TTS starts until it has finished.
  /// Partials in that window must not arm [listenIdle].
  bool _replyBusy = false;

  /// Bumped whenever listening is stopped. A late [onRecordingStarted] from
  /// the previous session must not mark [wakeReady].
  int _micGeneration = 0;
  int _acceptRecording = -1;
  XiaozhiClient? _xiaozhi;
  final Map<String, OpenAiCompatClient> _openAi = {};

  AssistantPrefs get prefs => backends.prefs;

  DateTime get wallNow {
    final fromWeather = weatherNow?.wallTime;
    if (fromWeather != null && isPlausibleCivil(fromWeather)) return fromWeather;
    final dart = DateTime.now();
    if (isPlausibleCivil(dart)) return dart;
    return fromWeather ?? dart;
  }

  static Future<AssistantState> load(JsonStore store) async {
    final backends = BackendStore(store);
    final sessions = SessionStore(store);
    await backends.load();
    await sessions.load();
    final state = AssistantState(
      backends: backends,
      sessions: sessions,
      knowledge: KnowledgeStore(store),
      agenda: AgendaStore(store),
      home: HomeAssistantClient(),
      weather: WeatherClient(),
      voice: VoiceBridge(),
      startBackground: true,
    );
    await state._restoreSession();
    state.docs = await state.knowledge.load();
    return state;
  }

  static AssistantState memory({
    JsonStore? store,
    VoiceBridge? voice,
    BaiduAlbumClient? album,
    bool startBackground = false,
  }) {
    final json = store ?? MemoryJsonStore();
    return AssistantState(
      backends: BackendStore(json),
      sessions: SessionStore(json),
      knowledge: KnowledgeStore(json),
      agenda: AgendaStore(json),
      home: HomeAssistantClient(client: http.Client()),
      weather: WeatherClient(client: http.Client()),
      voice: voice ?? VoiceBridge(),
      album: album,
      startBackground: startBackground,
    );
  }

  Future<void> _restoreSession() async {
    final id = prefs.activeSessionId;
    session = id.isEmpty ? null : sessions.byId(id);
  }

  Future<void> bootstrapAfterFirstFrame() async {
    if (!startBackground || _bootstrapped) return;
    _bootstrapped = true;
    try {
      voice.attach();
      await refreshSidePanels(loadAlbum: false);
    } catch (error) {
      statusLine = '部分功能未能启动';
      lastError = '$error';
      notifyListeners();
    }
    // Clock first. Bind :wake (sherpa JNI) only after this delay.
    // Wake first. The album download must not delay the microphone.
    Future<void>.delayed(wakeStartDelay, () async {
      try {
        await _maybeStartWake();
      } catch (_) {
        wakeReady = false;
        statusLine = '语音未启动，时钟仍可用';
        notifyListeners();
      }
      await _refreshAlbum();
      notifyListeners();
    });
  }

  void _bindVoice() {
    voice.onWake = () {
      unawaited(onWake());
    };
    voice.onSpeech = noteSpeech;
    voice.onStatus = (message) {
      statusLine = message;
      if (message.contains('未能') ||
          message.contains('无法') ||
          message.contains('已退出') ||
          message.contains('需要麦克风')) {
        wakeReady = false;
        _wakeArmedPhrase = null;
      }
      notifyListeners();
    };
    voice.onRecordingStarted = () {
      if (!_clockInFront || _acceptRecording != _micGeneration) return;
      wakeReady = true;
      if (conversationOpen) {
        statusLine = '在听…继续说即可';
      } else {
        _wakeArmedPhrase = prefs.wakePhrase.trim();
        statusLine = '请说「${prefs.wakePhrase}」开始对话';
      }
      notifyListeners();
    };
  }

  /// Partials before the utterance is submitted reset the idle timer.
  /// Partials during a reply or TTS must not start it.
  void noteSpeech(String text, {required bool isFinal}) {
    if (!conversationOpen) return;
    if (text.trim().isEmpty) return;
    if (!isFinal) {
      if (_replyBusy || phase != TalkPhase.listening) return;
      _armListenTimeout();
      return;
    }
    unawaited(submitUserText(text));
  }

  Future<void> refreshSidePanels({bool loadAlbum = true}) async {
    docs = await knowledge.load();
    final events = await agenda.load();
    final now = DateTime.now();
    todayEvents = events.where((event) => agendaCoversLocalDay(event, now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    await _refreshWeather();
    await _refreshHome();
    if (loadAlbum) await _refreshAlbum();
    notifyListeners();
  }

  Future<void> _refreshAlbum() async {
    try {
      final result = await album.listFolder(
        prefs.baiduAlbumPath,
        accessToken: prefs.baiduAccessToken,
      );
      albumPhotos = result.photos.isEmpty
          ? const [AlbumPhoto.family]
          : result.photos;
    } catch (_) {
      albumPhotos = const [AlbumPhoto.family];
    }
  }

  Future<void> setBaiduAlbumPath(String path) async {
    prefs.baiduAlbumPath = path.trim();
    await backends.save();
    await _refreshAlbum();
    notifyListeners();
  }

  Future<void> _refreshWeather() async {
    final city = prefs.weatherCity.trim();
    if (city.isEmpty) {
      weatherNow = null;
      weatherFailed = false;
      return;
    }
    final cachedRaw = await backends.store.read('clock_weather_cache');
    final cached = WeatherNow.tryParse(cachedRaw ?? '');
    if (cached != null && cached.query == city) weatherNow = cached;
    try {
      final now = await weather.fetch(city);
      weatherNow = now;
      weatherFailed = false;
      await backends.store.write('clock_weather_cache', jsonEncode(now.toJson()));
    } catch (_) {
      weatherFailed = weatherNow == null;
    }
  }

  Future<void> _refreshHome() async {
    if (!prefs.ha.isReady) {
      devices = const [];
      return;
    }
    try {
      devices = await home.listDevices(prefs.ha);
    } catch (_) {
      // Keep last list.
    }
  }

  Future<void> _maybeStartWake() async {
    if (!_clockInFront) return;
    if (conversationOpen) return;
    if (!prefs.wakeEnabled) {
      _wakeArmedPhrase = null;
      wakeReady = false;
      await voice.stop();
      return;
    }
    final phrase = prefs.wakePhrase.trim();
    if (wakeReady && _wakeArmedPhrase == phrase) return;
    final available = await voice.isAvailable();
    if (!_clockInFront) return;
    if (conversationOpen || !prefs.wakeEnabled) return;
    if (!available) {
      wakeReady = false;
      statusLine = '本机唤醒模型不可用，时钟仍可用';
      notifyListeners();
      return;
    }
    // Prompt text is set only from onRecordingStarted, after the mic is open.
    final epoch = _micGeneration;
    _acceptRecording = epoch;
    await voice.startWake(
      prefs.wakePhrase,
      encoded: encodeWakeKeywords(prefs.wakePhrase),
    );
    if (epoch != _micGeneration || !_clockInFront) return;
  }

  Future<void> onWake() async {
    if (conversationOpen && phase != TalkPhase.idle) return;
    conversationOpen = true;
    phase = TalkPhase.listening;
    mood = FaceMood.listening;
    statusLine = '在听…说完即可，不用按着';
    notifyListeners();
    _replyBusy = true;
    try {
      await _speakAndResume('我在', ack: true);
    } finally {
      _replyBusy = false;
    }
    _armListenTimeout();
  }

  /// Spoken end, or silence after a reply. There is no mic button.
  bool isSpokenEnd(String text) {
    final heard = text.replaceAll(RegExp(r'\s+'), '');
    const phrases = {'结束', '结束对话', '再见', '拜拜', '退出', '不用了', '停止'};
    return phrases.contains(heard);
  }

  void _armListenTimeout() {
    _listenTimer?.cancel();
    if (!conversationOpen) return;
    _listenTimer = Timer(listenIdle, () {
      if (conversationOpen) unawaited(endConversation());
    });
  }

  /// The clock left the foreground for another app. The mic must stop.
  Future<void> pauseForOtherApp() async {
    _clockInFront = false;
    _micGeneration++;
    _listenTimer?.cancel();
    conversationOpen = false;
    wakeReady = false;
    _wakeArmedPhrase = null;
    phase = TalkPhase.idle;
    mood = FaceMood.calm;
    await voice.stopSpeak();
    await voice.stop();
  }

  /// Wake restarts only after the clock is in front again.
  Future<void> onClockForeground() async {
    if (_clockInFront) return;
    _micGeneration++;
    _clockInFront = true;
    wakeReady = false;
    _wakeArmedPhrase = null;
    await _maybeStartWake();
  }

  Future<void> endConversation() async {
    _listenTimer?.cancel();
    _micGeneration++;
    conversationOpen = false;
    _wakeArmedPhrase = null;
    wakeReady = false;
    phase = TalkPhase.idle;
    mood = FaceMood.calm;
    statusLine = '正在打开麦克风';
    notifyListeners();
    await voice.stopSpeak();
    await voice.stop();
    await _maybeStartWake();
  }

  Future<void> setWeatherCity(String city) async {
    prefs.weatherCity = city.trim().isEmpty ? kDefaultWeatherCity : city.trim();
    await backends.save();
    await refreshSidePanels();
    notifyListeners();
  }

  Future<ChatSession> ensureSession({String? backendId}) async {
    final id = backendId ?? prefs.active?.id ?? '';
    var current = session;
    if (current == null || (id.isNotEmpty && current.backendId != id)) {
      current = await sessions.create(backendId: id);
      session = current;
      prefs.activeSessionId = current.id;
      await backends.save();
    }
    return current;
  }

  Future<void> newConversation() async {
    final backendId = prefs.active?.id ?? '';
    session = await sessions.create(backendId: backendId);
    prefs.activeSessionId = session!.id;
    await backends.save();
    mood = FaceMood.calm;
    phase = TalkPhase.idle;
    statusLine = '新对话已开始';
    notifyListeners();
  }

  Future<void> submitUserText(String raw) async {
    _listenTimer?.cancel();
    var text = raw.trim();
    if (text.isEmpty) return;
    if (isSpokenEnd(text)) {
      await endConversation();
      return;
    }
    final wake = prefs.wakePhrase.trim();
    if (wake.isNotEmpty &&
        (text == wake || (text.endsWith(wake) && text.length <= wake.length + 2))) {
      if (!conversationOpen) {
        await onWake();
        return;
      }
      text = text.replaceAll(wake, '').trim();
      if (text.isEmpty) {
        phase = TalkPhase.listening;
        mood = FaceMood.listening;
        statusLine = '在听…继续说即可';
        notifyListeners();
        _armListenTimeout();
        return;
      }
    }
    lastError = null;
    phase = TalkPhase.thinking;
    mood = FaceMood.thinking;
    statusLine = '在想…';
    _replyBusy = true;
    notifyListeners();

    final current = await ensureSession();
    current.turns.add(
      ChatTurn(id: newId(), role: SessionRole.user, text: text, at: DateTime.now()),
    );
    if (current.title == '新对话') {
      current.title = text.length > 16 ? '${text.substring(0, 16)}…' : text;
    }
    await sessions.touch(current);
    notifyListeners();

    var followUp = false;
    try {
      final reply = await _route(text, current);
      current.turns.add(
        ChatTurn(
          id: newId(),
          role: SessionRole.assistant,
          text: reply,
          at: DateTime.now(),
        ),
      );
      await sessions.touch(current);
      phase = TalkPhase.speaking;
      mood = FaceMood.speaking;
      statusLine = reply.length > 24 ? '${reply.substring(0, 24)}…' : reply;
      notifyListeners();
      await _speakAndResume(reply);
      if (conversationOpen) {
        phase = TalkPhase.listening;
        mood = FaceMood.listening;
        statusLine = '在听…继续说即可';
        followUp = true;
      } else {
        phase = TalkPhase.idle;
        mood = FaceMood.calm;
        statusLine = '正在打开麦克风';
      }
    } catch (error) {
      lastError = error.toString();
      phase = TalkPhase.idle;
      mood = FaceMood.sad;
      statusLine = '没能回复，请检查模型配置';
    } finally {
      _replyBusy = false;
    }
    notifyListeners();
    if (!conversationOpen) {
      await _maybeStartWake();
      return;
    }
    phase = TalkPhase.listening;
    mood = FaceMood.listening;
    if (!followUp) await voice.startConversation();
    _armListenTimeout();
  }

  Future<String> _route(String text, ChatSession current) async {
    final command = parseHomeCommand(text);
    if (command != null && prefs.ha.isReady) {
      final matches = devicesForCommand(devices, command);
      if (matches.isEmpty) {
        return '没有找到${command.kind.labelZh}。请到设置 → 物联控制 检查 Home Assistant。';
      }
      for (final device in matches) {
        await home.apply(prefs.ha, device, command.action);
      }
      await _refreshHome();
      mood = FaceMood.happy;
      final verb = command.action == HomeDeviceAction.turnOn ? '已打开' : '已关上';
      return '$verb ${matches.map((d) => d.name).join('、')}。';
    }

    final listed = answerTodayAgenda(text, todayEvents);
    if (listed != null) return listed;

    final agenda = parseAgendaCommand(text, now: wallNow);
    if (agenda != null) {
      return _applyAgenda(agenda);
    }

    final clock = answerClock(text, wallNow);
    if (clock != null) return clock;

    final weatherLine = answerWeather(
      text,
      city: prefs.weatherCity,
      weather: weatherNow,
    );
    if (weatherLine != null) return weatherLine;

    if (prefs.doubaoReady) {
      return _askDoubao(text, current.id);
    }

    final backend = prefs.active;
    if (backend == null) {
      throw Exception('还没有配置豆包。打开设置 → AI模型，填写 API Key 和接入点/模型。');
    }
    return _askBackend(backend, text, current.id);
  }

  Future<void> _speakAndResume(String text, {bool ack = false}) async {
    await voice.stop();
    try {
      if (ack) {
        await voice.speak('我在', timeoutMs: 3000);
      } else {
        await _speakReply(text);
      }
    } catch (_) {
      await voice.speak('我在', timeoutMs: 2000);
    }
    if (!conversationOpen) return;
    phase = TalkPhase.listening;
    mood = FaceMood.listening;
    notifyListeners();
    await voice.startConversation();
  }

  Future<void> _speakReply(String text) async {
    final key = prefs.doubaoSpeechKey.trim();
    if (key.isEmpty) {
      await voice.speak(text);
      return;
    }
    for (final chunk in chunkSpeech(text)) {
      if (!conversationOpen) return;
      final audio = await synthesizeVolcTts(
        apiKey: key,
        text: chunk,
        client: httpClient,
      );
      if (audio == null || audio.isEmpty) {
        await voice.speak(chunk);
        continue;
      }
      final code = await voice.playAudio(audio);
      if (code < 0 || !conversationOpen) return;
      if (code == 0) await voice.speak(chunk);
    }
  }

  Future<String> _askDoubao(String text, String sessionId) async {
    final endpoint = prefs.doubaoEndpoint.trim();
    final key = prefs.doubaoApiKey.trim();
    if (endpoint.isEmpty || key.isEmpty) {
      throw Exception('还没有配置豆包。打开设置 → AI模型，填写 API Key 和接入点/模型。');
    }
    final client = _openAi.putIfAbsent(
      'doubao:$endpoint',
      () => OpenAiCompatClient(
        apiKey: key,
        baseUrl: BackendKind.doubao.defaultBaseUrl,
        model: endpoint,
        httpClient: httpClient,
      ),
    );
    if (client.apiKey != key || client.model != endpoint) {
      _openAi['doubao:$endpoint'] = OpenAiCompatClient(
        apiKey: key,
        baseUrl: BackendKind.doubao.defaultBaseUrl,
        model: endpoint,
        httpClient: httpClient,
      );
    }
    final active = _openAi['doubao:$endpoint']!;
    try {
      return await active.send(
        message: text,
        sessionId: sessionId,
        maxTokens: 1024,
        systemPrompt: '你是台历时钟里的语音助手。用简短口语中文回答，不要用 Markdown。',
      );
    } catch (_) {
      throw Exception('豆包没有回复。请检查设置里的 API Key 和接入点/模型。');
    }
  }

  Future<String> askTutor(String text) async {
    final target = resolveTutor(
      preference: prefs.tutorPreference,
      difyIds: prefs.ofKind(BackendKind.dify).map((b) => b.id).toList(),
      xiaozhiIds: prefs.xiaozhi.map((b) => b.id).toList(),
    );
    if (target.source == TutorSource.local) {
      final hits = searchKnowledge(text, docs);
      if (hits.isEmpty) {
        return '本机知识库没有找到相关段落。请在家教页添加文档。';
      }
      return hits.map((h) => '《${h.title}》\n${h.excerpt}').join('\n\n');
    }
    AssistantBackend? backend;
    for (final item in prefs.backends) {
      if (item.id == target.backendId) backend = item;
    }
    if (backend == null) {
      return '家教目标还没有配置。';
    }
    final current = await ensureSession(backendId: backend.id);
    return _askBackend(backend, text, current.id);
  }

  Future<String> _askBackend(
    AssistantBackend backend,
    String text,
    String sessionId,
  ) async {
    switch (backend.kind) {
      case BackendKind.dify:
        final client = DifyClient(
          apiKey: backend.apiKey,
          apiUrl: backend.baseUrl.isEmpty ? backend.kind.defaultBaseUrl : backend.baseUrl,
          userId: 'clock-$sessionId',
          conversationIds: prefs.difyConversationIds,
          httpClient: httpClient,
        );
        final answer = await client.send(message: text, sessionId: sessionId);
        await backends.save();
        return answer;
      case BackendKind.minimax:
      case BackendKind.chatgpt:
      case BackendKind.doubao:
      case BackendKind.gemini:
        final client = _openAi.putIfAbsent(
          backend.id,
          () => OpenAiCompatClient(
            apiKey: backend.apiKey,
            baseUrl: openAiCompatUrl(backend),
            model: openAiCompatModel(backend),
            httpClient: httpClient,
          ),
        );
        return client.send(message: text, sessionId: sessionId);
      case BackendKind.xiaozhi:
        final existing = _xiaozhi;
        final client = (existing != null &&
                existing.websocketUrl ==
                    (backend.baseUrl.isEmpty
                        ? backend.kind.defaultBaseUrl
                        : backend.baseUrl))
            ? existing
            : XiaozhiClient(
                websocketUrl: backend.baseUrl.isEmpty
                    ? backend.kind.defaultBaseUrl
                    : backend.baseUrl,
                macAddress: backend.macAddress.isEmpty
                    ? syntheticMac(backend.id)
                    : backend.macAddress,
                token: backend.token,
                language: prefs.voiceLanguage,
              );
        _xiaozhi = client;
        return client.sendText(text);
    }
  }

  Future<String> _applyAgenda(AgendaCommand command) async {
    final now = wallNow;
    switch (command.op) {
      case AgendaOp.create:
        final start = command.start ?? now;
        final title = (command.title ?? '提醒').trim();
        await agenda.add(title: title, start: start);
        await refreshSidePanels();
        mood = FaceMood.happy;
        return '已添加 ${formatAgendaTime(start)} $title';
      case AgendaOp.delete:
        if (command.allToday || command.title == null || command.title!.isEmpty) {
          if (todayEvents.isEmpty) return '今天没有日程。';
          final n = todayEvents.length;
          for (final event in List<AgendaEvent>.from(todayEvents)) {
            await agenda.remove(event.id);
          }
          await refreshSidePanels();
          mood = FaceMood.happy;
          return '已删除今天的 $n 条日程';
        }
        final needle = command.title!;
        final matches = todayEvents
            .where((e) => e.title.contains(needle) || needle.contains(e.title))
            .toList();
        if (matches.isEmpty) return '没有找到「$needle」这条日程。';
        for (final event in matches) {
          await agenda.remove(event.id);
        }
        await refreshSidePanels();
        mood = FaceMood.happy;
        return '已删除 ${matches.map((e) => e.title).join('、')}';
      case AgendaOp.update:
        final needle = command.title;
        final pool = needle == null || needle.isEmpty
            ? todayEvents
            : todayEvents
                .where((e) => e.title.contains(needle) || needle.contains(e.title))
                .toList();
        if (pool.isEmpty) return '没有找到要改的日程。';
        final event = pool.first;
        final next = event.copyWith(start: command.start ?? event.start);
        await agenda.replace(next);
        await refreshSidePanels();
        mood = FaceMood.happy;
        return '已把「${event.title}」改到 ${formatAgendaTime(next.start)}';
    }
  }

  Future<void> toggleDevice(HaDevice device) async {
    if (!prefs.ha.isReady) return;
    final action = device.isOn ? HomeDeviceAction.turnOff : HomeDeviceAction.turnOn;
    await home.apply(prefs.ha, device, action);
    await _refreshHome();
    notifyListeners();
  }

  Future<void> addTodayEvent({required String title, required DateTime start}) async {
    final text = title.trim();
    if (text.isEmpty) return;
    await agenda.add(title: text, start: start);
    await refreshSidePanels();
    notifyListeners();
  }

  /// Merge today's on-device calendar into the local list. No browser login.
  Future<void> syncTodayAgenda() async {
    final remote = await _readDeviceToday();
    if (remote == null || !remote.ok) {
      await refreshSidePanels();
      statusLine = '没有读到系统日历，本地日程已刷新';
      notifyListeners();
      return;
    }
    if (!remote.granted) {
      await refreshSidePanels();
      statusLine = '没有日历权限，本地日程还在';
      notifyListeners();
      return;
    }
    final local = await agenda.load();
    final kept = local.where((event) => !event.id.startsWith('cal:')).toList();
    final seen = <String>{
      for (final event in kept) _eventKey(event.title, event.start),
    };
    final merged = [...kept];
    for (final item in remote.events) {
      final start = DateTime.fromMillisecondsSinceEpoch(item.start);
      final end = item.end == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(item.end!);
      if (!seen.add(_eventKey(item.title, start))) continue;
      merged.add(
        AgendaEvent(
          id: 'cal:${item.start}:${item.title.hashCode}',
          title: item.title,
          start: start,
          end: end,
        ),
      );
    }
    await agenda.replaceAll(merged);
    await refreshSidePanels();
    statusLine = remote.events.isEmpty ? '系统日历今天没有日程' : '已同步今天的系统日历';
    notifyListeners();
  }

  Future<void> savePrefs() async {
    await backends.save();
    await _maybeStartWake();
    await refreshSidePanels();
    notifyListeners();
  }

  String _eventKey(String title, DateTime start) {
    return '$title|${start.year}-${start.month}-${start.day}-${start.hour}-${start.minute}';
  }

  Future<
      ({
        bool granted,
        bool ok,
        List<({String title, int start, int? end})> events,
      })?> _readDeviceToday() async {
    try {
      final raw = await const MethodChannel('cn.wumin.clock/calendar')
          .invokeMethod<Object?>('todayEvents');
      if (raw is! Map) return null;
      final events = <({String title, int start, int? end})>[];
      final list = raw['events'];
      if (list is List) {
        for (final item in list) {
          if (item is! Map) continue;
          final title = (item['title'] as String? ?? '').trim();
          final start = (item['start'] as num?)?.toInt() ?? 0;
          final end = (item['end'] as num?)?.toInt();
          if (title.isEmpty || start <= 0) continue;
          events.add((title: title, start: start, end: end));
        }
      }
      return (
        granted: raw['granted'] == true,
        ok: raw['ok'] != false,
        events: events,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    unawaited(voice.stopSpeak());
    unawaited(voice.stop());
    unawaited(_xiaozhi?.disconnect() ?? Future<void>.value());
    super.dispose();
  }
}
