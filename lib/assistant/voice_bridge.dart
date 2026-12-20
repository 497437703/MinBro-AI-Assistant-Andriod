import 'package:flutter/services.dart';

/// Native wake / conversation after first frame. Never constructed in [main].
class VoiceBridge {
  VoiceBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('cn.wumin.clock/voice');

  final MethodChannel _channel;

  VoidCallback? onWake;
  void Function(String text, {required bool isFinal})? onSpeech;
  void Function(String message)? onStatus;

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

  Future<void> startWake(String phrase, {String encoded = ''}) async {
    try {
      await _channel.invokeMethod<void>('startWake', {
        'phrase': phrase,
        'encoded': encoded,
      });
    } on MissingPluginException {
      // Widget tests / desktop.
    }
  }

  Future<void> startConversation() async {
    try {
      await _channel.invokeMethod<void>('startConversation');
    } on MissingPluginException {
      // ignore
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // ignore
    }
  }
}

bool containsWakePhrase(String heard, String phrase) {
  final a = heard.replaceAll(RegExp(r'\s+'), '');
  final b = phrase.replaceAll(RegExp(r'\s+'), '');
  return b.isNotEmpty && a.contains(b);
}
