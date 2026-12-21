import 'dart:convert';

import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/data/json_store.dart';

const kKnowledgeDocsKey = 'knowledge_docs';
const kAgendaEventsKey = 'clock_local_events';

class KnowledgeStore {
  KnowledgeStore(this._store);

  final JsonStore _store;

  Future<List<KnowledgeDoc>> load() async {
    final raw = await _store.read(kKnowledgeDocsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((item) => KnowledgeDoc.tryParse(Map<String, dynamic>.from(item)))
          .whereType<KnowledgeDoc>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<KnowledgeDoc> docs) async {
    await _store.write(
      kKnowledgeDocsKey,
      jsonEncode(docs.map((doc) => doc.toJson()).toList()),
    );
  }

  Future<void> add({required String title, required String body}) async {
    final docs = await load();
    await _write([
      ...docs,
      KnowledgeDoc(
        id: newId(),
        title: title.trim(),
        body: body.trim(),
      ),
    ]);
  }

  Future<void> remove(String id) async {
    final docs = await load();
    await _write(docs.where((doc) => doc.id != id).toList());
  }
}

class AgendaStore {
  AgendaStore(this._store);

  final JsonStore _store;

  Future<List<AgendaEvent>> load() async {
    final raw = await _store.read(kAgendaEventsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((item) => AgendaEvent.fromJson(Map<String, dynamic>.from(item)))
          .where((event) => event.title.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> add({required String title, required DateTime start}) async {
    final events = await load();
    events.add(
      AgendaEvent(id: newId(), title: title.trim(), start: start),
    );
    await _save(events);
  }

  Future<void> remove(String id) async {
    final events = await load();
    events.removeWhere((event) => event.id == id);
    await _save(events);
  }

  Future<void> replaceAll(List<AgendaEvent> events) async {
    await _save(events);
  }

  Future<void> replace(AgendaEvent event) async {
    final events = await load();
    final index = events.indexWhere((item) => item.id == event.id);
    if (index < 0) {
      events.add(event);
    } else {
      events[index] = event;
    }
    await _save(events);
  }

  Future<void> _save(List<AgendaEvent> events) async {
    await _store.write(
      kAgendaEventsKey,
      jsonEncode(events.map((e) => e.toJson()).toList()),
    );
  }
}
