import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';
import '../models/workout_result.dart';
import 'app_sheet.dart';

/// Asks for one of a few numbers, shown as large buttons. [clearLabel] offers a
/// way back to no value, answered as [clearValue].
Future<T?> showChoiceGridSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<T> values,
  required String Function(T value) labelOf,
  String? Function(T value)? detailOf,
  required T selected,
  required String clearLabel,
  required T clearValue,
}) => showAppSheet<T>(
  context,
  builder: (context) => AppSheet(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (subtitle != null) ...[
          Text(
            subtitle,
            style: const TextStyle(fontSize: 14, color: AppColors.darkMuted),
          ),
          const SizedBox(height: 14),
        ],
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: detailOf != null ? 1.25 : 1.4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final value in values)
              _ChoiceButton(
                label: labelOf(value),
                detail: detailOf?.call(value),
                selected: value == selected,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop(value);
                },
              ),
          ],
        ),
        if (selected != clearValue) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop(clearValue);
            },
            child: Text(clearLabel),
          ),
        ],
      ],
    ),
  ),
);

/// Plain-English reps-in-reserve anchor for each RPE step.
final Map<double, String> effortAnchors = {
  6: '4+ left',
  6.5: '3–4 left',
  7: '3 left',
  7.5: '2–3 left',
  8: '2 left',
  8.5: '1–2 left',
  9: '1 left',
  9.5: 'Maybe 1',
  10: 'Max',
};

const List<double> _rpeValues = [6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10];

/// Shows a circular (looping) scrollable wheel for picking RPE.
Future<double?> showEffortSheet(
  BuildContext context, {
  required double selected,
}) => showAppSheet<double>(
  context,
  builder: (_) => _RpeWheelSheet(initial: selected),
);

class _RpeWheelSheet extends StatefulWidget {
  const _RpeWheelSheet({required this.initial});

  final double initial;

  @override
  State<_RpeWheelSheet> createState() => _RpeWheelSheetState();
}

class _RpeWheelSheetState extends State<_RpeWheelSheet> {
  static const double _rowHeight = 60.0;
  late int _index;
  late final FixedExtentScrollController _controller;

  @override
  void initState() {
    super.initState();
    final found = _rpeValues.indexOf(widget.initial);
    _index = found >= 0 ? found : _rpeValues.indexOf(8);
    _controller = FixedExtentScrollController(initialItem: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _wrapIndex(int raw) =>
      ((raw % _rpeValues.length) + _rpeValues.length) % _rpeValues.length;

  void _spinToOffset(int delta) {
    if (delta == 0) return;
    _controller.animateToItem(
      _controller.selectedItem + delta,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final chosen = _rpeValues[_index];
    final anchor = effortAnchors[chosen] ?? '';

    return AppSheet(
      title: 'RPE',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            anchor.isNotEmpty
                ? 'How hard was it? · $anchor'
                : 'How hard was it?',
            style: const TextStyle(fontSize: 14, color: AppColors.darkMuted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: _rowHeight * 4,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: _rowHeight + 4,
                  decoration: BoxDecoration(
                    color: AppColors.darkSurfaceAlt,
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    onTapUp: (details) {
                      final fromMid =
                          details.localPosition.dy - constraints.maxHeight / 2;
                      _spinToOffset((fromMid / _rowHeight).round());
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
                        stops: [0, 0.30, 0.70, 1],
                      ).createShader(bounds),
                      child: ListWheelScrollView.useDelegate(
                        controller: _controller,
                        itemExtent: _rowHeight,
                        diameterRatio: 2.2,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (raw) {
                          final wrapped = _wrapIndex(raw);
                          if (wrapped != _index) {
                            HapticFeedback.selectionClick();
                            setState(() => _index = wrapped);
                          }
                        },
                        childDelegate: ListWheelChildLoopingListDelegate(
                          children: [
                            for (var i = 0; i < _rpeValues.length; i++)
                              Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      formatWorkoutNumber(_rpeValues[i]),
                                      style: TextStyle(
                                        fontSize: i == _index ? 40 : 26,
                                        fontWeight: i == _index
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        letterSpacing: -0.8,
                                        color: i == _index
                                            ? AppColors.accent
                                            : AppColors.darkMuted,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      effortAnchors[_rpeValues[i]] ?? '',
                                      style: TextStyle(
                                        fontSize: i == _index ? 15 : 13,
                                        fontWeight: FontWeight.w700,
                                        color: i == _index
                                            ? AppColors.darkInk
                                            : AppColors.darkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.initial > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).pop(0.0);
                    },
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop(chosen);
                  },
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.lightInk : AppColors.darkInk;
    final subFg = selected
        ? AppColors.lightInk.withValues(alpha: 0.72)
        : AppColors.darkMuted;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.accent : AppColors.darkSurfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: detail != null ? 22 : 24,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: subFg,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
