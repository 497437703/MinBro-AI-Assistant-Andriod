import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tablet_clock/native/app_launcher.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class TabletApp {
  const TabletApp({
    required this.name,
    required this.labels,
    required this.packages,
  });

  final String name;
  final List<String> labels;
  final List<String> packages;
}

class ExtraApp {
  const ExtraApp({required this.packageName, required this.label});

  final String packageName;
  final String label;

  Map<String, String> toJson() => {'package': packageName, 'label': label};
}

/// Built-in targets. Labels are exact launcher names; packages are fallbacks.
const kTabletApps = <TabletApp>[
  TabletApp(
    name: 'QQ音乐',
    labels: ['QQ音乐'],
    packages: ['com.tencent.qqmusic', 'com.tencent.qqmusicpad'],
  ),
  TabletApp(
    name: '英语听说',
    labels: ['英语听说', 'E听说', 'E听说中学'],
    packages: [
      'com.ets100.secondary',
      'com.ets100.ets',
      'com.iflytek.xst.english',
    ],
  ),
  TabletApp(
    name: '央视新闻',
    labels: ['央视新闻'],
    packages: ['cn.cntvnews'],
  ),
];

const _extraAppsKey = 'clock_extra_apps';

/// Icon row under the clock. Tap an icon to open that app.
class AppShortcutStrip extends StatefulWidget {
  const AppShortcutStrip({
    super.key,
    this.launcher = const AppLauncher(),
    this.onLeave,
    this.onStay,
  });

  final AppLauncher launcher;

  /// Stop the microphone before another app covers the clock.
  final Future<void> Function()? onLeave;

  /// Launch failed, so the clock is still in front.
  final Future<void> Function()? onStay;

  @override
  State<AppShortcutStrip> createState() => _AppShortcutStripState();
}

class _AppShortcutStripState extends State<AppShortcutStrip> {
  List<ExtraApp> _extras = const [];
  final Map<String, Uint8List> _icons = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _loadExtras();
    await _loadIcons();
  }

  Future<void> _loadExtras() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_extraAppsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final extras = <ExtraApp>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final packageName = (item['package'] as String? ?? '').trim();
        final label = (item['label'] as String? ?? '').trim();
        if (packageName.isEmpty || label.isEmpty) continue;
        extras.add(ExtraApp(packageName: packageName, label: label));
      }
      if (!mounted) return;
      setState(() => _extras = extras);
    } catch (_) {}
  }

  Future<void> _saveExtras() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _extraAppsKey,
        jsonEncode(_extras.map((app) => app.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _loadIcons() async {
    for (final app in kTabletApps) {
      final pkg = await _resolve(app.labels, app.packages);
      if (pkg == null) continue;
      final bytes = await widget.launcher.icon(pkg);
      if (bytes == null || !mounted) continue;
      setState(() => _icons[app.name] = bytes);
    }
    for (final extra in _extras) {
      final bytes = await widget.launcher.icon(extra.packageName);
      if (bytes == null || !mounted) continue;
      setState(() => _icons[extra.packageName] = bytes);
    }
  }

  Future<String?> _resolve(List<String> labels, List<String> packages) async {
    final installed = await widget.launcher.installed();
    for (final label in labels) {
      for (final app in installed) {
        if (app.label == label) return app.packageName;
      }
    }
    final known = packages.toSet();
    for (final app in installed) {
      if (known.contains(app.packageName)) return app.packageName;
    }
    return null;
  }

  Future<void> _openNamed({
    required String name,
    required List<String> labels,
    required List<String> packages,
  }) async {
    await widget.onLeave?.call();
    final opened = await widget.launcher.launch(
      name: name,
      labels: labels,
      packages: packages,
    );
    if (!mounted) return;
    if (opened) return;
    await widget.onStay?.call();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MissingAppScreen(name: name)),
    );
  }

  Future<void> _add() async {
    final picked = await Navigator.of(context).push<ExtraApp>(
      MaterialPageRoute(builder: (_) => PickInstalledAppScreen(launcher: widget.launcher)),
    );
    if (picked == null || !mounted) return;
    if (_extras.any((app) => app.packageName == picked.packageName)) return;
    setState(() => _extras = [..._extras, picked]);
    await _saveExtras();
    final bytes = await widget.launcher.icon(picked.packageName);
    if (bytes != null && mounted) {
      setState(() => _icons[picked.packageName] = bytes);
    }
  }

  Future<void> _remove(ExtraApp app) async {
    setState(() {
      _extras = _extras.where((item) => item.packageName != app.packageName).toList();
      _icons.remove(app.packageName);
    });
    await _saveExtras();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('assistant-app-row'),
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final app in kTabletApps)
            _AppIcon(
              key: ValueKey('assistant-app-${app.name}'),
              label: app.name,
              bytes: _icons[app.name],
              onTap: () => _openNamed(
                name: app.name,
                labels: app.labels,
                packages: app.packages,
              ),
            ),
          for (final extra in _extras)
            _AppIcon(
              key: ValueKey('assistant-app-extra-${extra.packageName}'),
              label: extra.label,
              bytes: _icons[extra.packageName],
              onTap: () => _openNamed(
                name: extra.label,
                labels: [extra.label],
                packages: [extra.packageName],
              ),
              onLongPress: () => _remove(extra),
            ),
          _AppIcon(
            key: const ValueKey('assistant-app-add'),
            label: '添加',
            icon: Icons.add,
            onTap: _add,
          ),
        ],
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({
    super.key,
    required this.label,
    required this.onTap,
    this.bytes,
    this.icon,
    this.onLongPress,
  });

  final String label;
  final Uint8List? bytes;
  final IconData? icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _glyph(),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glyph() {
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(bytes!, width: 48, height: 48, fit: BoxFit.cover),
      );
    }
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: ClockColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon ?? Icons.apps, color: ClockColors.orange),
    );
  }
}

class PickInstalledAppScreen extends StatefulWidget {
  const PickInstalledAppScreen({super.key, required this.launcher});

  final AppLauncher launcher;

  @override
  State<PickInstalledAppScreen> createState() => _PickInstalledAppScreenState();
}

class _PickInstalledAppScreenState extends State<PickInstalledAppScreen> {
  List<InstalledApp>? _apps;

  @override
  void initState() {
    super.initState();
    widget.launcher.installed().then((apps) {
      if (mounted) setState(() => _apps = apps);
    });
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    return Scaffold(
      key: const ValueKey('assistant-app-picker'),
      backgroundColor: ClockColors.bg,
      appBar: AppBar(
        backgroundColor: ClockColors.bg,
        title: const Text('添加应用'),
      ),
      body: apps == null
          ? const Center(child: CircularProgressIndicator(color: ClockColors.orange))
          : apps.isEmpty
              ? const Center(child: Text('没有可添加的应用', style: TextStyle(fontSize: 20)))
              : ListView.builder(
                  itemCount: apps.length,
                  itemBuilder: (context, index) {
                    final app = apps[index];
                    return ListTile(
                      key: ValueKey('assistant-app-pick-${app.packageName}'),
                      title: Text(app.label, style: const TextStyle(fontSize: 20)),
                      onTap: () {
                        Navigator.pop(
                          context,
                          ExtraApp(packageName: app.packageName, label: app.label),
                        );
                      },
                    );
                  },
                ),
    );
  }
}

class MissingAppScreen extends StatelessWidget {
  const MissingAppScreen({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('assistant-app-missing'),
      backgroundColor: ClockColors.bg,
      appBar: AppBar(
        backgroundColor: ClockColors.bg,
        title: Text(name),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '这台设备上没有安装$name',
            key: const ValueKey('assistant-app-missing-text'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22),
          ),
        ),
      ),
    );
  }
}
