import 'package:material_ui/material_ui.dart';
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

/// Installed-app targets. Labels are exact launcher names; packages are fallbacks.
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

/// Swipe left or right to choose an app, then run the selected one.
/// Sits under the clock and agenda; it does not cover them.
class AppShortcutStrip extends StatefulWidget {
  const AppShortcutStrip({super.key, this.launcher = const AppLauncher()});

  final AppLauncher launcher;

  @override
  State<AppShortcutStrip> createState() => _AppShortcutStripState();
}

class _AppShortcutStripState extends State<AppShortcutStrip> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final app = kTabletApps[_index];
    final opened = await widget.launcher.launch(
      labels: app.labels,
      packages: app.packages,
    );
    if (!mounted || opened) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MissingAppScreen(name: app.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('assistant-app-pager'),
      height: 112,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ClockColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (index) => setState(() => _index = index),
                children: [
                  for (final app in kTabletApps)
                    Center(
                      child: Text(
                        app.name,
                        key: ValueKey('assistant-app-${app.name}'),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${_index + 1} / ${kTabletApps.length}',
                  key: const ValueKey('assistant-app-page'),
                  style: const TextStyle(color: ClockColors.secondary),
                ),
                TextButton(
                  key: const ValueKey('assistant-app-open'),
                  onPressed: _open,
                  child: const Text('打开'),
                ),
              ],
            ),
          ],
        ),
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
