import 'package:tablet_clock/assistant/models.dart';

/// Prefer a Dify app (knowledge workflow), then Xiaozhi, then on-device docs.
TutorTarget resolveTutor({
  required String preference,
  required List<String> difyIds,
  required List<String> xiaozhiIds,
  String? savedConfigId,
}) {
  String? pick(List<String> ids) {
    if (savedConfigId != null && ids.contains(savedConfigId)) {
      return savedConfigId;
    }
    if (ids.isEmpty) return null;
    return ids.first;
  }

  TutorTarget? from(String source) {
    switch (source) {
      case 'dify':
        final id = pick(difyIds);
        if (id == null) return null;
        return TutorTarget(source: TutorSource.dify, backendId: id, label: 'Dify');
      case 'xiaozhi':
        final id = pick(xiaozhiIds);
        if (id == null) return null;
        return TutorTarget(
          source: TutorSource.xiaozhi,
          backendId: id,
          label: '小智',
        );
      case 'local':
        return const TutorTarget(source: TutorSource.local, label: '本机知识库');
      default:
        return null;
    }
  }

  if (preference != 'auto') {
    final chosen = from(preference);
    if (chosen != null) return chosen;
  }
  return from('dify') ??
      from('xiaozhi') ??
      const TutorTarget(source: TutorSource.local, label: '本机知识库');
}

/// Quote matching paragraphs from local docs. This is not a model.
List<KnowledgeHit> searchKnowledge(String question, List<KnowledgeDoc> docs) {
  var core = question
      .replaceAll(RegExp(r'[。！？!?，,、\s]'), '')
      .replaceAll(RegExp(r'(请问|什么是|是什么|怎么|如何|为什么|吗|呢|啊)'), '');
  if (core.length < 2) {
    core = question.replaceAll(RegExp(r'[。！？!?，,、\s]'), '');
  }
  if (core.length < 2) return const [];

  final hits = <KnowledgeHit>[];
  for (final doc in docs) {
    final paragraphs = doc.body
        .split(RegExp(r'\n+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    for (final paragraph in paragraphs) {
      if (paragraph.contains(core) || doc.title.contains(core)) {
        hits.add(
          KnowledgeHit(
            title: doc.title,
            excerpt: paragraph.length > 280
                ? '${paragraph.substring(0, 280)}…'
                : paragraph,
          ),
        );
        if (hits.length >= 3) return hits;
      }
    }
  }
  return hits;
}
