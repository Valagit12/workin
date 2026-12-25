import 'package:hive/hive.dart';

import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import 'active_workout_store.dart';
import 'exercise_catalog.dart';
import 'exercise_store.dart';
import 'session_store.dart';
import 'workout_logging.dart';

/// Default programmed `(sets, repsOrSeconds)` when adding [exercise] to a
/// workout template.
({int sets, int reps}) defaultTargetForExercise(ExerciseDefinition? exercise) {
  if (exercise?.isCardio ?? false) return (sets: 1, reps: 20 * 60);
  if (exercise?.isTimed ?? false) return (sets: 3, reps: 30);
  return (sets: 3, reps: 8);
}

/// The saved workout with [id], or `null` for a live workout or a deleted one.
Workout? savedWorkout(String? id) =>
    id == null ? null : Hive.box<Workout>('workouts').get(id);

Future<void> addToSavedWorkout(
  Workout workout,
  ExerciseDefinition exercise,
) async {
  if (workout.exerciseIds.contains(exercise.id)) return;
  final groups = workout.normalizedSupersetGroups();
  final sets = workout.normalizedTargetSets();
  final reps = workout.normalizedTargetReps();
  final target = defaultTargetForExercise(exercise);
  workout.exercises = [...workout.exercises, exercise.name];
  workout.exerciseIds = [...workout.exerciseIds, exercise.id];
  workout.supersetGroups = [...groups, 0];
  workout.targetSets = [...sets, target.sets];
  workout.targetReps = [...reps, target.reps];
  await workout.save();
}

Future<void> substituteInSavedWorkout(
  Workout workout,
  ExerciseDefinition current,
  ExerciseDefinition replacement,
) async {
  final index = workout.exerciseIds.indexOf(current.id);
  if (index < 0 || workout.exerciseIds.contains(replacement.id)) return;
  workout.exercises = List.of(workout.exercises)..[index] = replacement.name;
  workout.exerciseIds = List.of(workout.exerciseIds)..[index] = replacement.id;
  await workout.save();
}

/// Moves the open workout into the history. With [keepAsWorkout], its logged
/// exercises are also saved as a workout that can be repeated.
Future<void> finishActiveWorkout(
  ActiveWorkout active, {
  required String name,
  bool keepAsWorkout = false,
}) async {
  final logged = loggedExercises(active);
  final now = DateTime.now();
  final trimmed = name.trim();
  final resolvedName = (trimmed.isEmpty || trimmed == 'Live workout')
      ? formatCalendarDate(now)
      : trimmed;
  var workoutId = active.workoutId;
  if (keepAsWorkout) {
    workoutId = 'w_${DateTime.now().microsecondsSinceEpoch}';
    final targetSets = <int>[];
    final targetReps = <int>[];
    for (final id in logged.ids) {
      final exSets = setsLoggedFor(active, id);
      targetSets.add(exSets.length);
      final first = exSets.firstOrNull;
      if (first is StrengthExerciseSet) {
        targetReps.add(first.reps.round());
      } else if (first is TimedExerciseSet) {
        targetReps.add(first.duration.inSeconds);
      } else {
        targetReps.add(0);
      }
    }
    await Hive.box<Workout>('workouts').put(
      workoutId,
      WorkoutTemplate(
        id: workoutId,
        name: resolvedName,
        exercises: [
          for (final id in logged.ids)
            exerciseDefinitionsBox().get(id)?.name ?? id,
        ],
        exerciseIds: logged.ids,
        supersetGroups: logged.groups,
        targetSets: targetSets,
        targetReps: targetReps,
      ),
    );
  }
  await saveWorkoutSession(
    sessionId: active.sessionId,
    workoutId: workoutId,
    name: resolvedName,
    entries: active.entries,
    performedAt: now,
    exerciseIds: logged.ids,
    supersetGroups: logged.groups,
  );
  await clearActiveWorkout();
}
