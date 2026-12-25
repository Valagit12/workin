import 'package:hive/hive.dart';

import 'exercise_definition.dart';
import 'workout_result.dart';

abstract class ExerciseLog extends HiveObject {
  ExerciseLog({
    required this.id,
    required this.exerciseId,
    required this.exerciseNameSnapshot,
    required this.performedAt,
    required this.trackingType,
    this.notes = '',
  });

  String id;
  String exerciseId;
  String exerciseNameSnapshot;
  DateTime performedAt;
  ExerciseTrackingType trackingType;
  String notes;
}

class StrengthExerciseLog extends ExerciseLog {
  StrengthExerciseLog({
    required super.id,
    required super.exerciseId,
    required super.exerciseNameSnapshot,
    required super.performedAt,
    required this.sets,
    super.notes = '',
  }) : super(trackingType: ExerciseTrackingType.strength);

  /// Logged entries in order: [ExerciseSet]s and any [Rest] intervals between
  /// them. Stats and history read only the [ExerciseSet]s; rests are kept so the
  /// session's pacing is preserved.
  List<WorkoutObject> sets;
}

class CardioExerciseLog extends ExerciseLog {
  CardioExerciseLog({
    required super.id,
    required super.exerciseId,
    required super.exerciseNameSnapshot,
    required super.performedAt,
    required this.duration,
    required this.distance,
    super.notes = '',
  }) : super(trackingType: ExerciseTrackingType.cardio);

  Duration duration;
  double distance;
}

class ExerciseLogAdapter extends TypeAdapter<ExerciseLog> {
  @override
  final int typeId = 6;

  @override
  ExerciseLog read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    final performedAt = fields[3];
    final trackingType = exerciseTrackingTypeFromStorage(fields[6]);

    return switch (trackingType) {
      ExerciseTrackingType.strength => StrengthExerciseLog(
        id: fields[0] as String,
        exerciseId: fields[1] as String,
        exerciseNameSnapshot: fields[2] as String,
        performedAt: performedAt is DateTime
            ? performedAt
            : DateTime.fromMillisecondsSinceEpoch(performedAt as int? ?? 0),
        sets: (fields[4] as List? ?? const []).cast<WorkoutObject>(),
        notes: fields[5] as String? ?? '',
      ),
      ExerciseTrackingType.cardio => CardioExerciseLog(
        id: fields[0] as String,
        exerciseId: fields[1] as String,
        exerciseNameSnapshot: fields[2] as String,
        performedAt: performedAt is DateTime
            ? performedAt
            : DateTime.fromMillisecondsSinceEpoch(performedAt as int? ?? 0),
        duration: Duration(seconds: fields[7] as int? ?? 0),
        distance: (fields[8] as num?)?.toDouble() ?? 0,
        notes: fields[5] as String? ?? '',
      ),
    };
  }

  @override
  void write(BinaryWriter writer, ExerciseLog obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.exerciseId)
      ..writeByte(2)
      ..write(obj.exerciseNameSnapshot)
      ..writeByte(3)
      ..write(obj.performedAt.millisecondsSinceEpoch)
      ..writeByte(4)
      ..write(obj is StrengthExerciseLog ? obj.sets : const <WorkoutObject>[])
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.trackingType.storageValue)
      ..writeByte(7)
      ..write(obj is CardioExerciseLog ? obj.duration.inSeconds : 0)
      ..writeByte(8)
      ..write(obj is CardioExerciseLog ? obj.distance : 0.0);
  }
}
