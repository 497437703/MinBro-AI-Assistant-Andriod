import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class RoundControl extends StatelessWidget {
  const RoundControl({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.filled = false,
    this.enabled = true,
    this.icon,
    this.diameter = 88,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final bool filled;
  final bool enabled;
  final IconData? icon;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? ClockColors.bg : color;
    final bg = filled ? color : color.withValues(alpha: 0.22);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: diameter,
          height: diameter,
          child: Material(
            color: enabled ? bg : ClockColors.gray.withValues(alpha: 0.4),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? onPressed : null,
              child: Center(
                child: icon != null
                    ? Icon(icon, color: enabled ? fg : ClockColors.secondary, size: 36)
                    : Text(
                        label,
                        style: TextStyle(
                          color: enabled ? fg : ClockColors.secondary,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ),
        if (icon != null) ...[
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: ClockColors.secondary, fontSize: 16),
          ),
        ],
      ],
    );
  }
}
