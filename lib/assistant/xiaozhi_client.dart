import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Xiaozhi WebSocket as a **separate** backend from HTTP models.
///
/// Text uses `listen` / `detect`. Binary Opus frames are ignored so this
/// clock APK never constructs a PCM/Opus player.
class XiaozhiClient {
  XiaozhiClient({
    required this.websocketUrl,
    required this.macAddress,
    required this.token,
    this.language = 'zh-CN',
  });

  final String websocketUrl;
  final String macAddress;
  final String token;
  final String language;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  final _llm = StringBuffer();
  Completer<String>? _pending;
  Timer? _timeout;

  bool get isConnected => _channel != null && _sub != null;

  Future<void> connect() async {
    await disconnect();
    final uri = Uri.parse(websocketUrl);
    final headers = <String, dynamic>{
      'device-id': macAddress,
      'client-id': macAddress,
      'protocol-version': '1',
      'Authorization': 'Bearer ${token.isEmpty ? 'test-token' : token}',
    };
    _channel = IOWebSocketChannel.connect(uri, headers: headers);
    _sub = _channel!.stream.listen(_onMessage, onError: _onError, onDone: _onDone);
    _channel!.sink.add(jsonEncode(xiaozhiHello(language)));
  }

  Future<String> sendText(String text) async {
    if (!isConnected) await connect();
    _llm.clear();
    _pending?.completeError(StateError('replaced'));
    final pending = Completer<String>();
    _pending = pending;
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 45), () {
      if (!pending.isCompleted) {
        pending.complete(_llm.isEmpty ? '小智没有在时限内回复' : _llm.toString());
      }
    });
    _channel!.sink.add(
      jsonEncode({
        'type': 'listen',
        'state': 'detect',
        'text': text,
        'source': 'text',
      }),
    );
    return pending.future;
  }

  void _onMessage(dynamic message) {
    if (message is! String) return;
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(message);
      if (decoded is Map) json = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    if (json == null) return;
    final type = json['type'] as String? ?? '';
    if (type == 'stt') return;
    if (type == 'llm') {
      final chunk = json['text'] as String? ?? '';
      _llm.write(chunk);
      return;
    }
    if (type == 'tts') {
      final state = json['state'] as String? ?? '';
      final sentence = json['text'] as String? ?? '';
      if (sentence.isNotEmpty && _llm.isEmpty) _llm.write(sentence);
      if (state == 'stop') _finish();
    }
  }

  void _finish() {
    final pending = _pending;
    _pending = null;
    _timeout?.cancel();
    if (pending != null && !pending.isCompleted) {
      pending.complete(_llm.toString().trim().isEmpty ? '无回复' : _llm.toString().trim());
    }
  }

  void _onError(Object error) {
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(error);
    }
  }

  void _onDone() {
    _channel = null;
    _sub = null;
    _finish();
  }

  Future<void> disconnect() async {
    _timeout?.cancel();
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }
}

Map<String, Object> xiaozhiHello(String language) {
  final code = language == 'en-US' ? 'en-US' : 'zh-CN';
  return {
    'type': 'hello',
    'version': 1,
    'transport': 'websocket',
    'language': code,
    'audio_params': {
      'format': 'opus',
      'sample_rate': 16000,
      'channels': 1,
      'frame_duration': 60,
    },
  };
}

String syntheticMac(String seed) {
  final bytes = seed.codeUnits;
  final parts = <String>[];
  var acc = 0xA5;
  for (var i = 0; i < 6; i++) {
    acc = (acc * 31 + (i < bytes.length ? bytes[i] : i * 17)) & 0xFF;
    parts.add(acc.toRadixString(16).padLeft(2, '0'));
  }
  return parts.join(':');
}
