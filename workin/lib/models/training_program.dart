import 'package:hive/hive.dart';

class ProgramDay {
  ProgramDay({required this.index, this.workoutId, this.focus = ''});

  int index;

  /// Linked saved [Workout] ID, or `null` for a rest day (unless [focus] holds
  /// unmapped legacy free text).
  String? workoutId;

  /// Preserves legacy free-text focus when it couldn't be matched to a saved
  /// workout name. Empty when [workoutId] is assigned or on a rest day.
  String focus;

  bool get isRest =>
      (workoutId == null || workoutId!.isEmpty) && focus.trim().isEmpty;

  bool get hasFocus => !isRest;
}

class TrainingProgram extends HiveObject {
  TrainingProgram({
    required this.id,
    required this.name,
    required this.days,
    required this.updatedAt,
    this.isMain = false,
  });

  String id;
  String name;
  List<ProgramDay> days;
  DateTime updatedAt;
  bool isMain;
}

class ProgramDayAdapter extends TypeAdapter<ProgramDay> {
  @override
  final int typeId = 8;

  @override
  ProgramDay read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    // Field 3 stores workoutId; fields 1/2 were legacy focus text.
    final rawWorkoutId = fields[3] as String?;
    final workoutId = (rawWorkoutId == null || rawWorkoutId.isEmpty)
        ? null
        : rawWorkoutId;
    final focus = fields[1] as String? ?? fields[2] as String? ?? '';

    return ProgramDay(
      index: fields[0] as int? ?? 0,
      workoutId: workoutId,
      focus: workoutId != null ? '' : focus,
    );
  }

  @override
  void write(BinaryWriter writer, ProgramDay obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.index)
      ..writeByte(1)
      ..write(obj.focus)
      ..writeByte(3)
      ..write(obj.workoutId);
  }
}

class TrainingProgramAdapter extends TypeAdapter<TrainingProgram> {
  @override
  final int typeId = 7;

  @override
  TrainingProgram read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final updatedAt = fields[3];

    return TrainingProgram(
      id: fields[0] as String? ?? 'default',
      name: fields[1] as String? ?? 'Two-week program',
      days: (fields[2] as List? ?? const []).cast<ProgramDay>(),
      updatedAt: updatedAt is DateTime
          ? updatedAt
          : DateTime.fromMillisecondsSinceEpoch(updatedAt as int? ?? 0),
      isMain: fields[4] as bool? ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, TrainingProgram obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.days)
      ..writeByte(3)
      ..write(obj.updatedAt.millisecondsSinceEpoch)
      ..writeByte(4)
      ..write(obj.isMain);
  }
}
