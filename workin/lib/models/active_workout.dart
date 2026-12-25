import 'package:hive/hive.dart';

import 'workout.dart';
import 'workout_result.dart';

/// Persisted in-progress workout so an unfinished live or saved workout
/// survives closing the app. Only one may be open at a time.
class ActiveWorkout extends HiveObject {
  ActiveWorkout({
    required this.sessionId,
    this.workoutId,
    required this.name,
    required this.exerciseIds,
    List<int>? supersetGroups,
    List<WorkoutObject>? entries,
    Map<String, int>? restSeconds,
    required this.startedAt,
  }) : supersetGroups = supersetGroups ?? List<int>.filled(exerciseIds.length, 0),
       entries = entries ?? [],
       restSeconds = restSeconds ?? {};

  String sessionId;

  /// Optional saved [Workout] template ID; null for a live workout.
  String? workoutId;

  String name;

  /// Ordered exercise IDs in the workout.
  List<String> exerciseIds;

  /// Parallel to [exerciseIds]; normalized via [normalizeSupersetGroups].
  List<int> supersetGroups;

  /// Sets and rest intervals logged so far.
  List<WorkoutObject> entries;

  DateTime startedAt;

  /// Rest between sets chosen during this workout, by exercise ID. 0 means no
  /// rest. An exercise with no entry uses its rest from last time.
  Map<String, int> restSeconds;

  bool get isLive => workoutId == null || workoutId!.isEmpty;

  List<List<String>> get pages => workoutPages(exerciseIds, supersetGroups);

  List<int> normalizedSupersetGroups() =>
      normalizeSupersetGroups(supersetGroups, exerciseIds.length);
}

class ActiveWorkoutAdapter extends TypeAdapter<ActiveWorkout> {
  @override
  final int typeId = 10;

  @override
  ActiveWorkout read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final startedAtRaw = fields[6];
    final startedAt = startedAtRaw is DateTime
        ? startedAtRaw
        : DateTime.fromMillisecondsSinceEpoch(startedAtRaw as int? ?? 0);
    final rawWorkoutId = fields[1] as String?;

    return ActiveWorkout(
      sessionId: fields[0] as String? ?? '',
      workoutId: (rawWorkoutId == null || rawWorkoutId.isEmpty)
          ? null
          : rawWorkoutId,
      name: fields[2] as String? ?? 'Live workout',
      exerciseIds: (fields[3] as List? ?? const []).cast<String>(),
      supersetGroups: (fields[4] as List? ?? const []).cast<int>(),
      entries: (fields[5] as List? ?? const []).cast<WorkoutObject>(),
      startedAt: startedAt,
      restSeconds: (fields[7] as Map? ?? const {}).cast<String, int>(),
    );
  }

  @override
  void write(BinaryWriter writer, ActiveWorkout obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.sessionId)
      ..writeByte(1)
      ..write(obj.workoutId)
      ..writeByte(2)
      ..write(obj.name)
      ..writeByte(3)
      ..write(obj.exerciseIds)
      ..writeByte(4)
      ..write(obj.supersetGroups)
      ..writeByte(5)
      ..write(obj.entries)
      ..writeByte(6)
      ..write(obj.startedAt.millisecondsSinceEpoch)
      ..writeByte(7)
      ..write(obj.restSeconds);
  }
}
