import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import 'value_wheel.dart';

const List<(int sets, int reps)> _strengthPresets = [
  (3, 8),
  (3, 10),
  (3, 12),
  (4, 6),
  (4, 8),
  (4, 10),
  (5, 5),
];

/// Modal wheel picker for choosing an exercise's programmed target sets × reps
/// (or sets × time for timed / cardio exercises).
Future<({int sets, int reps})?> showTargetSetsRepsSheet(
  BuildContext context, {
  required String exerciseName,
  required int initialSets,
  required int initialReps,
  bool isTimed = false,
  bool isCardio = false,
}) {
  return showModalBottomSheet<({int sets, int reps})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _TargetSetsRepsSheet(
      exerciseName: exerciseName,
      initialSets: initialSets,
      initialReps: initialReps,
      isTimed: isTimed,
      isCardio: isCardio,
    ),
  );
}

class _TargetSetsRepsSheet extends StatefulWidget {
  const _TargetSetsRepsSheet({
    required this.exerciseName,
    required this.initialSets,
    required this.initialReps,
    required this.isTimed,
    required this.isCardio,
  });

  final String exerciseName;
  final int initialSets;
  final int initialReps;
  final bool isTimed;
  final bool isCardio;

  @override
  State<_TargetSetsRepsSheet> createState() => _TargetSetsRepsSheetState();
}

class _TargetSetsRepsSheetState extends State<_TargetSetsRepsSheet> {
  late int _sets = widget.initialSets > 0
      ? widget.initialSets
      : (widget.isCardio ? 1 : 3);
  late int _reps = widget.initialReps > 0
      ? widget.initialReps
      : (widget.isCardio
            ? 20 * 60
            : widget.isTimed
            ? 30
            : 8);
  int _revision = 0;

  void _applyPreset(int sets, int reps) {
    HapticFeedback.selectionClick();
    setState(() {
      _sets = sets;
      _reps = reps;
      _revision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTimed = widget.isTimed || widget.isCardio;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.darkBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.exerciseName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!isTimed) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (s, r) in _strengthPresets)
                    _PresetChip(
                      label: '$s×$r',
                      selected: _sets == s && _reps == r,
                      onTap: () => _applyPreset(s, r),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            WheelRow(
              key: ValueKey(_revision),
              separator: '×',
              wheels: [
                ValueWheel(
                  label: 'Sets',
                  values: wheelValues(
                    from: 1,
                    to: 12,
                    step: 1,
                    current: _sets.toDouble(),
                  ),
                  initialValue: _sets.toDouble(),
                  format: (v) => '${v.round()}',
                  onChanged: (v) => setState(() => _sets = v.round()),
                ),
                if (isTimed)
                  ValueWheel(
                    label: 'Time',
                    values: widget.isCardio
                        ? wheelValues(
                            from: 60,
                            to: 10800,
                            step: 60,
                            current: _reps.toDouble(),
                          )
                        : wheelValues(
                            from: 5,
                            to: 600,
                            step: 5,
                            current: _reps.toDouble(),
                          ),
                    initialValue: _reps.toDouble(),
                    format: (v) {
                      final secs = v.round();
                      if (widget.isCardio) return '${(secs / 60).round()}m';
                      return secs < 60
                          ? '${secs}s'
                          : formatClock(Duration(seconds: secs));
                    },
                    onChanged: (v) => setState(() => _reps = v.round()),
                  )
                else
                  ValueWheel(
                    label: 'Reps',
                    values: wheelValues(
                      from: 1,
                      to: 50,
                      step: 1,
                      current: _reps.toDouble(),
                    ),
                    initialValue: _reps.toDouble(),
                    format: (v) => '${v.round()}',
                    onChanged: (v) => setState(() => _reps = v.round()),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop((sets: _sets, reps: _reps)),
              child: const Text('Save target'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : AppColors.darkSurfaceAlt,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.lightInk : AppColors.darkInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
