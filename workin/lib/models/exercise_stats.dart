import 'package:hive/hive.dart';

class ExerciseStats extends HiveObject {
  ExerciseStats({
    required this.exerciseId,
    required this.exerciseNameSnapshot,
    required this.sessions,
    required this.sets,
    required this.bestWeight,
    this.lastPerformedAt,
  });

  String exerciseId;
  String exerciseNameSnapshot;
  int sessions;
  int sets;
  double bestWeight;
  DateTime? lastPerformedAt;
}

class ExerciseStatsAdapter extends TypeAdapter<ExerciseStats> {
  @override
  final int typeId = 9;

  @override
  ExerciseStats read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final lastPerformedAt = fields[5];

    return ExerciseStats(
      exerciseId: fields[0] as String? ?? '',
      exerciseNameSnapshot: fields[1] as String? ?? '',
      sessions: fields[2] as int? ?? 0,
      sets: fields[3] as int? ?? 0,
      bestWeight: (fields[4] as num?)?.toDouble() ?? 0,
      lastPerformedAt: lastPerformedAt is DateTime
          ? lastPerformedAt
          : lastPerformedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastPerformedAt as int),
    );
  }

  @override
  void write(BinaryWriter writer, ExerciseStats obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.exerciseId)
      ..writeByte(1)
      ..write(obj.exerciseNameSnapshot)
      ..writeByte(2)
      ..write(obj.sessions)
      ..writeByte(3)
      ..write(obj.sets)
      ..writeByte(4)
      ..write(obj.bestWeight)
      ..writeByte(5)
      ..write(obj.lastPerformedAt?.millisecondsSinceEpoch);
  }
}
