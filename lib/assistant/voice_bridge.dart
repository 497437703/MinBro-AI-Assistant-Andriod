import 'package:flutter/services.dart';

/// Native wake / conversation after first frame. Never constructed in [main].
class VoiceBridge {
  VoiceBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('cn.wumin.clock/voice');

  final MethodChannel _channel;

  VoidCallback? onWake;
  void Function(String text, {required bool isFinal})? onSpeech;
  void Function(String message)? onStatus;

  /// Fired only after the :wake process is actually recording.
  VoidCallback? onRecordingStarted;

  void attach() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onWake':
          onWake?.call();
        case 'onSpeech':
          final args = call.arguments;
          if (args is Map) {
            final text = args['text'] as String? ?? '';
            final isFinal = args['final'] == true;
            if (text.isNotEmpty) onSpeech?.call(text, isFinal: isFinal);
          }
        case 'onStatus':
          final args = call.arguments;
          if (args is String) onStatus?.call(args);
        case 'onRecordingStarted':
          onRecordingStarted?.call();
      }
    });
  }

  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Returns true only when the native side accepted the request.
  /// The prompt 「请说小智」 waits for [onRecordingStarted], not this flag.
  Future<bool> startWake(String phrase, {String encoded = ''}) async {
    try {
      return await _channel.invokeMethod<bool>('startWake', {
            'phrase': phrase,
            'encoded': encoded,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startConversation() async {
    try {
      return await _channel.invokeMethod<bool>('startConversation') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// System TTS, or a short local cue when Chinese TTS is missing.
  /// Completes when speech ends, the cue ends, or the native timeout fires.
  Future<void> speak(String text, {int timeoutMs = 4000}) async {
    try {
      await _channel.invokeMethod<void>('speak', {
        'text': text,
        'timeoutMs': timeoutMs,
      });
    } catch (_) {
      // Clock stays up. Caller still starts dictation.
    }
  }

  /// 1 when playback finishes, 0 when it fails, -1 when [stop] cancels it.
  /// [bytes] is sent as a [Uint8List] so the platform codec delivers a byte[].
  Future<int> playAudio(List<int> bytes) async {
    final payload = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    try {
      return await _channel.invokeMethod<int>('playAudio', {
            'bytes': payload,
          }) ??
          0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> stopSpeak() async {
    try {
      await _channel.invokeMethod<void>('stopSpeak');
    } catch (_) {
      // ignore
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {
      // ignore
    }
  }
}

bool containsWakePhrase(String heard, String phrase) {
  final a = heard.replaceAll(RegExp(r'\s+'), '');
  final b = phrase.replaceAll(RegExp(r'\s+'), '');
  return b.isNotEmpty && a.contains(b);
}
