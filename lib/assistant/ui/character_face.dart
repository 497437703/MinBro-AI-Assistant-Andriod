import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/models.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class CharacterFace extends StatelessWidget {
  const CharacterFace({super.key, required this.mood, this.size = 240});

  final FaceMood mood;
  final double size;

  String get asset {
    switch (mood) {
      case FaceMood.listening:
        return 'assets/character/face_listening.jpg';
      case FaceMood.thinking:
        return 'assets/character/face_thinking.jpg';
      case FaceMood.speaking:
        return 'assets/character/face_speaking.jpg';
      case FaceMood.happy:
        return 'assets/character/face_happy.jpg';
      case FaceMood.sad:
        return 'assets/character/face_sad.jpg';
      case FaceMood.caring:
        return 'assets/character/face_caring.jpg';
      case FaceMood.surprised:
        return 'assets/character/face_surprised.jpg';
      case FaceMood.calm:
        return 'assets/character/face_calm.jpg';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: ClockColors.surface),
          child: Image.asset(
            asset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const ColoredBox(
              color: ClockColors.surface,
              child: Icon(Icons.face, color: ClockColors.orange, size: 72),
            ),
          ),
        ),
      ),
    );
  }
}
