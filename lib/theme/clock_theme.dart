import 'package:material_ui/material_ui.dart';

class ClockColors {
  static const bg = Color(0xFF0E1116);
  static const surface = Color(0xFF171B22);
  static const text = Color(0xFFF4F1EA);
  static const secondary = Color(0xFF8B919A);
  static const orange = Color(0xFFFF9F0A);
  static const red = Color(0xFFFF453A);
  static const gray = Color(0xFF3A3F47);
  static const hairline = Color(0xFF2A3038);
}

ThemeData buildClockTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'NotoSansSC',
    scaffoldBackgroundColor: ClockColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: ClockColors.orange,
      secondary: ClockColors.secondary,
      surface: ClockColors.bg,
      error: ClockColors.red,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: ClockColors.text,
      displayColor: ClockColors.text,
      fontFamily: 'NotoSansSC',
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: ClockColors.bg,
      foregroundColor: ClockColors.text,
      elevation: 0,
      centerTitle: true,
    ),
    dividerColor: ClockColors.hairline,
    splashFactory: InkRipple.splashFactory,
  );
}
