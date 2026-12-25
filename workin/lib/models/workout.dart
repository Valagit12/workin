import 'package:hive/hive.dart';

enum WorkoutTemplateType { routine }

extension WorkoutTemplateTypeLabel on WorkoutTemplateType {
  String get storageValue {
    return switch (this) {
      WorkoutTemplateType.routine => 'routine',
    };
  }

  String get label {
    return switch (this) {
      WorkoutTemplateType.routine => 'Routine',
    };
  }
}

WorkoutTemplateType workoutTemplateTypeFromStorage(Object? value) {
  return switch (value) {
    _ => WorkoutTemplateType.routine,
  };
}

abstract class Workout extends HiveObject {
  String id;

  String name;

  List<String> exercises;

  List<String> exerciseIds;

  WorkoutTemplateType templateType;

  /// Superset grouping, parallel to [exercises]: one entry per exercise. 0 means
  /// the exercise is on its own; two adjacent exercises sharing the same
  /// non-zero id form a superset pair. Defaults to empty for workouts saved
  /// before supersets existed — callers normalize with [normalizedSupersetGroups].
  List<int> supersetGroups;

  /// Programmed target set count per exercise, parallel to [exerciseIds].
  /// 0 means no target set count has been programmed.
  List<int> targetSets;

  /// Programmed target reps (or duration in seconds for timed/cardio exercises)
  /// per exercise, parallel to [exerciseIds]. 0 means unset.
  List<int> targetReps;

  Workout({
    required this.id,
    required this.name,
    required this.exercises,
    required this.templateType,
    List<String>? exerciseIds,
    List<int>? supersetGroups,
    List<int>? targetSets,
    List<int>? targetReps,
  }) : exerciseIds = exerciseIds ?? [],
       supersetGroups = supersetGroups ?? [],
       targetSets = targetSets ?? [],
       targetReps = targetReps ?? [];

  String get typeLabel => templateType.label;

  /// [supersetGroups] padded/truncated to [exercises] length and cleaned so only
  /// valid pairs (exactly two adjacent members) survive.
  List<int> normalizedSupersetGroups() =>
      normalizeSupersetGroups(supersetGroups, exercises.length);

  /// [targetSets] padded/truncated to the exercise list length (values >= 0).
  List<int> normalizedTargetSets() {
    final len = exerciseIds.isNotEmpty ? exerciseIds.length : exercises.length;
    return List<int>.generate(
      len,
      (i) => i < targetSets.length && targetSets[i] > 0 ? targetSets[i] : 0,
    );
  }

  /// [targetReps] padded/truncated to the exercise list length (values >= 0).
  List<int> normalizedTargetReps() {
    final len = exerciseIds.isNotEmpty ? exerciseIds.length : exercises.length;
    return List<int>.generate(
      len,
      (i) => i < targetReps.length && targetReps[i] > 0 ? targetReps[i] : 0,
    );
  }

  int targetSetsFor(String exerciseId) {
    final idx = exerciseIds.indexOf(exerciseId);
    if (idx < 0 || idx >= targetSets.length) return 0;
    return targetSets[idx] > 0 ? targetSets[idx] : 0;
  }

  int targetRepsFor(String exerciseId) {
    final idx = exerciseIds.indexOf(exerciseId);
    if (idx < 0 || idx >= targetReps.length) return 0;
    return targetReps[idx] > 0 ? targetReps[idx] : 0;
  }

  int get totalTargetSets =>
      normalizedTargetSets().fold<int>(0, (sum, s) => sum + s);
}

/// Formats an exercise's programmed target (e.g. `3×8`, `3×30s`, `20m`).
String formatExerciseTarget({
  required int sets,
  required int reps,
  bool isTimed = false,
  bool isCardio = false,
}) {
  if (sets <= 0) return '';
  if (isCardio) {
    if (reps <= 0) return '$sets×';
    final mins = (reps / 60).round().clamp(1, 999);
    return sets == 1 ? '${mins}m' : '$sets×${mins}m';
  }
  if (isTimed) {
    if (reps <= 0) return '$sets sets';
    if (reps < 60) return '$sets×${reps}s';
    final m = reps ~/ 60;
    final s = (reps % 60).toString().padLeft(2, '0');
    return '$sets×$m:$s';
  }
  if (reps <= 0) return '$sets sets';
  return '$sets×$reps';
}

/// Returns a copy of [raw] resized to [length] where only valid superset pairs
/// remain. A valid pair is a group id that appears exactly twice, on adjacent
/// indices. Anything else (orphaned, tripled, or split by a reorder) is reset to
/// 0, so downstream code can treat "two adjacent equal non-zero ids" as the only
/// grouping it must handle.
List<int> normalizeSupersetGroups(List<int> raw, int length) {
  final groups = List<int>.filled(length, 0);
  for (var i = 0; i < length && i < raw.length; i++) {
    groups[i] = raw[i];
  }

  final positions = <int, List<int>>{};
  for (var i = 0; i < length; i++) {
    if (groups[i] != 0) {
      positions.putIfAbsent(groups[i], () => []).add(i);
    }
  }

  for (final entry in positions.entries) {
    final indices = entry.value;
    final isValidPair = indices.length == 2 && indices[1] - indices[0] == 1;
    if (!isValidPair) {
      for (final index in indices) {
        groups[index] = 0;
      }
    }
  }

  return groups;
}

/// Splits a workout into the steps the user moves through: a superset pair is
/// one step of two exercises, everything else is a step of one.
List<List<String>> workoutPages(List<String> exerciseIds, List<int> groups) {
  final valid = normalizeSupersetGroups(groups, exerciseIds.length);
  final pages = <List<String>>[];
  for (var i = 0; i < exerciseIds.length; i++) {
    if (valid[i] != 0 && i + 1 < exerciseIds.length && valid[i + 1] == valid[i]) {
      pages.add([exerciseIds[i], exerciseIds[i + 1]]);
      i++;
    } else {
      pages.add([exerciseIds[i]]);
    }
  }
  return pages;
}

/// The other half of [exerciseId]'s superset, or `null` when it is on its own.
String? supersetPartnerOf(
  String exerciseId,
  List<String> exerciseIds,
  List<int> groups,
) {
  for (final page in workoutPages(exerciseIds, groups)) {
    if (page.length > 1 && page.contains(exerciseId)) {
      return page.firstWhere((id) => id != exerciseId);
    }
  }
  return null;
}

class WorkoutTemplate extends Workout {
  WorkoutTemplate({
    required super.id,
    required super.name,
    required super.exercises,
    super.exerciseIds,
    super.supersetGroups,
    super.targetSets,
    super.targetReps,
  }) : super(templateType: WorkoutTemplateType.routine);
}

class WorkoutAdapter extends TypeAdapter<Workout> {
  @override
  final int typeId = 0;

  @override
  Workout read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final templateType = workoutTemplateTypeFromStorage(fields[5]);

    return switch (templateType) {
      WorkoutTemplateType.routine => WorkoutTemplate(
        id: fields[0] as String,
        name: fields[1] as String,
        exercises: (fields[3] as List).cast<String>(),
        exerciseIds: (fields[4] as List? ?? const []).cast<String>(),
        supersetGroups: (fields[6] as List? ?? const []).cast<int>(),
        targetSets: (fields[7] as List? ?? const []).cast<int>(),
        targetReps: (fields[8] as List? ?? const []).cast<int>(),
      ),
    };
  }

  @override
  void write(BinaryWriter writer, Workout obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(3)
      ..write(obj.exercises)
      ..writeByte(4)
      ..write(obj.exerciseIds)
      ..writeByte(5)
      ..write(obj.templateType.storageValue)
      ..writeByte(6)
      ..write(obj.supersetGroups)
      ..writeByte(7)
      ..write(obj.targetSets)
      ..writeByte(8)
      ..write(obj.targetReps);
  }
}
