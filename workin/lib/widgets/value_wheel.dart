import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';

/// Values from [from] to [to] in steps of [step]. The list always reaches well
/// past [current], and holds it even when it falls between two steps.
List<double> wheelValues({
  required double from,
  required double to,
  required double step,
  required double current,
}) {
  final top = current + step * 20 > to ? current + step * 20 : to;
  final values = [
    for (var i = 0; from + i * step <= top; i++)
      // Rounded so that steps like 0.1 don't pick up floating point noise.
      double.parse((from + i * step).toStringAsFixed(3)),
  ];
  if (!values.contains(current)) {
    values
      ..add(current)
      ..sort();
  }
  return values;
}

/// A number picked by spinning: the row in the middle is the value. Tapping
/// another row brings it to the middle.
///
/// The wheel keeps its own position, so give it a new key to move it to a value
/// from outside.
class ValueWheel extends StatefulWidget {
  const ValueWheel({
    super.key,
    required this.label,
    required this.values,
    required this.initialValue,
    required this.format,
    required this.onChanged,
  });

  static const rowHeight = 64.0;

  /// Says what the number is to screen readers; it is not drawn.
  final String label;
  final List<double> values;
  final double initialValue;
  final String Function(double value) format;
  final ValueChanged<double> onChanged;

  @override
  State<ValueWheel> createState() => _ValueWheelState();
}

class _ValueWheelState extends State<ValueWheel> {
  late int _index = widget.values.indexOf(widget.initialValue);
  late final _controller = FixedExtentScrollController(initialItem: _index);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onSelected(int index) {
    setState(() => _index = index);
    HapticFeedback.selectionClick();
    widget.onChanged(widget.values[index]);
  }

  void _spinTo(int index) {
    if (index < 0 || index >= widget.values.length) return;
    _controller.animateToItem(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  String? _textAt(int index) => index < 0 || index >= widget.values.length
      ? null
      : widget.format(widget.values[index]);

  @override
  Widget build(BuildContext context) {
    final higher = _textAt(_index + 1);
    final lower = _textAt(_index - 1);
    return Semantics(
      label: widget.label,
      value: _textAt(_index),
      increasedValue: higher,
      decreasedValue: lower,
      onIncrease: higher == null ? null : () => _spinTo(_index + 1),
      onDecrease: lower == null ? null : () => _spinTo(_index - 1),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          onTapUp: (details) {
            final fromMiddle =
                details.localPosition.dy - constraints.maxHeight / 2;
            _spinTo(_index + (fromMiddle / ValueWheel.rowHeight).round());
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.transparent,
              ],
              stops: [0, 0.35, 0.65, 1],
            ).createShader(bounds),
            child: ListWheelScrollView.useDelegate(
              controller: _controller,
              itemExtent: ValueWheel.rowHeight,
              diameterRatio: 4,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: _onSelected,
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: widget.values.length,
                builder: (context, index) => Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.format(widget.values[index]),
                      style: TextStyle(
                        fontSize: index == _index ? 44 : 28,
                        fontWeight: index == _index
                            ? FontWeight.w900
                            : FontWeight.w700,
                        letterSpacing: -1,
                        color: index == _index
                            ? AppColors.darkInk
                            : AppColors.darkMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wheels side by side over one band that marks the chosen row.
class WheelRow extends StatelessWidget {
  const WheelRow({super.key, required this.wheels, this.separator});

  final List<ValueWheel> wheels;
  final String? separator;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: ValueWheel.rowHeight * 4,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: ValueWheel.rowHeight + 4,
            decoration: BoxDecoration(
              color: AppColors.darkSurfaceAlt,
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          Row(
            children: [
              for (final (index, wheel) in wheels.indexed) ...[
                if (index > 0 && separator != null)
                  ExcludeSemantics(
                    child: Text(
                      separator!,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppColors.darkMuted,
                      ),
                    ),
                  ),
                Expanded(child: wheel),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
