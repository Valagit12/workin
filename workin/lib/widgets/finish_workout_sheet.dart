import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout_result.dart';
import 'app_sheet.dart';
import 'exercise_avatar.dart';

/// How the open workout should end.
sealed class FinishChoice {
  const FinishChoice();
}

class DiscardWorkout extends FinishChoice {
  const DiscardWorkout();
}

class SaveWorkout extends FinishChoice {
  const SaveWorkout({required this.name, required this.keepAsWorkout});

  final String name;
  final bool keepAsWorkout;
}

/// Sums up the open workout before it ends. Answers `null` to keep going.
Future<FinishChoice?> showFinishWorkoutSheet(
  BuildContext context,
  ActiveWorkout active,
) => showAppSheet<FinishChoice>(
  context,
  builder: (_) => _FinishWorkoutSheet(active: active),
);

class _FinishWorkoutSheet extends StatefulWidget {
  const _FinishWorkoutSheet({required this.active});

  final ActiveWorkout active;

  @override
  State<_FinishWorkoutSheet> createState() => _FinishWorkoutSheetState();
}

class _FinishWorkoutSheetState extends State<_FinishWorkoutSheet> {
  final _nameController = TextEditingController();
  bool _keepAsWorkout = false;
  String? _nameError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _finish() {
    final active = widget.active;
    final typed = _nameController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (_keepAsWorkout && typed.isEmpty) {
      setState(() => _nameError = 'Give it a name so you can find it again.');
      return;
    }
    final resolvedName = active.isLive
        ? (typed.isNotEmpty ? typed : formatCalendarDate(DateTime.now()))
        : active.name;
    Navigator.of(context).pop(
      SaveWorkout(name: resolvedName, keepAsWorkout: _keepAsWorkout),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final sets = active.entries.whereType<ExerciseSet>().toList();
    final rest = active.entries.whereType<Rest>().fold(
      Duration.zero,
      (total, rest) => total + rest.duration,
    );
    final setCount = '${sets.length} ${sets.length == 1 ? 'set' : 'sets'}';

    return AppSheet(
      title: sets.isEmpty
          ? 'Nothing logged yet'
          : active.isLive
          ? 'Finish this workout?'
          : 'Finish ${active.name}?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            sets.isEmpty
                ? 'Log a set to save this workout.'
                : rest > Duration.zero
                ? '$setCount · ${formatDurationCompact(rest)} rest'
                : setCount,
            style: const TextStyle(color: AppColors.darkMuted),
          ),
          const SizedBox(height: 8),
          for (final id in {for (final set in sets) set.exerciseId})
            _ExerciseSummary(
              exercise: exerciseDefinitionsBox().get(id),
              sets: sets.where((set) => set.exerciseId == id).toList(),
            ),
          if (sets.isNotEmpty && active.isLive) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _nameError = null),
              decoration: InputDecoration(
                counterText: '',
                hintText: 'Name it (optional)',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 6),
            CheckboxListTile(
              value: _keepAsWorkout,
              onChanged: (value) =>
                  setState(() => _keepAsWorkout = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('Save it so I can repeat it'),
            ),
          ],
          const SizedBox(height: 16),
          if (sets.isEmpty)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Keep going'),
            )
          else
            FilledButton(
              onPressed: _finish,
              child: Text(active.isLive ? 'Finish' : 'Save workout'),
            ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(const DiscardWorkout()),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Discard workout'),
          ),
        ],
      ),
    );
  }
}

class _ExerciseSummary extends StatelessWidget {
  const _ExerciseSummary({required this.exercise, required this.sets});

  final ExerciseDefinition? exercise;
  final List<ExerciseSet> sets;

  @override
  Widget build(BuildContext context) {
    final exercise = this.exercise;
    final efforts = sets
        .where((set) => set.rpe > 0)
        .map((set) => formatWorkoutNumber(set.rpe))
        .join(', ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (exercise != null)
            ExerciseAvatar.fromDefinition(exercise, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exercise?.name ?? sets.first.exercise,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    for (final set in sets)
                      Text(
                        formatCompactSet(set),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (efforts.isNotEmpty)
                  Text(
                    'RPE $efforts',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.darkMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
