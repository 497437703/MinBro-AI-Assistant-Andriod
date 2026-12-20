import 'dart:convert';

import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/data/json_store.dart';

const kAssistantSessionsKey = 'assistant_sessions';

class SessionStore {
  SessionStore(this._store);

  final JsonStore _store;
  final List<ChatSession> sessions = <ChatSession>[];

  Future<void> load() async {
    sessions.clear();
    final raw = await _store.read(kAssistantSessionsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final item in list) {
        if (item is Map) {
          sessions.add(ChatSession.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    } catch (_) {}
  }

  Future<void> save() async {
    await _store.write(
      kAssistantSessionsKey,
      jsonEncode(sessions.map((s) => s.toJson()).toList()),
    );
  }

  ChatSession? byId(String id) {
    for (final session in sessions) {
      if (session.id == id) return session;
    }
    return null;
  }

  Future<ChatSession> create({required String backendId}) async {
    final session = ChatSession(
      id: newId(),
      title: '新对话',
      backendId: backendId,
      updatedAt: DateTime.now(),
    );
    sessions.insert(0, session);
    await save();
    return session;
  }

  Future<void> touch(ChatSession session) async {
    session.updatedAt = DateTime.now();
    sessions.removeWhere((s) => s.id == session.id);
    sessions.insert(0, session);
    await save();
  }
}
