import 'dart:convert';

import 'package:http/http.dart' as http;

/// Doubao speech synthesis HTTP. The key is a request header only.
/// Do not log the key, the request, or the response body.
const kVolcTtsUrl = 'https://openspeech.bytedance.com/api/v3/tts/unidirectional';
const kVolcTtsResource = 'seed-tts-2.0';
const kVolcTtsSpeaker = 'zh_female_vv_uranus_bigtts';

/// Per-request text limit for the unidirectional HTTP API.
const kVolcTtsMaxChars = 300;

/// Split [text] on sentence boundaries so every chunk is spoken.
/// A short chunk is not a substitute for the rest of the reply.
List<String> chunkSpeech(String text, {int limit = kVolcTtsMaxChars}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const [];
  if (limit < 1) return [trimmed];
  if (trimmed.length <= limit) return [trimmed];
  final parts = trimmed.split(RegExp(r'(?<=[。！？!?；;\n])'));
  final out = <String>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isEmpty) return;
    out.add(buf.toString());
    buf.clear();
  }

  for (final part in parts) {
    if (part.isEmpty) continue;
    if (part.length > limit) {
      flush();
      for (var i = 0; i < part.length; i += limit) {
        final end = i + limit < part.length ? i + limit : part.length;
        out.add(part.substring(i, end));
      }
      continue;
    }
    if (buf.length + part.length > limit) flush();
    buf.write(part);
  }
  flush();
  return out;
}

/// Join base64 audio chunks from the NDJSON stream. Returns null when
/// the body has no audio. Never includes the API key.
List<int>? decodeVolcTtsStream(String body) {
  final out = <int>[];
  for (final line in body.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      continue;
    }
    if (decoded is! Map) continue;
    final data = decoded['data'];
    if (data is! String || data.isEmpty) continue;
    try {
      out.addAll(base64Decode(data));
    } catch (_) {
      continue;
    }
  }
  if (out.isEmpty) return null;
  return out;
}

Future<List<int>?> synthesizeVolcTts({
  required String apiKey,
  required String text,
  http.Client? client,
}) async {
  final key = apiKey.trim();
  final spoken = text.trim();
  if (key.isEmpty || spoken.isEmpty) return null;
  final owned = client == null;
  final httpClient = client ?? http.Client();
  try {
    final request = http.Request('POST', Uri.parse(kVolcTtsUrl));
    request.headers['Content-Type'] = 'application/json';
    request.headers['X-Api-Key'] = key;
    request.headers['X-Api-Resource-Id'] = kVolcTtsResource;
    request.headers['X-Api-Request-Id'] =
        'clock-${DateTime.now().microsecondsSinceEpoch}';
    request.body = jsonEncode({
      'req_params': {
        'text': spoken,
        'speaker': kVolcTtsSpeaker,
        'audio_params': {
          'format': 'mp3',
          'sample_rate': 24000,
        },
      },
    });
    final response =
        await httpClient.send(request).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      await response.stream.drain<void>().timeout(const Duration(seconds: 5));
      return null;
    }
    final body = await response.stream
        .bytesToString()
        .timeout(const Duration(seconds: 20));
    return decodeVolcTtsStream(body);
  } catch (_) {
    return null;
  } finally {
    if (owned) httpClient.close();
  }
}
