import 'dart:convert';

import 'package:tablet_clock/assistant/civil_time.dart';

/// First-class assistant types for 时钟. Written for this product; not a
/// Xiaozhi source import.

enum BackendKind { dify, minimax, chatgpt, doubao, gemini, xiaozhi }

enum FaceMood { calm, listening, thinking, speaking, happy, sad, caring, surprised }

enum SessionRole { user, assistant, system }

extension BackendKindInfo on BackendKind {
  String get label {
    switch (this) {
      case BackendKind.dify:
        return 'Dify';
      case BackendKind.minimax:
        return 'MiniMax';
      case BackendKind.chatgpt:
        return 'ChatGPT';
      case BackendKind.doubao:
        return '豆包';
      case BackendKind.gemini:
        return 'Gemini';
      case BackendKind.xiaozhi:
        return '小智';
    }
  }

  bool get isHttpModel =>
      this == BackendKind.dify ||
      this == BackendKind.minimax ||
      this == BackendKind.chatgpt ||
      this == BackendKind.doubao ||
      this == BackendKind.gemini;

  bool get isOpenAiCompat =>
      this == BackendKind.minimax ||
      this == BackendKind.chatgpt ||
      this == BackendKind.doubao ||
      this == BackendKind.gemini;

  String get defaultBaseUrl {
    switch (this) {
      case BackendKind.dify:
        return 'https://api.dify.ai/v1';
      case BackendKind.minimax:
        return 'https://api.minimax.io/v1';
      case BackendKind.chatgpt:
        return 'https://api.openai.com/v1';
      case BackendKind.doubao:
        return 'https://ark.cn-beijing.volces.com/api/v3';
      case BackendKind.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
      case BackendKind.xiaozhi:
        return 'wss://api.tenclass.net/xiaozhi/v1/';
    }
  }

  String get defaultModel {
    switch (this) {
      case BackendKind.minimax:
        return 'MiniMax-M2.7';
      case BackendKind.chatgpt:
        return 'gpt-4o-mini';
      case BackendKind.gemini:
        return 'gemini-2.5-flash';
      case BackendKind.dify:
      case BackendKind.doubao:
      case BackendKind.xiaozhi:
        return '';
    }
  }

  String get settingsHint {
    switch (this) {
      case BackendKind.dify:
        return '文字对话请求 Dify 的 /chat-messages。可当知识库工作流。';
      case BackendKind.minimax:
        return '文字对话请求 MiniMax 的 OpenAI 兼容 chat/completions。';
      case BackendKind.chatgpt:
        return '文字对话直接请求 OpenAI 的 chat/completions，不经过小智。';
      case BackendKind.doubao:
        return '文字对话请求火山方舟的 OpenAI 兼容接口。模型填推理接入点 ID。';
      case BackendKind.gemini:
        return '文字对话请求 Google 的 OpenAI 兼容接口，不经过小智。';
      case BackendKind.xiaozhi:
        return '独立 WebSocket。文字走 listen/detect；本机不发送 Opus，也不在启动路径上建播放器。';
    }
  }
}

class AssistantBackend {
  const AssistantBackend({
    required this.id,
    required this.kind,
    required this.name,
    this.apiKey = '',
    this.baseUrl = '',
    this.model = '',
    this.macAddress = '',
    this.token = 'test-token',
  });

  final String id;
  final BackendKind kind;
  final String name;
  final String apiKey;
  final String baseUrl;
  final String model;
  final String macAddress;
  final String token;

  String get displayName => name.trim().isEmpty ? kind.label : name.trim();

  Map<String, Object> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'apiKey': apiKey,
        'baseUrl': baseUrl,
        'model': model,
        'macAddress': macAddress,
        'token': token,
      };

  factory AssistantBackend.fromJson(Map<String, dynamic> json) {
    return AssistantBackend(
      id: json['id'] as String? ?? '',
      kind: BackendKind.values.byName(json['kind'] as String? ?? 'dify'),
      name: json['name'] as String? ?? '',
      apiKey: json['apiKey'] as String? ?? '',
      baseUrl: json['baseUrl'] as String? ?? '',
      model: json['model'] as String? ?? '',
      macAddress: json['macAddress'] as String? ?? '',
      token: json['token'] as String? ?? 'test-token',
    );
  }

  AssistantBackend copyWith({
    String? name,
    String? apiKey,
    String? baseUrl,
    String? model,
    String? macAddress,
    String? token,
  }) {
    return AssistantBackend(
      id: id,
      kind: kind,
      name: name ?? this.name,
      apiKey: apiKey ?? this.apiKey,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      macAddress: macAddress ?? this.macAddress,
      token: token ?? this.token,
    );
  }
}

class ChatTurn {
  const ChatTurn({
    required this.id,
    required this.role,
    required this.text,
    required this.at,
  });

  final String id;
  final SessionRole role;
  final String text;
  final DateTime at;

  Map<String, Object> toJson() => {
        'id': id,
        'role': role.name,
        'text': text,
        'at': at.toIso8601String(),
      };

  factory ChatTurn.fromJson(Map<String, dynamic> json) {
    return ChatTurn(
      id: json['id'] as String? ?? '',
      role: SessionRole.values.byName(json['role'] as String? ?? 'user'),
      text: json['text'] as String? ?? '',
      at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class ChatSession {
  ChatSession({
    required this.id,
    required this.title,
    required this.backendId,
    required this.updatedAt,
    List<ChatTurn>? turns,
  }) : turns = turns ?? <ChatTurn>[];

  final String id;
  String title;
  String backendId;
  DateTime updatedAt;
  final List<ChatTurn> turns;

  Map<String, Object> toJson() => {
        'id': id,
        'title': title,
        'backendId': backendId,
        'updatedAt': updatedAt.toIso8601String(),
        'turns': turns.map((t) => t.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    final rawTurns = json['turns'];
    return ChatSession(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '对话',
      backendId: json['backendId'] as String? ?? '',
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      turns: rawTurns is List
          ? rawTurns
              .whereType<Map>()
              .map((item) => ChatTurn.fromJson(Map<String, dynamic>.from(item)))
              .toList()
          : <ChatTurn>[],
    );
  }
}

class AgendaEvent {
  const AgendaEvent({
    required this.id,
    required this.title,
    required this.start,
    this.end,
  });

  final String id;
  final String title;
  final DateTime start;

  /// Exclusive end. Null means the event is just [start].
  final DateTime? end;

  AgendaEvent copyWith({String? title, DateTime? start, DateTime? end}) {
    return AgendaEvent(
      id: id,
      title: title ?? this.title,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }

  Map<String, Object> toJson() => {
        'id': id,
        'title': title,
        'start': start.millisecondsSinceEpoch,
        if (end != null) 'end': end!.millisecondsSinceEpoch,
      };

  factory AgendaEvent.fromJson(Map<String, dynamic> json) {
    final rawEnd = json['end'];
    return AgendaEvent(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      start: DateTime.fromMillisecondsSinceEpoch(
        (json['start'] as num?)?.toInt() ?? 0,
      ),
      end: rawEnd is num ? DateTime.fromMillisecondsSinceEpoch(rawEnd.toInt()) : null,
    );
  }
}

/// Today's list uses the device's local date. An event counts when its
/// interval covers that day, including overnight and all-day items whose
/// start was stored as local midnight rather than UTC midnight.
bool agendaCoversLocalDay(AgendaEvent event, DateTime deviceNow) {
  final localStart = event.start.toLocal();
  final day = DateTime(deviceNow.year, deviceNow.month, deviceNow.day);
  final next = day.add(const Duration(days: 1));
  final end = event.end?.toLocal();
  if (end == null || !end.isAfter(localStart)) {
    return !localStart.isBefore(day) && localStart.isBefore(next);
  }
  return localStart.isBefore(next) && end.isAfter(day);
}

class KnowledgeDoc {
  const KnowledgeDoc({
    required this.id,
    required this.title,
    required this.body,
  });

  final String id;
  final String title;
  final String body;

  Map<String, String> toJson() => {'id': id, 'title': title, 'body': body};

  static KnowledgeDoc? tryParse(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    if (id is! String || title is! String || body is! String) return null;
    if (title.trim().isEmpty || body.trim().isEmpty) return null;
    return KnowledgeDoc(id: id, title: title.trim(), body: body.trim());
  }
}

class KnowledgeHit {
  const KnowledgeHit({required this.title, required this.excerpt});

  final String title;
  final String excerpt;
}

enum TutorSource { dify, xiaozhi, local }

class TutorTarget {
  const TutorTarget({required this.source, this.backendId, required this.label});

  final TutorSource source;
  final String? backendId;
  final String label;
}

class HaSettings {
  const HaSettings({this.baseUrl = '', this.token = ''});

  final String baseUrl;
  final String token;

  bool get isReady => baseUrl.isNotEmpty && token.isNotEmpty;
}

enum HomeDeviceKind { light, cover, fan, airPurifier, waterHeater, outlet, climate }

enum HomeDeviceAction { turnOn, turnOff }

extension HomeDeviceKindInfo on HomeDeviceKind {
  String get labelZh {
    switch (this) {
      case HomeDeviceKind.light:
        return '灯';
      case HomeDeviceKind.cover:
        return '窗帘';
      case HomeDeviceKind.fan:
        return '风扇';
      case HomeDeviceKind.airPurifier:
        return '空气净化器';
      case HomeDeviceKind.waterHeater:
        return '热水器';
      case HomeDeviceKind.outlet:
        return '插座';
      case HomeDeviceKind.climate:
        return '空调';
    }
  }

  String get haDomain {
    switch (this) {
      case HomeDeviceKind.light:
        return 'light';
      case HomeDeviceKind.cover:
        return 'cover';
      case HomeDeviceKind.fan:
        return 'fan';
      case HomeDeviceKind.airPurifier:
        return 'fan';
      case HomeDeviceKind.waterHeater:
        return 'water_heater';
      case HomeDeviceKind.outlet:
        return 'switch';
      case HomeDeviceKind.climate:
        return 'climate';
    }
  }
}

class HaDevice {
  const HaDevice({
    required this.entityId,
    required this.name,
    required this.kind,
    required this.state,
    this.detail = '',
  });

  final String entityId;
  final String name;
  final HomeDeviceKind kind;
  final String state;
  final String detail;

  String get domain {
    final dot = entityId.indexOf('.');
    if (dot <= 0) return kind.haDomain;
    return entityId.substring(0, dot);
  }

  bool get isOn {
    final s = state.toLowerCase();
    if (s == 'unavailable' || s == 'unknown') return false;
    switch (kind) {
      case HomeDeviceKind.cover:
        return s == 'open' || s == 'opening';
      case HomeDeviceKind.climate:
      case HomeDeviceKind.waterHeater:
        return s != 'off' && s.isNotEmpty;
      default:
        return s == 'on';
    }
  }
}

class HomeCommand {
  const HomeCommand({required this.kind, required this.action, this.name});

  final HomeDeviceKind kind;
  final HomeDeviceAction action;
  final String? name;
}

class WeatherNow {
  const WeatherNow({
    required this.query,
    required this.place,
    required this.temperatureC,
    required this.weatherCode,
    required this.fetchedAt,
    this.wallTime,
  });

  final String query;
  final String place;
  final int temperatureC;
  final int weatherCode;
  final DateTime fetchedAt;
  final DateTime? wallTime;

  String get summary => weatherLabel(weatherCode);

  Map<String, Object> toJson() => {
        'query': query,
        'place': place,
        'temperatureC': temperatureC,
        'weatherCode': weatherCode,
        'fetchedAt': fetchedAt.toIso8601String(),
        if (wallTime != null) 'wallTime': wallTime!.toIso8601String(),
      };

  static WeatherNow? tryParse(String raw) {
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final json = Map<String, dynamic>.from(decoded);
      return WeatherNow(
        query: json['query'] as String? ?? '',
        place: json['place'] as String? ?? '',
        temperatureC: (json['temperatureC'] as num).toInt(),
        weatherCode: (json['weatherCode'] as num).toInt(),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
        wallTime: parseIsoCivil(json['wallTime'] as String?),
      );
    } catch (_) {
      return null;
    }
  }
}

String weatherLabel(int code) {
  switch (code) {
    case 0:
      return '晴';
    case 1:
      return '大部晴朗';
    case 2:
      return '多云';
    case 3:
      return '阴';
    case 45:
    case 48:
      return '雾';
    case 51:
    case 53:
    case 55:
    case 56:
    case 57:
      return '毛毛雨';
    case 61:
    case 80:
      return '小雨';
    case 63:
    case 81:
      return '中雨';
    case 65:
    case 82:
      return '大雨';
    case 66:
    case 67:
      return '冻雨';
    case 71:
    case 73:
    case 75:
    case 77:
    case 85:
    case 86:
      return '雪';
    case 95:
    case 96:
    case 99:
      return '雷雨';
    default:
      return '天气';
  }
}

String newId() => DateTime.now().microsecondsSinceEpoch.toString();
