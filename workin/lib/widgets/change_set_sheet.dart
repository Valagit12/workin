import 'dart:async';

import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import '../models/workout_result.dart';
import 'app_sheet.dart';
import 'choice_grid_sheet.dart';

/// What to do with the set: put [replacement] in its place, or remove it when
/// that is `null`.
typedef SetChange = ({ExerciseSet? replacement});

/// Fixes a logged set. Answers `null` when nothing should change.
Future<SetChange?> showChangeSetSheet(
  BuildContext context, {
  required ExerciseSet set,
  required bool inMinutes,
}) => showAppSheet<SetChange>(
  context,
  builder: (_) => _ChangeSetSheet(set: set, inMinutes: inMinutes),
);

class _ChangeSetSheet extends StatefulWidget {
  const _ChangeSetSheet({required this.set, required this.inMinutes});

  final ExerciseSet set;
  final bool inMinutes;

  @override
  State<_ChangeSetSheet> createState() => _ChangeSetSheetState();
}

class _ChangeSetSheetState extends State<_ChangeSetSheet> {
  double _weight = 0;
  double _reps = 0;
  double _seconds = 0;
  double _rpe = 0;

  @override
  void initState() {
    super.initState();
    _rpe = widget.set.rpe;
    switch (widget.set) {
      case final StrengthExerciseSet set:
        _weight = set.weight;
        _reps = set.reps;
      case final TimedExerciseSet set:
        _seconds = set.duration.inSeconds.toDouble();
    }
  }

  ExerciseSet _changed() => switch (widget.set) {
    final TimedExerciseSet set => TimedExerciseSet(
      duration: Duration(seconds: _seconds.round()),
      distance: set.distance,
      exercise: set.exercise,
      exerciseId: set.exerciseId,
      rpe: _rpe,
    ),
    final set => StrengthExerciseSet(
      reps: _reps,
      weight: _weight,
      exercise: set.exercise,
      exerciseId: set.exerciseId,
      rpe: _rpe,
    ),
  };

  Future<void> _pickEffort() async {
    final chosen = await showEffortSheet(context, selected: _rpe);
    if (chosen != null && mounted) {
      setState(() => _rpe = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondsStep = widget.inMinutes ? 60.0 : 5.0;
    return AppSheet(
      title: 'Change set',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.set is TimedExerciseSet)
            _Stepper(
              label: 'Time',
              text: formatClock(Duration(seconds: _seconds.round())),
              value: _seconds,
              step: secondsStep,
              min: secondsStep,
              onChanged: (value) => setState(() => _seconds = value),
            )
          else ...[
            _Stepper(
              label: 'Weight',
              text: formatWorkoutNumber(_weight),
              value: _weight,
              step: 2.5,
              min: 0,
              onChanged: (value) => setState(() => _weight = value),
            ),
            const SizedBox(height: 14),
            _Stepper(
              label: 'Reps',
              text: formatWorkoutNumber(_reps),
              value: _reps,
              step: 1,
              min: 1,
              onChanged: (value) => setState(() => _reps = value),
            ),
          ],
          const SizedBox(height: 16),
          Material(
            color: AppColors.darkSurfaceAlt,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _pickEffort,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'RPE',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      _rpe > 0 ? formatWorkoutNumber(_rpe) : 'None',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _rpe > 0
                            ? AppColors.accent
                            : AppColors.darkMuted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppColors.darkMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pop((replacement: null)),
                  child: const Text('Remove'),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop((replacement: _changed())),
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

/// A number between two large buttons.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.text,
    required this.value,
    required this.step,
    required this.min,
    required this.onChanged,
  });

  final String label;
  final String text;
  final double value;
  final double step;
  final double min;
  final ValueChanged<double> onChanged;

  void _change(double by) {
    final next = value + by;
    onChanged(next < min ? min : next);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _HoldButton(
          icon: Icons.remove,
          label: 'Less ${label.toLowerCase()}',
          onStep: value > min ? () => _change(-step) : null,
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: 38,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(label, style: const TextStyle(color: AppColors.darkMuted)),
            ],
          ),
        ),
        _HoldButton(
          icon: Icons.add,
          label: 'More ${label.toLowerCase()}',
          onStep: () => _change(step),
        ),
      ],
    );
  }
}

/// Steps once per tap, and keeps stepping while held.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.onStep,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onStep;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  Timer? _repeat;

  void _startRepeating() {
    _repeat = Timer.periodic(
      const Duration(milliseconds: 90),
      (_) => widget.onStep?.call(),
    );
  }

  void _stopRepeating() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stopRepeating();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onStep != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onStep,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onStep,
        onLongPressStart: (_) => _startRepeating(),
        onLongPressEnd: (_) => _stopRepeating(),
        onLongPressCancel: _stopRepeating,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.darkSurfaceAlt,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Icon(
            widget.icon,
            size: 30,
            color: enabled ? AppColors.darkInk : AppColors.darkBorder,
          ),
        ),
      ),
    );
  }
}
