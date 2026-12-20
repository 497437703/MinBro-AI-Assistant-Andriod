import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tablet_clock/app.dart';
import 'package:timezone/data/latest.dart' as tzdata;

/// Launch path: orientation + UI chrome only. Do not construct a player
/// or recorder before [runApp].
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const ClockApp());
}
