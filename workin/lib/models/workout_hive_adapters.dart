import 'package:hive/hive.dart';
import 'workout_result.dart';

// Hive typeId registry (must be unique app-wide):
//   0 Workout            1 WorkoutResult     2 ExerciseSet
//   3 Rest               4 WorkoutBlock      5 ExerciseDefinition
//   6 ExerciseLog        7 TrainingProgram   8 ProgramDay
//   9 ExerciseStats     10 ActiveWorkout
//
// ExerciseSetAdapter (typeId 2) and RestAdapter (typeId 3) read BOTH:
//   - the field-map format written by current builds, and
//   - the positional format written by commit 7110417 (raw doubles/string for
//     ExerciseSet, raw 8-byte int for Rest).
// Peeked headers distinguish the two formats unambiguously, and startup
// migration re-saves any legacy records into the current field-map format.

class ExerciseSetAdapter extends TypeAdapter<ExerciseSet> {
  @override
  final int typeId = 2;

  /// Set to true whenever a legacy 7110417 positional ExerciseSet is decoded so
  /// startup migration can re-save affected boxes into the field-map format.
  static bool readLegacyRecord = false;

  static bool _isFieldMapHeader(BinaryReader reader) {
    if (reader.availableBytes < 12) return false;
    final header = reader.peekBytes(12);
    final numFields = header[0];
    if (numFields < 1 || numFields > 32) return false;
    // Field 0 is always the String discriminator (Hive FrameValueType.stringT == 4).
    if (header[1] != 0 || header[2] != 4) return false;
    final strLen =
        header[3] | (header[4] << 8) | (header[5] << 16) | (header[6] << 24);
    if (strLen == 5 &&
        header[7] == 0x74 && // 't'
        header[8] == 0x69 && // 'i'
        header[9] == 0x6d && // 'm'
        header[10] == 0x65 && // 'e'
        header[11] == 0x64) {
      return true;
    }
    if (strLen == 8 && reader.availableBytes >= 15) {
      final full = reader.peekBytes(15);
      return full[7] == 0x73 && // 's'
          full[8] == 0x74 && // 't'
          full[9] == 0x72 && // 'r'
          full[10] == 0x65 && // 'e'
          full[11] == 0x6e && // 'n'
          full[12] == 0x67 && // 'g'
          full[13] == 0x74 && // 't'
          full[14] == 0x68; // 'h'
    }
    return false;
  }

  @override
  ExerciseSet read(BinaryReader reader) {
    if (!_isFieldMapHeader(reader)) {
      readLegacyRecord = true;
      final reps = reader.readDouble();
      final weight = reader.readDouble();
      final exercise = reader.readString();
      final rpe = reader.readDouble();
      return StrengthExerciseSet(
        reps: reps,
        weight: weight,
        exercise: exercise,
        rpe: rpe,
      );
    }

    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    final setType = exerciseSetTypeFromStorage(fields[0]);
    final exercise = fields[1] as String? ?? '';
    final exerciseId = fields[2] as String? ?? '';
    final rpe = (fields[3] as num?)?.toDouble() ?? 0;

    return switch (setType) {
      ExerciseSetType.strength => StrengthExerciseSet(
        exercise: exercise,
        exerciseId: exerciseId,
        rpe: rpe,
        reps: (fields[4] as num?)?.toDouble() ?? 0,
        weight: (fields[5] as num?)?.toDouble() ?? 0,
      ),
      ExerciseSetType.timed => TimedExerciseSet(
        exercise: exercise,
        exerciseId: exerciseId,
        rpe: rpe,
        duration: Duration(seconds: (fields[6] as num?)?.toInt() ?? 0),
        distance: (fields[7] as num?)?.toDouble() ?? 0,
      ),
    };
  }

  @override
  void write(BinaryWriter writer, ExerciseSet obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.setType.storageValue)
      ..writeByte(1)
      ..write(obj.exercise)
      ..writeByte(2)
      ..write(obj.exerciseId)
      ..writeByte(3)
      ..write(obj.rpe)
      ..writeByte(4)
      ..write(obj is StrengthExerciseSet ? obj.reps : 0.0)
      ..writeByte(5)
      ..write(obj is StrengthExerciseSet ? obj.weight : 0.0)
      ..writeByte(6)
      ..write(obj is TimedExerciseSet ? obj.duration.inSeconds : 0)
      ..writeByte(7)
      ..write(obj is TimedExerciseSet ? obj.distance : 0.0);
  }
}

class RestAdapter extends TypeAdapter<Rest> {
  @override
  final int typeId = 3;

  /// Set to true whenever a legacy 7110417 raw-int Rest is decoded.
  static bool readLegacyRecord = false;

  static bool _isFieldMapHeader(BinaryReader reader) {
    if (reader.availableBytes < 12) return false;
    final header = reader.peekBytes(12);
    return header[0] == 2 &&
        header[1] == 0 &&
        header[2] == 4 && // FrameValueType.stringT
        header[3] == 5 &&
        header[4] == 0 &&
        header[5] == 0 &&
        header[6] == 0 &&
        header[7] == 0x74 && // 't'
        header[8] == 0x69 && // 'i'
        header[9] == 0x6d && // 'm'
        header[10] == 0x65 && // 'e'
        header[11] == 0x64; // 'd'
  }

  @override
  Rest read(BinaryReader reader) {
    if (!_isFieldMapHeader(reader)) {
      readLegacyRecord = true;
      final seconds = reader.readInt();
      return TimedRest(duration: Duration(seconds: seconds));
    }

    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    final restType = restTypeFromStorage(fields[0]);
    final seconds = (fields[1] as num?)?.toInt() ?? 0;

    return switch (restType) {
      RestType.timed => TimedRest(duration: Duration(seconds: seconds)),
    };
  }

  @override
  void write(BinaryWriter writer, Rest obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.restType.storageValue)
      ..writeByte(1)
      ..write(obj.duration.inSeconds);
  }
}

class WorkoutBlockAdapter extends TypeAdapter<WorkoutBlock> {
  @override
  final int typeId = 4;

  @override
  WorkoutBlock read(BinaryReader reader) {
    final list = reader.readList().cast<WorkoutObject>();
    return StrengthWorkoutBlock(setsAndReps: list);
  }

  @override
  void write(BinaryWriter writer, WorkoutBlock obj) {
    writer.writeList(obj.setsAndReps);
  }
}
