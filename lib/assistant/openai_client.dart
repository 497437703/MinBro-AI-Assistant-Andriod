import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tablet_clock/assistant/models.dart';

/// OpenAI-compatible chat/completions used by MiniMax, ChatGPT, 豆包, Gemini.
class OpenAiCompatClient {
  OpenAiCompatClient({
    required this.apiKey,
    required this.baseUrl,
    required this.model,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String apiKey;
  final String baseUrl;
  final String model;
  final http.Client _http;
  final Map<String, List<Map<String, String>>> _history = {};

  String get completionsUrl {
    final root = baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    if (root.endsWith('/chat/completions')) return root;
    return '$root/chat/completions';
  }

  Future<String> send({
    required String message,
    required String sessionId,
    bool newConversation = false,
    String? systemPrompt,
    int maxTokens = 4096,
  }) async {
    if (newConversation) _history.remove(sessionId);
    final history = _history.putIfAbsent(sessionId, () => []);
    if (systemPrompt != null &&
        systemPrompt.isNotEmpty &&
        history.every((turn) => turn['role'] != 'system')) {
      history.insert(0, {'role': 'system', 'content': systemPrompt});
    }
    history.add({'role': 'user', 'content': message});

    final response = await _http
        .post(
          Uri.parse(completionsUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': model,
            'messages': history,
            'temperature': 0.7,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode != 200) {
      // Status only. The body can echo request details; never attach it.
      throw Exception('模型 ${response.statusCode}');
    }
    final data = jsonDecode(response.body);
    if (data is! Map) throw Exception('模型返回无法解析');
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) return '无回复';
    final first = choices.first;
    String content = '';
    if (first is Map) {
      final messageMap = first['message'];
      if (messageMap is Map) {
        content = messageMap['content'] as String? ?? '';
      }
    }
    content = stripThinkingTags(content);
    if (content.isEmpty) content = '无回复';
    history.add({'role': 'assistant', 'content': content});
    return content;
  }

  void clear(String sessionId) => _history.remove(sessionId);
}

String stripThinkingTags(String content) {
  return content.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
}

String openAiCompatUrl(AssistantBackend backend) {
  final custom = backend.baseUrl.trim();
  if (custom.isNotEmpty) return custom;
  return backend.kind.defaultBaseUrl;
}

String openAiCompatModel(AssistantBackend backend) {
  final custom = backend.model.trim();
  if (custom.isNotEmpty) return custom;
  return backend.kind.defaultModel;
}
