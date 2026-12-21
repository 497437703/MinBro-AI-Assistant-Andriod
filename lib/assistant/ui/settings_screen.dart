import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/assistant_state.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/assistant/ui/iot_screen.dart';
import 'package:tablet_clock/assistant/ui/tutor_screen.dart';
import 'package:tablet_clock/assistant/xiaozhi_client.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class AssistantSettingsScreen extends StatefulWidget {
  const AssistantSettingsScreen({super.key, required this.assistant});

  final AssistantState assistant;

  @override
  State<AssistantSettingsScreen> createState() => _AssistantSettingsScreenState();
}

class _AssistantSettingsScreenState extends State<AssistantSettingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final TextEditingController _phrase;
  late final TextEditingController _city;
  late final TextEditingController _albumPath;
  late final TextEditingController _baiduToken;
  late final TextEditingController _haUrl;
  late final TextEditingController _haToken;

  AssistantState get assistant => widget.assistant;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    final prefs = assistant.prefs;
    _phrase = TextEditingController(text: prefs.wakePhrase);
    _city = TextEditingController(text: prefs.weatherCity);
    _albumPath = TextEditingController(text: prefs.baiduAlbumPath);
    _baiduToken = TextEditingController(text: prefs.baiduAccessToken);
    _haUrl = TextEditingController(text: prefs.haUrl);
    _haToken = TextEditingController(text: prefs.haToken);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _phrase.dispose();
    _city.dispose();
    _albumPath.dispose();
    _baiduToken.dispose();
    _haUrl.dispose();
    _haToken.dispose();
    super.dispose();
  }

  Future<void> _persist() async {
    assistant.prefs.wakePhrase =
        _phrase.text.trim().isEmpty ? '小智' : _phrase.text.trim();
    assistant.prefs.weatherCity =
        _city.text.trim().isEmpty ? '北京' : _city.text.trim();
    assistant.prefs.baiduAlbumPath = _albumPath.text.trim();
    assistant.prefs.baiduAccessToken = _baiduToken.text.trim();
    assistant.prefs.haUrl = _haUrl.text.trim();
    assistant.prefs.haToken = _haToken.text.trim();
    await assistant.savePrefs();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('助手设置'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: '通用'),
            Tab(text: 'AI模型'),
            Tab(text: '小智'),
            Tab(text: '物联'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _GeneralTab(
            assistant: assistant,
            phrase: _phrase,
            city: _city,
            albumPath: _albumPath,
            baiduToken: _baiduToken,
            onSave: _persist,
            onChanged: () => setState(() {}),
          ),
          _ModelsTab(
            assistant: assistant,
            onChanged: () => setState(() {}),
          ),
          _XiaozhiTab(assistant: assistant, onChanged: () => setState(() {})),
          IotControlPanel(
            assistant: assistant,
            haUrl: _haUrl,
            haToken: _haToken,
            onSave: _persist,
            onChanged: () => setState(() {}),
          ),
        ],
      ),
    );
  }
}

class _GeneralTab extends StatelessWidget {
  const _GeneralTab({
    required this.assistant,
    required this.phrase,
    required this.city,
    required this.albumPath,
    required this.baiduToken,
    required this.onSave,
    required this.onChanged,
  });

  final AssistantState assistant;
  final TextEditingController phrase;
  final TextEditingController city;
  final TextEditingController albumPath;
  final TextEditingController baiduToken;
  final Future<void> Function() onSave;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final prefs = assistant.prefs;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        SwitchListTile(
          title: const Text('唤醒词'),
          subtitle: const Text(
            '首页先显示时钟和相册，再在独立进程里听唤醒词。唤醒后保持对话，不用按着说话。唤醒失败时时钟仍可用。',
          ),
          value: prefs.wakeEnabled,
          onChanged: (value) async {
            prefs.wakeEnabled = value;
            await onSave();
          },
        ),
        TextField(
          controller: phrase,
          decoration: const InputDecoration(
            labelText: '唤醒短语',
            helperText: '默认「小智」。用中文短词。改完回车即生效。',
          ),
          onSubmitted: (_) => onSave(),
          onEditingComplete: () {
            onSave();
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: city,
          decoration: const InputDecoration(
            labelText: '天气城市',
            helperText: '默认北京。只用于天气，不是时区。助手首页也可以改。时钟始终跟平板系统时区。',
          ),
          onSubmitted: (_) => onSave(),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('assistant-baidu-path'),
          controller: albumPath,
          decoration: const InputDecoration(
            labelText: '网盘路径',
            hintText: '/照片/全家福',
            helperText: '圆形相册轮播这个文件夹。未填写令牌时仍用自带全家福。',
          ),
          onSubmitted: (_) => onSave(),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('assistant-baidu-token'),
          controller: baiduToken,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: '网盘令牌',
            helperText: '有令牌才读取上面的文件夹。首页不显示登录说明。',
          ),
          onSubmitted: (_) => onSave(),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(onPressed: onSave, child: const Text('保存通用设置')),
        ),
        const SizedBox(height: 20),
        const Text('天气', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          _weatherLine(assistant),
          style: const TextStyle(color: ClockColors.secondary),
        ),
        const SizedBox(height: 20),
        const Text('今日日程', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (assistant.todayEvents.isEmpty)
          const Text('没有日程', style: TextStyle(color: ClockColors.secondary))
        else
          for (final event in assistant.todayEvents.take(8))
            ListTile(
              dense: true,
              title: Text(event.title),
              subtitle: Text(DateFormat('HH:mm').format(event.start)),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: ClockColors.red),
                onPressed: () async {
                  await assistant.agenda.remove(event.id);
                  await assistant.refreshSidePanels();
                  onChanged();
                },
              ),
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _addEvent(context, assistant, onChanged),
            icon: const Icon(Icons.add, color: ClockColors.orange),
            label: const Text('添加日程'),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          '灯、窗帘、净化器、热水器、插座、空调在「物联」页。',
          style: TextStyle(color: ClockColors.secondary),
        ),
        const SizedBox(height: 20),
        const Text('家教', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        DropdownButton<String>(
          value: prefs.tutorPreference,
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('自动（Dify → 小智 → 本机）')),
            DropdownMenuItem(value: 'dify', child: Text('Dify')),
            DropdownMenuItem(value: 'xiaozhi', child: Text('小智')),
            DropdownMenuItem(value: 'local', child: Text('本机知识库')),
          ],
          onChanged: (value) async {
            if (value == null) return;
            prefs.tutorPreference = value;
            await onSave();
          },
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TutorScreen(assistant: assistant),
                ),
              );
            },
            child: const Text('打开家教'),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '时区：本机时钟使用系统时区，不在应用里钉死城市。',
          style: TextStyle(color: ClockColors.secondary),
        ),
      ],
    );
  }

  String _weatherLine(AssistantState assistant) {
    final city = assistant.prefs.weatherCity.trim();
    if (city.isEmpty) return '未设置城市（不影响时钟时区）';
    final now = assistant.weatherNow;
    if (now != null) return '${now.place} ${now.temperatureC}° ${now.summary}';
    if (assistant.weatherFailed) return '$city 天气暂时不可用';
    return '$city 正在更新天气';
  }
}

Future<void> _addEvent(
  BuildContext context,
  AssistantState assistant,
  VoidCallback onChanged,
) async {
  final title = TextEditingController();
  final picked = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: ClockColors.surface,
      title: const Text('添加今日日程'),
      content: TextField(
        controller: title,
        autofocus: true,
        decoration: const InputDecoration(hintText: '标题'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('添加'),
        ),
      ],
    ),
  );
  final text = title.text.trim();
  title.dispose();
  if (picked != true || text.isEmpty) return;
  final now = DateTime.now();
  await assistant.agenda.add(
    title: text,
    start: DateTime(now.year, now.month, now.day, now.hour, now.minute),
  );
  await assistant.refreshSidePanels();
  onChanged();
}

class DoubaoSettingsPage extends StatefulWidget {
  const DoubaoSettingsPage({super.key, required this.assistant});

  final AssistantState assistant;

  @override
  State<DoubaoSettingsPage> createState() => _DoubaoSettingsPageState();
}

class _DoubaoSettingsPageState extends State<DoubaoSettingsPage> {
  late final TextEditingController _key;
  late final TextEditingController _endpoint;
  late final TextEditingController _speech;

  @override
  void initState() {
    super.initState();
    final prefs = widget.assistant.prefs;
    _key = TextEditingController(text: prefs.doubaoApiKey);
    _endpoint = TextEditingController(text: prefs.doubaoEndpoint);
    _speech = TextEditingController(text: prefs.doubaoSpeechKey);
  }

  @override
  void dispose() {
    _key.dispose();
    _endpoint.dispose();
    _speech.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final prefs = widget.assistant.prefs;
    prefs.doubaoApiKey = _key.text.trim();
    prefs.doubaoEndpoint = _endpoint.text.trim();
    prefs.doubaoSpeechKey = _speech.text.trim();
    await widget.assistant.savePrefs();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('豆包')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const Text(
            '语音提问走火山方舟。在电脑上复制 API Key、接入点 ID，以及语音合成 Key。两把 Key 不一样，只存在这台平板上。',
            style: TextStyle(fontSize: 16, height: 1.35, color: ClockColors.secondary),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('doubao-api-key'),
            controller: _key,
            obscureText: true,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
              labelText: 'API Key',
              helperText: '只用于火山方舟对话，不会拿去合成语音。',
              helperMaxLines: 2,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('doubao-endpoint'),
            controller: _endpoint,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
              labelText: '接入点/模型',
              hintText: 'ep- 开头的接入点 ID',
              helperText: '火山方舟推理接入点。不用打开浏览器。',
              helperMaxLines: 2,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('doubao-speech-key'),
            controller: _speech,
            obscureText: true,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
              labelText: '语音合成 Key',
              helperText: '豆包语音的 Key。留空就用系统语音；没有中文语音就响一声。',
              helperMaxLines: 2,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _save,
              child: const Text('保存豆包'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelsTab extends StatelessWidget {
  const _ModelsTab({
    required this.assistant,
    required this.onChanged,
  });

  final AssistantState assistant;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    const kinds = [
      BackendKind.dify,
      BackendKind.minimax,
      BackendKind.chatgpt,
      BackendKind.gemini,
    ];
    final ready = assistant.prefs.doubaoReady;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Card(
          color: ClockColors.surface,
          child: ListTile(
            key: const ValueKey('doubao-settings-row'),
            title: const Text('豆包', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            subtitle: Text(ready ? '已填写 API Key 和接入点' : '点按填写 API Key 和接入点'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DoubaoSettingsPage(assistant: assistant),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        for (final kind in kinds) ...[
          _KindCard(
            title: kind.label,
            subtitle: kind.settingsHint,
            backends: assistant.prefs.ofKind(kind),
            activeId: assistant.prefs.activeBackendId,
            onAdd: () => _edit(context, kind: kind),
            onEdit: (backend) => _edit(context, kind: kind, existing: backend),
            onDelete: (backend) async {
              await assistant.backends.remove(backend.id);
              onChanged();
            },
            onSelect: (backend) async {
              await assistant.backends.select(backend.id);
              onChanged();
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Future<void> _edit(
    BuildContext context, {
    required BackendKind kind,
    AssistantBackend? existing,
  }) async {
    final name = TextEditingController(text: existing?.name ?? kind.label);
    final key = TextEditingController(text: existing?.apiKey ?? '');
    final url = TextEditingController(
      text: existing?.baseUrl.isNotEmpty == true
          ? existing!.baseUrl
          : kind.defaultBaseUrl,
    );
    final model = TextEditingController(
      text: existing?.model.isNotEmpty == true
          ? existing!.model
          : kind.defaultModel,
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ClockColors.surface,
        title: Text(existing == null ? '添加${kind.label}' : '编辑${kind.label}'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: '名称')),
              TextField(controller: url, decoration: const InputDecoration(labelText: '地址')),
              TextField(controller: key, decoration: const InputDecoration(labelText: 'API Key')),
              if (kind != BackendKind.dify)
                TextField(
                  controller: model,
                  decoration: InputDecoration(
                    labelText: kind == BackendKind.doubao ? '推理接入点 ID' : '模型',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('保存')),
        ],
      ),
    );
    final saved = ok == true;
    final next = AssistantBackend(
      id: existing?.id ?? newId(),
      kind: kind,
      name: name.text.trim().isEmpty ? kind.label : name.text.trim(),
      apiKey: key.text.trim(),
      baseUrl: url.text.trim(),
      model: model.text.trim(),
    );
    name.dispose();
    key.dispose();
    url.dispose();
    model.dispose();
    if (!saved) return;
    await assistant.backends.upsert(next);
    onChanged();
  }
}

class _XiaozhiTab extends StatelessWidget {
  const _XiaozhiTab({required this.assistant, required this.onChanged});

  final AssistantState assistant;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final list = assistant.prefs.xiaozhi;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          '小智 WebSocket 是可选后端，不是默认，也不是本机唤醒引擎。填了豆包之后，语音提问走豆包。这里不配也能用。文字走 listen/detect，不在启动路径上播放 Opus。',
          style: TextStyle(fontSize: 16, height: 1.35, color: ClockColors.secondary),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () => _edit(context),
            child: const Text('添加小智服务'),
          ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Text('还没有小智配置')
        else
          for (final backend in list)
            Card(
              color: ClockColors.surface,
              child: ListTile(
                title: Text(backend.displayName),
                subtitle: Text(backend.baseUrl),
                selected: backend.id == assistant.prefs.activeBackendId,
                onTap: () async {
                  await assistant.backends.select(backend.id);
                  onChanged();
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _edit(context, existing: backend),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: ClockColors.red),
                      onPressed: () async {
                        await assistant.backends.remove(backend.id);
                        onChanged();
                      },
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, {AssistantBackend? existing}) async {
    final name = TextEditingController(text: existing?.name ?? '小智');
    final url = TextEditingController(
      text: existing?.baseUrl.isNotEmpty == true
          ? existing!.baseUrl
          : BackendKind.xiaozhi.defaultBaseUrl,
    );
    final mac = TextEditingController(
      text: existing?.macAddress.isNotEmpty == true
          ? existing!.macAddress
          : syntheticMac(existing?.id ?? newId()),
    );
    final token = TextEditingController(text: existing?.token ?? 'test-token');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ClockColors.surface,
        title: Text(existing == null ? '添加小智' : '编辑小智'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: '名称')),
              TextField(controller: url, decoration: const InputDecoration(labelText: 'WebSocket 地址')),
              TextField(controller: mac, decoration: const InputDecoration(labelText: '设备 MAC')),
              TextField(controller: token, decoration: const InputDecoration(labelText: 'Token')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('保存')),
        ],
      ),
    );
    final saved = ok == true;
    final next = AssistantBackend(
      id: existing?.id ?? newId(),
      kind: BackendKind.xiaozhi,
      name: name.text.trim().isEmpty ? '小智' : name.text.trim(),
      baseUrl: url.text.trim(),
      macAddress: mac.text.trim(),
      token: token.text.trim().isEmpty ? 'test-token' : token.text.trim(),
    );
    name.dispose();
    url.dispose();
    mac.dispose();
    token.dispose();
    if (!saved) return;
    await assistant.backends.upsert(next);
    onChanged();
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.title,
    required this.subtitle,
    required this.backends,
    required this.activeId,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final List<AssistantBackend> backends;
  final String activeId;
  final VoidCallback onAdd;
  final ValueChanged<AssistantBackend> onEdit;
  final ValueChanged<AssistantBackend> onDelete;
  final ValueChanged<AssistantBackend> onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: ClockColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                const Spacer(),
                IconButton(onPressed: onAdd, icon: const Icon(Icons.add, color: ClockColors.orange)),
              ],
            ),
            Text(subtitle, style: const TextStyle(color: ClockColors.secondary, fontSize: 13)),
            if (backends.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('还没有配置', style: TextStyle(color: ClockColors.secondary)),
              )
            else
              for (final backend in backends)
                ListTile(
                  dense: true,
                  title: Text(backend.displayName),
                  subtitle: Text(
                    backend.baseUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  selected: backend.id == activeId,
                  onTap: () => onSelect(backend),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(Icons.edit), onPressed: () => onEdit(backend)),
                      IconButton(
                        icon: const Icon(Icons.delete, color: ClockColors.red),
                        onPressed: () => onDelete(backend),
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
