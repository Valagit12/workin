import 'package:hive/hive.dart';

enum WorkoutResultType { workoutSession }

extension WorkoutResultTypeLabel on WorkoutResultType {
  String get storageValue {
    return switch (this) {
      WorkoutResultType.workoutSession => 'workout_session',
    };
  }

  String get label {
    return switch (this) {
      WorkoutResultType.workoutSession => 'Workout',
    };
  }
}

WorkoutResultType workoutResultTypeFromStorage(Object? value) {
  return switch (value) {
    _ => WorkoutResultType.workoutSession,
  };
}

enum WorkoutObjectType { strengthSet, timedRest }

extension WorkoutObjectTypeLabel on WorkoutObjectType {
  String get storageValue {
    return switch (this) {
      WorkoutObjectType.strengthSet => 'strength_set',
      WorkoutObjectType.timedRest => 'timed_rest',
    };
  }

  String get label {
    return switch (this) {
      WorkoutObjectType.strengthSet => 'Strength set',
      WorkoutObjectType.timedRest => 'Rest',
    };
  }
}

/// Formats a stored double for display, dropping the trailing `.0` on whole
/// numbers. Shared so every set type renders numbers consistently.
String formatWorkoutNumber(double value) {
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
}

abstract class WorkoutObject {
  const WorkoutObject({required this.objectType});

  final WorkoutObjectType objectType;

  String get label;
}

// --- Exercise sets -----------------------------------------------------------
//
// To add a new kind of set:
//   1. Add a value to [ExerciseSetType] (+ storageValue / fromStorage).
//   2. Add a leaf class extending [ExerciseSet] that overrides headline,
//      label, copyWith and (if it carries load) bestWeightMetric.
//   3. Add a `switch` arm + the leaf's fields to ExerciseSetAdapter.
// No new Hive typeId is needed; the discriminator selects the leaf.

enum ExerciseSetType { strength, timed }

extension ExerciseSetTypeStorage on ExerciseSetType {
  String get storageValue {
    return switch (this) {
      ExerciseSetType.strength => 'strength',
      ExerciseSetType.timed => 'timed',
    };
  }
}

ExerciseSetType exerciseSetTypeFromStorage(Object? value) {
  return switch (value) {
    'timed' => ExerciseSetType.timed,
    _ => ExerciseSetType.strength,
  };
}

abstract class ExerciseSet extends WorkoutObject {
  const ExerciseSet({
    required this.exercise,
    required this.rpe,
    required this.setType,
    this.exerciseId = '',
  }) : super(objectType: WorkoutObjectType.strengthSet);

  /// Display name of the exercise this set belongs to.
  final String exercise;

  /// Stable catalog id, when known. Sets reference exercises by id so renames
  /// don't orphan history; empty when the set predates id tracking.
  final String exerciseId;

  final double rpe;

  final ExerciseSetType setType;

  /// Contribution to "best weight" stats. 0 for sets that carry no load.
  double get bestWeightMetric => 0;

  /// Primary one-line description, e.g. "8 reps at 60" or "30 sec".
  String get headline;

  /// Secondary effort line, e.g. "RPE 7"; empty to hide.
  String get effortLabel => rpe > 0 ? 'RPE ${formatWorkoutNumber(rpe)}' : '';

  /// Returns a copy with overridden common fields, preserving the leaf type.
  ExerciseSet copyWith({String? exercise, String? exerciseId, double? rpe});
}

class StrengthExerciseSet extends ExerciseSet {
  const StrengthExerciseSet({
    required this.reps,
    required this.weight,
    required super.exercise,
    required super.rpe,
    super.exerciseId,
  }) : super(setType: ExerciseSetType.strength);

  final double reps;
  final double weight;

  @override
  double get bestWeightMetric => weight;

  @override
  String get headline =>
      '${formatWorkoutNumber(reps)} reps at ${formatWorkoutNumber(weight)}';

  @override
  String get label => '$exercise: @$weight for $reps reps at RPE $rpe';

  @override
  StrengthExerciseSet copyWith({
    String? exercise,
    String? exerciseId,
    double? rpe,
    double? reps,
    double? weight,
  }) {
    return StrengthExerciseSet(
      reps: reps ?? this.reps,
      weight: weight ?? this.weight,
      exercise: exercise ?? this.exercise,
      exerciseId: exerciseId ?? this.exerciseId,
      rpe: rpe ?? this.rpe,
    );
  }
}

/// A set measured by time under tension (planks, carries, holds) or cardio
/// duration (with optional distance).
class TimedExerciseSet extends ExerciseSet {
  const TimedExerciseSet({
    required this.duration,
    required super.exercise,
    required super.rpe,
    super.exerciseId,
    this.distance = 0,
  }) : super(setType: ExerciseSetType.timed);

  final Duration duration;
  final double distance;

  int get seconds => duration.inSeconds;

  String get durationLabel {
    final minutes = duration.inMinutes;
    final secs = duration.inSeconds.remainder(60);
    if (minutes > 0 && secs > 0) return '$minutes min $secs sec';
    if (minutes > 0) return '$minutes min';
    return '$secs sec';
  }

  @override
  String get headline {
    if (duration > Duration.zero && distance > 0) {
      return '$durationLabel · ${formatWorkoutNumber(distance)}';
    }
    if (duration <= Duration.zero && distance > 0) {
      return formatWorkoutNumber(distance);
    }
    return durationLabel;
  }

  @override
  String get label =>
      '$exercise: $headline${rpe > 0 ? ' at RPE ${formatWorkoutNumber(rpe)}' : ''}';

  @override
  TimedExerciseSet copyWith({
    String? exercise,
    String? exerciseId,
    double? rpe,
    Duration? duration,
    double? distance,
  }) {
    return TimedExerciseSet(
      duration: duration ?? this.duration,
      distance: distance ?? this.distance,
      exercise: exercise ?? this.exercise,
      exerciseId: exerciseId ?? this.exerciseId,
      rpe: rpe ?? this.rpe,
    );
  }
}

// --- Rest intervals ----------------------------------------------------------
// Same discriminator pattern as sets; add a [RestType] value + leaf + adapter
// arm to introduce a new kind of rest.

enum RestType { timed }

extension RestTypeStorage on RestType {
  String get storageValue {
    return switch (this) {
      RestType.timed => 'timed',
    };
  }
}

RestType restTypeFromStorage(Object? value) {
  return switch (value) {
    _ => RestType.timed,
  };
}

abstract class Rest extends WorkoutObject {
  const Rest({required this.duration, this.restType = RestType.timed})
    : super(objectType: WorkoutObjectType.timedRest);

  final Duration duration;
  final RestType restType;

  int getMinutes() => duration.inMinutes;

  int getSeconds() => duration.inSeconds;

  @override
  String get label {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60);
    if (minutes > 0 && seconds > 0) {
      return '$minutes min $seconds sec of rest';
    }
    if (minutes > 0) {
      return '$minutes min of rest';
    }
    return '$seconds sec of rest';
  }
}

class TimedRest extends Rest {
  const TimedRest({required super.duration}) : super(restType: RestType.timed);
}

/// One exercise's sets from [entries], with the rests taken between them.
///
/// Rests carry no exercise of their own, so a rest counts when the set right
/// after it belongs to this exercise or to its superset partner.
List<WorkoutObject> exerciseTimeline(
  List<WorkoutObject> entries, {
  required bool Function(ExerciseSet set) isExercise,
  bool Function(ExerciseSet set)? isPartner,
}) {
  final timeline = <WorkoutObject>[];
  Rest? rest;
  Rest? restBeforeNextSet;
  for (final entry in entries) {
    if (entry is Rest) {
      rest = entry;
    } else if (entry is ExerciseSet) {
      final mine = isExercise(entry);
      if (rest != null && (mine || (isPartner?.call(entry) ?? false))) {
        restBeforeNextSet = rest;
      }
      rest = null;
      if (!mine) continue;
      if (timeline.isNotEmpty && restBeforeNextSet != null) {
        timeline.add(restBeforeNextSet);
      }
      restBeforeNextSet = null;
      timeline.add(entry);
    }
  }
  return timeline;
}

abstract class WorkoutBlock {
  const WorkoutBlock({required this.setsAndReps});

  final List<WorkoutObject> setsAndReps;

  Duration get totalRest => setsAndReps.whereType<Rest>().fold(
    Duration.zero,
    (sum, r) => sum + r.duration,
  );

  int get totalSets => setsAndReps.whereType<ExerciseSet>().length;
}

class StrengthWorkoutBlock extends WorkoutBlock {
  const StrengthWorkoutBlock({required super.setsAndReps});
}

abstract class WorkoutResult extends HiveObject {
  /// Unique identifier for this logged session.
  /// (On pre-redesign records, field 0 stored the workout template ID; those
  /// are migrated on read/startup so [id] is unique and [workoutId] holds the
  /// optional template link.)
  String id;

  String name;

  List<WorkoutObject> workout;

  WorkoutResultType resultType;

  DateTime? performedAt;

  /// Optional link to the saved [Workout] template this session came from.
  /// Null for live workouts with no template.
  String? workoutId;

  /// False only when deserialized from a legacy record where field 0 held the
  /// template ID rather than a unique session ID.
  bool hasOwnSessionId;

  /// The logged exercises in workout order, with their superset grouping
  /// (parallel lists, same rules as [Workout.supersetGroups]). Both are empty on
  /// sessions saved before pairs were recorded.
  List<String> exerciseIds;
  List<int> supersetGroups;

  WorkoutResult({
    required this.id,
    required this.name,
    required this.workout,
    required this.resultType,
    this.performedAt,
    this.workoutId,
    this.hasOwnSessionId = true,
    List<String>? exerciseIds,
    List<int>? supersetGroups,
  }) : exerciseIds = exerciseIds ?? [],
       supersetGroups = supersetGroups ?? [];

  String get typeLabel => resultType.label;
}

class WorkoutSessionResult extends WorkoutResult {
  WorkoutSessionResult({
    required super.id,
    required super.name,
    required super.workout,
    super.performedAt,
    super.workoutId,
    super.hasOwnSessionId = true,
    super.exerciseIds,
    super.supersetGroups,
  }) : super(resultType: WorkoutResultType.workoutSession);
}

class WorkoutResultAdapter extends TypeAdapter<WorkoutResult> {
  @override
  final int typeId = 1;

  @override
  WorkoutResult read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final resultType = workoutResultTypeFromStorage(fields[3]);
    final performedAtRaw = fields[4];
    final performedAt = performedAtRaw is DateTime
        ? performedAtRaw
        : performedAtRaw is String
        ? DateTime.tryParse(performedAtRaw)
        : performedAtRaw == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(performedAtRaw as int);

    final rawId = fields[0] as String? ?? '';
    final hasOwnSessionId = fields.containsKey(6)
        ? (fields[6] as bool? ?? false)
        : fields.containsKey(5);
    final String? workoutId;
    final String sessionId;

    if (hasOwnSessionId) {
      sessionId = rawId;
      final rawWorkoutId = fields[5] as String?;
      workoutId = (rawWorkoutId == null || rawWorkoutId.isEmpty)
          ? null
          : rawWorkoutId;
    } else {
      // Legacy record: field 0 held the workout template ID.
      workoutId = rawId.isEmpty ? null : rawId;
      sessionId =
          'legacy_${rawId}_${performedAt?.microsecondsSinceEpoch ?? 0}';
    }

    return switch (resultType) {
      WorkoutResultType.workoutSession => WorkoutSessionResult(
        id: sessionId,
        name: fields[1] as String? ?? '',
        workout: (fields[2] as List? ?? const []).cast<WorkoutObject>(),
        performedAt: performedAt,
        workoutId: workoutId,
        hasOwnSessionId: hasOwnSessionId,
        exerciseIds: (fields[7] as List? ?? const []).cast<String>(),
        supersetGroups: (fields[8] as List? ?? const []).cast<int>(),
      ),
    };
  }

  @override
  void write(BinaryWriter writer, WorkoutResult obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.workout)
      ..writeByte(3)
      ..write(obj.resultType.storageValue)
      ..writeByte(4)
      ..write(obj.performedAt?.millisecondsSinceEpoch)
      ..writeByte(5)
      ..write(obj.workoutId)
      ..writeByte(6)
      ..write(obj.hasOwnSessionId)
      ..writeByte(7)
      ..write(obj.exerciseIds)
      ..writeByte(8)
      ..write(obj.supersetGroups);
  }
}
