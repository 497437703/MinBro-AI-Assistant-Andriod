import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/ring/ring_screen.dart';
import 'package:tablet_clock/shell/clock_shell.dart';
import 'package:tablet_clock/state/clock_state.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class ClockApp extends StatefulWidget {
  const ClockApp({super.key, this.state});

  final ClockState? state;

  @override
  State<ClockApp> createState() => _ClockAppState();
}

class _ClockAppState extends State<ClockApp> {
  ClockState? _state;
  Object? _error;

  String get _initialRoute =>
      WidgetsBinding.instance.platformDispatcher.defaultRouteName;

  @override
  void initState() {
    super.initState();
    if (widget.state != null) {
      _state = widget.state;
      return;
    }
    ClockState.load().then((s) {
      if (mounted) setState(() => _state = s);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e);
    });
  }

  @override
  Widget build(BuildContext context) {
    final route = _initialRoute;
    if (route.startsWith('/ring')) {
      return MaterialApp(
        title: '时钟',
        debugShowCheckedModeBanner: false,
        theme: buildClockTheme(),
        home: RingScreen.fromRoute(route),
      );
    }
    Widget home;
    if (_error != null) {
      home = const Scaffold(
        backgroundColor: ClockColors.bg,
        body: Center(child: Text('启动失败')),
      );
    } else if (_state == null) {
      home = const Scaffold(
        backgroundColor: ClockColors.bg,
        body: Center(
          child: CircularProgressIndicator(color: ClockColors.orange),
        ),
      );
    } else {
      home = ClockShell(state: _state!);
    }
    return MaterialApp(
      title: '时钟',
      debugShowCheckedModeBanner: false,
      theme: buildClockTheme(),
      home: home,
      onGenerateRoute: (settings) {
        final name = settings.name ?? '/';
        if (name.startsWith('/ring')) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => RingScreen.fromRoute(name),
          );
        }
        return null;
      },
    );
  }
}
