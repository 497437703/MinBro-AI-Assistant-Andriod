import 'dart:convert';

import 'package:http/http.dart' as http;

class DifyClient {
  DifyClient({
    required this.apiKey,
    required this.apiUrl,
    required this.userId,
    Map<String, String>? conversationIds,
    http.Client? httpClient,
  })  : conversationIds = conversationIds ?? <String, String>{},
        _http = httpClient ?? http.Client();

  final String apiKey;
  final String apiUrl;
  final String userId;
  final Map<String, String> conversationIds;
  final http.Client _http;

  String get _root {
    var url = apiUrl.trim();
    if (url.startsWith('ws://')) url = url.replaceFirst('ws://', 'http://');
    if (url.startsWith('wss://')) url = url.replaceFirst('wss://', 'https://');
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Future<String> send({
    required String message,
    required String sessionId,
    bool newConversation = false,
  }) async {
    if (newConversation) conversationIds.remove(sessionId);
    final existing = conversationIds[sessionId];
    final body = <String, Object?>{
      'inputs': <String, Object>{},
      'query': message,
      'response_mode': 'blocking',
      'user': userId,
      if (existing != null && existing.isNotEmpty) 'conversation_id': existing,
    };
    final response = await _http
        .post(
          Uri.parse('$_root/chat-messages'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode == 404 &&
        response.body.contains('Conversation Not Exists')) {
      conversationIds.remove(sessionId);
      return send(message: message, sessionId: sessionId);
    }
    if (response.statusCode != 200) {
      throw Exception('Dify ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body);
    if (data is! Map) throw Exception('Dify 返回无法解析');
    final conversationId = data['conversation_id'];
    if (conversationId is String && conversationId.isNotEmpty) {
      conversationIds[sessionId] = conversationId;
    }
    return data['answer'] as String? ?? '无回复';
  }
}
