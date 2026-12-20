import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.unit,
    required this.onChanged,
  });

  final int min;
  final int max;
  final int value;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late FixedExtentScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = FixedExtentScrollController(initialItem: widget.value - widget.min);
  }

  @override
  void didUpdateWidget(TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        _controller.hasClients &&
        _controller.selectedItem != widget.value - widget.min) {
      _controller.jumpToItem(widget.value - widget.min);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.max - widget.min + 1;
    return Column(
      children: [
        Expanded(
          child: ListWheelScrollView.useDelegate(
            controller: _controller,
            itemExtent: 56,
            perspective: 0.003,
            diameterRatio: 1.4,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (i) => widget.onChanged(widget.min + i),
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: count,
              builder: (context, index) {
                final n = widget.min + index;
                final selected = n == widget.value;
                return Center(
                  child: Text(
                    n.toString().padLeft(2, '0'),
                    style: TextStyle(
                      fontSize: selected ? 44 : 28,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: selected ? ClockColors.text : ClockColors.secondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Text(
          widget.unit,
          style: const TextStyle(color: ClockColors.secondary, fontSize: 16),
        ),
      ],
    );
  }
}
