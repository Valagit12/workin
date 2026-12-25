import 'package:hive/hive.dart';

import '../models/exercise_definition.dart';
import '../models/exercise_log.dart';
import '../models/exercise_stats.dart';
import '../models/workout_result.dart';
import 'exercise_catalog.dart';

const exerciseStatsBoxName = 'exercise_stats';

Box<ExerciseStats> exerciseStatsBox() {
  return Hive.box<ExerciseStats>(exerciseStatsBoxName);
}

String exerciseStatsKeyForDefinition(ExerciseDefinition exercise) {
  return exerciseStatsKeyFor(exercise.id, exercise.name);
}

String exerciseStatsKeyFor(String exerciseId, String exerciseName) {
  final trimmedId = exerciseId.trim();
  if (trimmedId.isNotEmpty) return trimmedId;

  final exercise = findExerciseByName(exerciseName);
  if (exercise != null) return exercise.id;

  final normalized = normalizeExerciseName(exerciseName);
  if (normalized.isEmpty) return 'unknown_exercise';

  final slug = normalized
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  return 'name_$slug';
}

Future<void> seedExerciseStatsFromHistoryIfEmpty() async {
  if (!Hive.isBoxOpen(exerciseStatsBoxName)) return;
  if (exerciseStatsBox().isNotEmpty) return;

  await rebuildExerciseStatsFromHistory();
}

Future<void> rebuildExerciseStatsFromHistory() async {
  final statsBox = exerciseStatsBox();
  await statsBox.clear();

  if (Hive.isBoxOpen(exerciseLogsBoxName)) {
    for (final log in Hive.box<ExerciseLog>(exerciseLogsBoxName).values) {
      if (log is StrengthExerciseLog) {
        await recordStrengthExerciseSession(
          exerciseId: log.exerciseId,
          exerciseName: log.exerciseNameSnapshot,
          performedAt: log.performedAt,
          sets: log.sets.whereType<ExerciseSet>().toList(),
        );
      }
    }
  }

  if (Hive.isBoxOpen('workout_results')) {
    for (final result in Hive.box<WorkoutResult>('workout_results').values) {
      await recordWorkoutResultExerciseStats(result);
    }
  }
}

Future<void> recordStrengthExerciseSession({
  required String exerciseId,
  required String exerciseName,
  required DateTime performedAt,
  required List<ExerciseSet> sets,
}) async {
  if (sets.isEmpty) return;

  final key = exerciseStatsKeyFor(exerciseId, exerciseName);
  final box = exerciseStatsBox();
  final bestWeight = sets.fold<double>(
    0,
    (best, set) => set.bestWeightMetric > best ? set.bestWeightMetric : best,
  );
  final existing = box.get(key);

  if (existing == null) {
    await box.put(
      key,
      ExerciseStats(
        exerciseId: exerciseId,
        exerciseNameSnapshot: exerciseName,
        sessions: 1,
        sets: sets.length,
        bestWeight: bestWeight,
        lastPerformedAt: performedAt,
      ),
    );
    return;
  }

  existing.exerciseId = existing.exerciseId.trim().isEmpty
      ? exerciseId
      : existing.exerciseId;
  existing.exerciseNameSnapshot = exerciseName;
  existing.sessions += 1;
  existing.sets += sets.length;
  if (bestWeight > existing.bestWeight) {
    existing.bestWeight = bestWeight;
  }
  if (existing.lastPerformedAt == null ||
      performedAt.isAfter(existing.lastPerformedAt!)) {
    existing.lastPerformedAt = performedAt;
  }
  await existing.save();
}

Future<void> recordWorkoutResultExerciseStats(WorkoutResult result) async {
  final performedAt = result.performedAt ?? DateTime.now();
  final groupedSets = <String, _ExerciseSessionSets>{};

  for (final set in result.workout.whereType<ExerciseSet>()) {
    final key = exerciseStatsKeyFor(set.exerciseId, set.exercise);
    final group = groupedSets.putIfAbsent(
      key,
      () => _ExerciseSessionSets(
        exerciseId: set.exerciseId.trim().isNotEmpty
            ? set.exerciseId
            : findExerciseByName(set.exercise)?.id ?? '',
        exerciseName: set.exercise,
      ),
    );
    group.sets.add(set);
  }

  for (final group in groupedSets.values) {
    await recordStrengthExerciseSession(
      exerciseId: group.exerciseId,
      exerciseName: group.exerciseName,
      performedAt: performedAt,
      sets: group.sets,
    );
  }
}

class _ExerciseSessionSets {
  _ExerciseSessionSets({required this.exerciseId, required this.exerciseName});

  final String exerciseId;
  final String exerciseName;
  final List<ExerciseSet> sets = [];
}
