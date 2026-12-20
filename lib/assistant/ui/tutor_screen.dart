import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/tutor.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class TutorScreen extends StatefulWidget {
  const TutorScreen({super.key, required this.assistant});

  final AssistantState assistant;

  @override
  State<TutorScreen> createState() => _TutorScreenState();
}

class _TutorScreenState extends State<TutorScreen> {
  final _ask = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _answer = '';
  bool _busy = false;

  AssistantState get assistant => widget.assistant;

  @override
  void dispose() {
    _ask.dispose();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _ask.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    try {
      final answer = await assistant.askTutor(text);
      setState(() => _answer = answer);
    } catch (error) {
      setState(() => _answer = '家教提问失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addDoc() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) return;
    await assistant.knowledge.add(title: _title.text, body: _body.text);
    _title.clear();
    _body.clear();
    await assistant.refreshSidePanels();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final prefs = assistant.prefs;
    final target = resolveTutor(
      preference: prefs.tutorPreference,
      difyIds: prefs.ofKind(BackendKind.dify).map((b) => b.id).toList(),
      xiaozhiIds: prefs.xiaozhi.map((b) => b.id).toList(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('家教 / 知识库')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '当前：${target.label}',
                    style: const TextStyle(color: ClockColors.secondary),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _ask,
                    decoration: const InputDecoration(
                      hintText: '问一个知识点',
                      filled: true,
                      fillColor: ClockColors.surface,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? '查找中…' : '提问'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ClockColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SingleChildScrollView(
                        child: Text(
                          _answer.isEmpty ? '答案会显示在这里。本机知识库只摘录原文，不另接模型。' : _answer,
                          style: const TextStyle(fontSize: 16, height: 1.4),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            SizedBox(
              width: 360,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('本机文档', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(hintText: '标题', filled: true, fillColor: ClockColors.surface),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _body,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: '正文', filled: true, fillColor: ClockColors.surface),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _addDoc, child: const Text('加入知识库')),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final doc in assistant.docs)
                          ListTile(
                            title: Text(doc.title),
                            subtitle: Text(
                              doc.body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, color: ClockColors.red),
                              onPressed: () async {
                                await assistant.knowledge.remove(doc.id);
                                await assistant.refreshSidePanels();
                                setState(() {});
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
