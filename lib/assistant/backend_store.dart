import 'dart:convert';

import 'package:tablet_clock/assistant/album.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/data/json_store.dart';

const kAssistantPrefsKey = 'assistant_prefs';
const kDefaultWakePhrase = '小智';
const kDefaultWeatherCity = '北京';

class AssistantPrefs {
  AssistantPrefs({
    List<AssistantBackend>? backends,
    this.activeBackendId = '',
    this.wakeEnabled = true,
    this.wakePhrase = kDefaultWakePhrase,
    this.weatherCity = kDefaultWeatherCity,
    this.baiduAlbumPath = kDefaultBaiduAlbumPath,
    this.baiduAccessToken = '',
    this.haUrl = '',
    this.haToken = '',
    this.tutorPreference = 'auto',
    this.voiceLanguage = 'zh-CN',
    this.activeSessionId = '',
    this.doubaoApiKey = '',
    this.doubaoEndpoint = '',
    this.doubaoSpeechKey = '',
    Map<String, String>? difyConversationIds,
  })  : backends = backends ?? <AssistantBackend>[],
        difyConversationIds = difyConversationIds ?? <String, String>{};

  final List<AssistantBackend> backends;
  String activeBackendId;
  bool wakeEnabled;
  String wakePhrase;
  String weatherCity;
  String baiduAlbumPath;

  /// Baidu Netdisk access token. Empty means the home album stays on the
  /// bundled family photo. Never log this value.
  String baiduAccessToken;
  String haUrl;
  String haToken;
  String tutorPreference;
  String voiceLanguage;
  String activeSessionId;

  /// Volcengine Ark key. Stored on device only. Never log this value.
  String doubaoApiKey;

  /// Ark endpoint id, for example ep-xxxx. Not a secret by itself.
  String doubaoEndpoint;

  /// Doubao speech-synthesis key. Not the Ark key. Never log this value.
  String doubaoSpeechKey;
  final Map<String, String> difyConversationIds;

  bool get doubaoReady =>
      doubaoApiKey.trim().isNotEmpty && doubaoEndpoint.trim().isNotEmpty;

  HaSettings get ha => HaSettings(baseUrl: _trimSlash(haUrl), token: haToken.trim());

  AssistantBackend? get active {
    if (backends.isEmpty) return null;
    for (final item in backends) {
      if (item.id == activeBackendId) return item;
    }
    return backends.first;
  }

  List<AssistantBackend> ofKind(BackendKind kind) =>
      backends.where((b) => b.kind == kind).toList();

  List<AssistantBackend> get httpModels =>
      backends.where((b) => b.kind.isHttpModel).toList();

  List<AssistantBackend> get xiaozhi => ofKind(BackendKind.xiaozhi);

  Map<String, Object> toJson() => {
        'v': 1,
        'backends': backends.map((b) => b.toJson()).toList(),
        'activeBackendId': activeBackendId,
        'wakeEnabled': wakeEnabled,
        'wakePhrase': wakePhrase,
        'weatherCity': weatherCity,
        'baiduAlbumPath': baiduAlbumPath,
        'baiduAccessToken': baiduAccessToken,
        'haUrl': haUrl,
        'haToken': haToken,
        'tutorPreference': tutorPreference,
        'voiceLanguage': voiceLanguage,
        'activeSessionId': activeSessionId,
        'doubaoApiKey': doubaoApiKey,
        'doubaoEndpoint': doubaoEndpoint,
        'doubaoSpeechKey': doubaoSpeechKey,
        'difyConversationIds': difyConversationIds,
      };

  factory AssistantPrefs.fromJson(Map<String, dynamic> json) {
    final raw = json['backends'];
    final backends = <AssistantBackend>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          backends.add(AssistantBackend.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final ids = <String, String>{};
    final rawIds = json['difyConversationIds'];
    if (rawIds is Map) {
      rawIds.forEach((key, value) {
        if (key is String && value is String) ids[key] = value;
      });
    }
    return AssistantPrefs(
      backends: backends,
      activeBackendId: json['activeBackendId'] as String? ?? '',
      wakeEnabled: json['wakeEnabled'] as bool? ?? true,
      wakePhrase: (json['wakePhrase'] as String?)?.trim().isNotEmpty == true
          ? (json['wakePhrase'] as String).trim()
          : kDefaultWakePhrase,
      weatherCity: _weatherCity(json['weatherCity']),
      baiduAlbumPath: json['baiduAlbumPath'] as String? ?? kDefaultBaiduAlbumPath,
      baiduAccessToken: json['baiduAccessToken'] as String? ?? '',
      haUrl: json['haUrl'] as String? ?? '',
      haToken: json['haToken'] as String? ?? '',
      tutorPreference: json['tutorPreference'] as String? ?? 'auto',
      voiceLanguage: json['voiceLanguage'] as String? ?? 'zh-CN',
      activeSessionId: json['activeSessionId'] as String? ?? '',
      doubaoApiKey: json['doubaoApiKey'] as String? ?? '',
      doubaoEndpoint: json['doubaoEndpoint'] as String? ?? '',
      doubaoSpeechKey: json['doubaoSpeechKey'] as String? ?? '',
      difyConversationIds: ids,
    );
  }

  AssistantPrefs copy() {
    return AssistantPrefs.fromJson(Map<String, dynamic>.from(toJson()));
  }
}

class BackendStore {
  BackendStore(this.store);

  final JsonStore store;
  AssistantPrefs prefs = AssistantPrefs();

  Future<void> load() async {
    final raw = await store.read(kAssistantPrefsKey);
    if (raw == null || raw.isEmpty) {
      prefs = AssistantPrefs();
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        prefs = AssistantPrefs.fromJson(Map<String, dynamic>.from(decoded));
        return;
      }
    } catch (_) {}
    prefs = AssistantPrefs();
  }

  Future<void> save() async {
    await store.write(kAssistantPrefsKey, jsonEncode(prefs.toJson()));
  }

  Future<void> upsert(AssistantBackend backend) async {
    final index = prefs.backends.indexWhere((b) => b.id == backend.id);
    if (index >= 0) {
      prefs.backends[index] = backend;
    } else {
      prefs.backends.add(backend);
    }
    prefs.activeBackendId = backend.id;
    await save();
  }

  Future<void> remove(String id) async {
    prefs.backends.removeWhere((b) => b.id == id);
    if (prefs.activeBackendId == id) {
      prefs.activeBackendId = prefs.backends.isEmpty ? '' : prefs.backends.first.id;
    }
    await save();
  }

  Future<void> select(String id) async {
    prefs.activeBackendId = id;
    await save();
  }
}

String _weatherCity(Object? raw) {
  final city = (raw as String?)?.trim() ?? '';
  if (city.isEmpty) return kDefaultWeatherCity;
  return city;
}

String _trimSlash(String raw) {
  var url = raw.trim();
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  return url;
}
