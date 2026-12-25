import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/active_workout_store.dart';
import '../data/session_store.dart';
import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../screens/live_workout_screen.dart';
import 'workout_logging.dart';

/// Opens or resumes the single active workout.
/// - Starting a live workout (`template == null`) starts empty (or with [initialExercise]).
/// - Starting a saved [template] opens it in the same [LiveWorkoutScreen].
/// - If another workout is already open, prompts to resume it or discard & replace.
Future<void> launchWorkout(
  BuildContext context, {
  Workout? template,
  ExerciseDefinition? initialExercise,
}) async {
  final existing = currentActiveWorkout();

  if (existing != null) {
    // Same template already open -> resume directly.
    if (template != null && existing.workoutId == template.id) {
      await _pushLiveScreen(context);
      return;
    }

    // Adding/jumping to an exercise from ExerciseDetailScreen.
    if (initialExercise != null && template == null) {
      if (!existing.exerciseIds.contains(initialExercise.id)) {
        addExercise(existing, initialExercise.id);
        await saveActiveWorkout(existing);
      }
      if (!context.mounted) return;
      await _pushLiveScreen(context, initialExerciseId: initialExercise.id);
      return;
    }

    // Different workout already open -> prompt to resume or replace.
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${existing.name} is still open',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Finish or discard it before you start another workout.',
                  style: TextStyle(color: AppColors.darkMuted),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop('resume'),
                  child: Text('Go to ${existing.name}'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop('replace'),
                  child: Text(
                    'Discard it and start ${template != null ? template.name : 'a new one'}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!context.mounted || action == null) return;
    if (action == 'resume') {
      await _pushLiveScreen(context);
      return;
    }
    await clearActiveWorkout();
  }

  final exerciseIds = template != null
      ? List<String>.of(template.exerciseIds)
      : initialExercise != null
      ? <String>[initialExercise.id]
      : <String>[];
  final supersetGroups = template != null
      ? template.normalizedSupersetGroups()
      : List<int>.filled(exerciseIds.length, 0);

  final active = ActiveWorkout(
    sessionId: newSessionId(),
    workoutId: template?.id,
    name: template?.name ?? 'Live workout',
    exerciseIds: exerciseIds,
    supersetGroups: supersetGroups,
    entries: [],
    startedAt: DateTime.now(),
  );
  await saveActiveWorkout(active);

  if (!context.mounted) return;
  await _pushLiveScreen(context, initialExerciseId: initialExercise?.id);
}

Future<void> resumeActiveWorkout(BuildContext context) async {
  if (currentActiveWorkout() == null) return;
  await _pushLiveScreen(context);
}

Future<void> _pushLiveScreen(
  BuildContext context, {
  String? initialExerciseId,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LiveWorkoutScreen(initialExerciseId: initialExerciseId),
    ),
  );
}
