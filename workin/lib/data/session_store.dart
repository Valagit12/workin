import 'package:hive/hive.dart';

import '../models/workout_hive_adapters.dart';
import '../models/workout_result.dart';
import 'exercise_stats_store.dart';

const workoutResultsBoxName = 'workout_results';

int _sessionIdCounter = 0;

String newSessionId() {
  _sessionIdCounter++;
  return 's_${DateTime.now().microsecondsSinceEpoch}_$_sessionIdCounter';
}

Box<WorkoutResult> workoutResultsBox() {
  return Hive.box<WorkoutResult>(workoutResultsBoxName);
}

int sessionSortOrder(MapEntry<dynamic, WorkoutResult> entry) {
  final performedAt = entry.value.performedAt;
  if (performedAt != null) return performedAt.microsecondsSinceEpoch;
  final key = entry.key;
  return key is int ? key : 0;
}

List<MapEntry<dynamic, WorkoutResult>> sessionsSortedNewestFirst() {
  final entries = workoutResultsBox().toMap().entries.toList()
    ..sort((a, b) => sessionSortOrder(b).compareTo(sessionSortOrder(a)));
  return entries;
}

List<MapEntry<dynamic, WorkoutResult>> sessionsForWorkout(String workoutId) {
  final entries =
      workoutResultsBox()
          .toMap()
          .entries
          .where((entry) => entry.value.workoutId == workoutId)
          .toList()
        ..sort((a, b) => sessionSortOrder(b).compareTo(sessionSortOrder(a)));
  return entries;
}

WorkoutResult? latestSessionForWorkout(String workoutId) {
  final list = sessionsForWorkout(workoutId);
  return list.isEmpty ? null : list.first.value;
}

Future<WorkoutSessionResult> saveWorkoutSession({
  String? sessionId,
  String? workoutId,
  required String name,
  required List<WorkoutObject> entries,
  DateTime? performedAt,
  List<String> exerciseIds = const [],
  List<int> supersetGroups = const [],
}) async {
  final result = WorkoutSessionResult(
    id: (sessionId != null && sessionId.isNotEmpty)
        ? sessionId
        : newSessionId(),
    workoutId: (workoutId != null && workoutId.isNotEmpty) ? workoutId : null,
    name: name,
    workout: List<WorkoutObject>.of(entries),
    performedAt: performedAt ?? DateTime.now(),
    exerciseIds: List<String>.of(exerciseIds),
    supersetGroups: List<int>.of(supersetGroups),
  );

  await workoutResultsBox().add(result);
  await recordWorkoutResultExerciseStats(result);
  return result;
}

Future<void> deleteWorkoutSession(dynamic boxKey) async {
  await workoutResultsBox().delete(boxKey);
  await rebuildExerciseStatsFromHistory();
}

/// Upgrades any pre-redesign [WorkoutResult] records:
/// - Records decoded from `7110417` positional ExerciseSet/Rest bytes are
///   re-saved in the current field-map format.
/// - Records whose field 0 stored the workout template ID receive their own
///   unique session ID while preserving `workoutId`.
Future<void> migrateLegacySessions() async {
  if (!Hive.isBoxOpen(workoutResultsBoxName)) return;

  final box = workoutResultsBox();
  final rewriteAll =
      ExerciseSetAdapter.readLegacyRecord || RestAdapter.readLegacyRecord;
  final seenSessionIds = <String>{};

  var rewroteAny = false;
  for (final entry in box.toMap().entries) {
    final result = entry.value;
    var needsSave = rewriteAll || !result.hasOwnSessionId;

    if (!result.hasOwnSessionId ||
        result.id.isEmpty ||
        !seenSessionIds.add(result.id)) {
      var candidate = result.id.isNotEmpty && !seenSessionIds.contains(result.id)
          ? result.id
          : newSessionId();
      while (!seenSessionIds.add(candidate)) {
        candidate = newSessionId();
      }
      result.id = candidate;
      result.hasOwnSessionId = true;
      needsSave = true;
    }

    if (needsSave) {
      await box.put(entry.key, result);
      rewroteAny = true;
    }
  }

  if (rewroteAny) {
    await box.compact();
  }

  ExerciseSetAdapter.readLegacyRecord = false;
  RestAdapter.readLegacyRecord = false;
}
