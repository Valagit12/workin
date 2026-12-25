import 'package:hive/hive.dart';

import '../models/exercise_definition.dart';
import '../models/exercise_taxonomy.dart';
import '../models/training_program.dart';
import '../models/workout.dart';
import 'exercise_catalog.dart';
import 'program_store.dart';

/// Secondary muscles receive half a working set per primary set (standard
/// fractional set counting).
const double secondaryMuscleWeight = 0.5;

/// Main strength training body areas shown in the Areas breakdown (in natural
/// upper-to-lower order; untrained areas still appear with 0 so gaps stand out).
const List<String> programVolumeAreas = [
  'Chest',
  'Back',
  'Shoulders',
  'Arms',
  'Legs',
  'Core',
];

const List<String> _shortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Which portion of the 2-week program schedule to summarize.
enum ProgramVolumeScope { average, week1, week2 }

extension ProgramVolumeScopeLabel on ProgramVolumeScope {
  String get shortLabel => switch (this) {
    ProgramVolumeScope.average => 'Avg',
    ProgramVolumeScope.week1 => 'Wk 1',
    ProgramVolumeScope.week2 => 'Wk 2',
  };
}

/// One exercise's weekly contribution to a muscle or body area, calculated
/// strictly from the workout's programmed target sets (no estimation).
class VolumeContribution {
  const VolumeContribution({
    required this.exerciseId,
    required this.exerciseName,
    required this.workoutId,
    required this.workoutName,
    required this.dayLabels,
    required this.setsPerWeek,
    required this.setsPerSession,
    required this.targetLabel,
    required this.isDirect,
  });

  final String exerciseId;
  final String exerciseName;
  final String workoutId;
  final String workoutName;

  /// Scheduled day labels (e.g. `['Mon']` or `['W1 Mon', 'W2 Thu']`).
  final List<String> dayLabels;

  /// Effective weekly set contribution (weighted by `1.0` or `0.5` and
  /// averaged over the active week span).
  final double setsPerWeek;

  /// Explicit programmed sets per session on this workout.
  final int setsPerSession;

  /// Formatted programmed prescription (e.g. `'4×6'`, `'3×12'`).
  final String targetLabel;

  /// `true` when this exercise trains the muscle/area as its primary target.
  final bool isDirect;
}

/// Weekly volume totals for a single muscle or body area.
class VolumeBucket {
  const VolumeBucket({
    required this.name,
    required this.directSets,
    required this.indirectSets,
    required this.contributions,
  });

  final String name;
  final double directSets;
  final double indirectSets;
  final List<VolumeContribution> contributions;

  double get totalSets => directSets + indirectSets;
}

/// Complete weekly volume report for a [TrainingProgram].
class ProgramVolumeReport {
  const ProgramVolumeReport({
    required this.effectiveScope,
    required this.week1Days,
    required this.week2Days,
    required this.weeksDiffer,
    required this.trainingDaysPerWeek,
    required this.totalWorkingSetsPerWeek,
    required this.cardioSessionsPerWeek,
    required this.untargetedExercises,
    required this.areas,
    required this.muscles,
    required this.muscleIntensities,
  });

  /// Scope actually represented (falls back to `week1` or `week2` when only one
  /// week is scheduled, so half-empty 2-week plans aren't artificially halved).
  final ProgramVolumeScope effectiveScope;

  final int week1Days;
  final int week2Days;

  /// `true` when both weeks have workouts and their schedules differ.
  final bool weeksDiffer;

  final double trainingDaysPerWeek;
  final double totalWorkingSetsPerWeek;
  final double cardioSessionsPerWeek;

  /// Count of distinct scheduled non-cardio exercises with no target sets yet.
  final int untargetedExercises;

  /// Body area buckets (sorted by total weekly sets descending, preserving
  /// [programVolumeAreas] order on ties; includes `'Full body'` if > 0).
  final List<VolumeBucket> areas;

  /// Per-muscle buckets for all canonical non-cardio muscles (sorted by total
  /// weekly sets descending).
  final List<VolumeBucket> muscles;

  /// Normalized `0.0..1.0` intensity map per anatomical muscle for the body map.
  final Map<String, double> muscleIntensities;

  bool get hasPlannedWorkouts => week1Days > 0 || week2Days > 0;

  bool get showWeekToggle => week1Days > 0 && week2Days > 0 && weeksDiffer;

  VolumeBucket? bucketForMuscle(String muscle) {
    for (final b in muscles) {
      if (b.name == muscle) return b;
    }
    return null;
  }

  VolumeBucket? bucketForArea(String area) {
    for (final b in areas) {
      if (b.name == area) return b;
    }
    return null;
  }
}

/// Formats a fractional set count cleanly (`6.0` → `'6'`, `7.5` → `'7.5'`).
String formatVolumeSets(double value) {
  final rounded = (value * 10).round() / 10;
  if ((rounded - rounded.roundToDouble()).abs() < 0.05) {
    return '${rounded.round()}';
  }
  return rounded.toStringAsFixed(1);
}

class _BucketAcc {
  double direct = 0;
  double indirect = 0;
  final Map<String, _ContribAcc> contributions = {};
}

class _ContribAcc {
  _ContribAcc({
    required this.exerciseId,
    required this.exerciseName,
    required this.workoutId,
    required this.workoutName,
    required this.setsPerSession,
    required this.targetLabel,
    required this.isDirect,
  });

  final String exerciseId;
  final String exerciseName;
  final String workoutId;
  final String workoutName;
  final int setsPerSession;
  final String targetLabel;
  final bool isDirect;
  final List<String> dayLabels = [];
  double rawSets = 0;
}

/// Computes the weekly volume report for [program] strictly from each scheduled
/// workout's explicit programmed target sets (zero estimation).
ProgramVolumeReport computeProgramVolume({
  required TrainingProgram program,
  required Map<String, Workout> workoutsById,
  required Map<String, ExerciseDefinition> exercisesById,
  ProgramVolumeScope requestedScope = ProgramVolumeScope.average,
}) {
  final normalized = normalizedTrainingProgram(program);

  Workout? workoutForDay(int index) {
    final id = normalized.days[index].workoutId;
    if (id == null || id.isEmpty) return null;
    return workoutsById[id];
  }

  var week1Days = 0;
  var week2Days = 0;
  var weeksDiffer = false;
  for (var i = 0; i < 7; i++) {
    final w1 = workoutForDay(i);
    final w2 = workoutForDay(i + 7);
    if (w1 != null) week1Days++;
    if (w2 != null) week2Days++;
    if (w1?.id != w2?.id) weeksDiffer = true;
  }

  final ProgramVolumeScope effectiveScope;
  final List<int> activeIndices;
  final double weekDivisor;

  if (week1Days > 0 && week2Days == 0) {
    effectiveScope = ProgramVolumeScope.week1;
    activeIndices = [for (var i = 0; i < 7; i++) i];
    weekDivisor = 1;
  } else if (week2Days > 0 && week1Days == 0) {
    effectiveScope = ProgramVolumeScope.week2;
    activeIndices = [for (var i = 7; i < 14; i++) i];
    weekDivisor = 1;
  } else {
    effectiveScope = requestedScope;
    switch (requestedScope) {
      case ProgramVolumeScope.average:
        activeIndices = [for (var i = 0; i < 14; i++) i];
        weekDivisor = 2;
      case ProgramVolumeScope.week1:
        activeIndices = [for (var i = 0; i < 7; i++) i];
        weekDivisor = 1;
      case ProgramVolumeScope.week2:
        activeIndices = [for (var i = 7; i < 14; i++) i];
        weekDivisor = 1;
    }
  }

  final includeWeekPrefix =
      effectiveScope == ProgramVolumeScope.average && weeksDiffer;

  final areaAccs = <String, _BucketAcc>{
    for (final area in programVolumeAreas) area: _BucketAcc(),
  };
  final muscleAccs = <String, _BucketAcc>{
    for (final muscle in allMuscles)
      if (muscle != 'Cardio') muscle: _BucketAcc(),
  };

  var rawTrainingDays = 0;
  var rawWorkingSets = 0.0;
  var rawCardioSessions = 0.0;
  final untargetedKeys = <String>{};

  void addContribution({
    required _BucketAcc bucket,
    required ExerciseDefinition ex,
    required Workout workout,
    required String dayLabel,
    required int setsPerSession,
    required String targetLabel,
    required bool isDirect,
  }) {
    final weight = isDirect ? 1.0 : secondaryMuscleWeight;
    final added = setsPerSession * weight;
    if (isDirect) {
      bucket.direct += added;
    } else {
      bucket.indirect += added;
    }

    final key = '${ex.id}|${workout.id}|$isDirect';
    final acc = bucket.contributions.putIfAbsent(
      key,
      () => _ContribAcc(
        exerciseId: ex.id,
        exerciseName: ex.name,
        workoutId: workout.id,
        workoutName: workout.name,
        setsPerSession: setsPerSession,
        targetLabel: targetLabel,
        isDirect: isDirect,
      ),
    );
    acc.rawSets += added;
    if (!acc.dayLabels.contains(dayLabel)) {
      acc.dayLabels.add(dayLabel);
    }
  }

  for (final dayIndex in activeIndices) {
    final workout = workoutForDay(dayIndex);
    if (workout == null) continue;
    rawTrainingDays++;

    final weekNum = dayIndex < 7 ? 1 : 2;
    final shortDay = _shortWeekdays[dayIndex % 7];
    final dayLabel = includeWeekPrefix ? 'W$weekNum $shortDay' : shortDay;

    var workoutHasCardio = false;
    final ids = workout.exerciseIds.isNotEmpty
        ? workout.exerciseIds
        : [for (final name in workout.exercises) builtInExerciseIdForName(name)];
    final targetSets = workout.normalizedTargetSets();
    final targetReps = workout.normalizedTargetReps();

    for (var i = 0; i < ids.length; i++) {
      final ex = exercisesById[ids[i]];
      if (ex == null) continue;

      if (ex.isCardio ||
          (ex.muscles.length == 1 && ex.muscles.first == 'Cardio')) {
        workoutHasCardio = true;
        continue;
      }

      final sets = i < targetSets.length ? targetSets[i] : 0;
      final reps = i < targetReps.length ? targetReps[i] : 0;
      if (sets <= 0) {
        untargetedKeys.add('${workout.id}|${ex.id}');
        continue;
      }

      final targetLabel = formatExerciseTarget(
        sets: sets,
        reps: reps,
        isTimed: ex.isTimed,
        isCardio: ex.isCardio,
      );

      rawWorkingSets += sets;

      final muscles = ex.muscles;
      if (muscles.isEmpty) continue;

      final primaryMuscle = muscles.first;
      final primaryArea = areaOfMuscle[primaryMuscle];

      // 1) Per-muscle credit: primary = 1.0x, each secondary = 0.5x.
      if (primaryMuscle != 'Cardio') {
        final bucket = muscleAccs.putIfAbsent(primaryMuscle, _BucketAcc.new);
        addContribution(
          bucket: bucket,
          ex: ex,
          workout: workout,
          dayLabel: dayLabel,
          setsPerSession: sets,
          targetLabel: targetLabel,
          isDirect: true,
        );
      }

      final secondaryAreas = <String>{};
      for (final secondary in muscles.skip(1)) {
        if (secondary == 'Cardio') continue;
        final bucket = muscleAccs.putIfAbsent(secondary, _BucketAcc.new);
        addContribution(
          bucket: bucket,
          ex: ex,
          workout: workout,
          dayLabel: dayLabel,
          setsPerSession: sets,
          targetLabel: targetLabel,
          isDirect: false,
        );
        final secArea = areaOfMuscle[secondary];
        if (secArea != null && secArea != 'Cardio' && secArea != primaryArea) {
          secondaryAreas.add(secArea);
        }
      }

      // 2) Per-area credit: primary area gets 1.0x once; each distinct
      //    secondary area gets 0.5x once (prevents double-counting within one area).
      if (primaryArea != null && primaryArea != 'Cardio') {
        final bucket = areaAccs.putIfAbsent(primaryArea, _BucketAcc.new);
        addContribution(
          bucket: bucket,
          ex: ex,
          workout: workout,
          dayLabel: dayLabel,
          setsPerSession: sets,
          targetLabel: targetLabel,
          isDirect: true,
        );
      }

      for (final secArea in secondaryAreas) {
        final bucket = areaAccs.putIfAbsent(secArea, _BucketAcc.new);
        addContribution(
          bucket: bucket,
          ex: ex,
          workout: workout,
          dayLabel: dayLabel,
          setsPerSession: sets,
          targetLabel: targetLabel,
          isDirect: false,
        );
      }
    }

    if (workoutHasCardio) {
      rawCardioSessions += 1;
    }
  }

  VolumeBucket finishBucket(String name, _BucketAcc acc) {
    final contributions = [
      for (final c in acc.contributions.values)
        VolumeContribution(
          exerciseId: c.exerciseId,
          exerciseName: c.exerciseName,
          workoutId: c.workoutId,
          workoutName: c.workoutName,
          dayLabels: List<String>.unmodifiable(c.dayLabels),
          setsPerWeek: c.rawSets / weekDivisor,
          setsPerSession: c.setsPerSession,
          targetLabel: c.targetLabel,
          isDirect: c.isDirect,
        ),
    ]..sort((a, b) {
      if (a.isDirect != b.isDirect) return a.isDirect ? -1 : 1;
      final cmp = b.setsPerWeek.compareTo(a.setsPerWeek);
      if (cmp != 0) return cmp;
      return a.exerciseName.toLowerCase().compareTo(
        b.exerciseName.toLowerCase(),
      );
    });

    return VolumeBucket(
      name: name,
      directSets: acc.direct / weekDivisor,
      indirectSets: acc.indirect / weekDivisor,
      contributions: List<VolumeContribution>.unmodifiable(contributions),
    );
  }

  final areaOrder = {
    for (var i = 0; i < programVolumeAreas.length; i++) programVolumeAreas[i]: i,
    'Full body': programVolumeAreas.length,
  };
  final areas = [
    for (final entry in areaAccs.entries) finishBucket(entry.key, entry.value),
  ]..sort((a, b) {
    final cmp = b.totalSets.compareTo(a.totalSets);
    if (cmp != 0) return cmp;
    return (areaOrder[a.name] ?? 99).compareTo(areaOrder[b.name] ?? 99);
  });

  final muscleOrder = {
    for (var i = 0; i < allMuscles.length; i++) allMuscles[i]: i,
  };
  final muscles = [
    for (final entry in muscleAccs.entries)
      finishBucket(entry.key, entry.value),
  ]..sort((a, b) {
    final cmp = b.totalSets.compareTo(a.totalSets);
    if (cmp != 0) return cmp;
    return (muscleOrder[a.name] ?? 99).compareTo(muscleOrder[b.name] ?? 99);
  });

  var peakMuscle = 0.0;
  for (final m in muscles) {
    if (m.name == 'Full body') continue;
    if (m.totalSets > peakMuscle) peakMuscle = m.totalSets;
  }
  final scaleCeiling = peakMuscle > 12.0 ? peakMuscle : 12.0;
  final intensities = <String, double>{};
  for (final m in muscles) {
    if (m.name == 'Full body' || m.totalSets <= 0) continue;
    intensities[m.name] = (m.totalSets / scaleCeiling).clamp(0.18, 1.0);
  }

  return ProgramVolumeReport(
    effectiveScope: effectiveScope,
    week1Days: week1Days,
    week2Days: week2Days,
    weeksDiffer: weeksDiffer,
    trainingDaysPerWeek: rawTrainingDays / weekDivisor,
    totalWorkingSetsPerWeek: rawWorkingSets / weekDivisor,
    cardioSessionsPerWeek: rawCardioSessions / weekDivisor,
    untargetedExercises: untargetedKeys.length,
    areas: List<VolumeBucket>.unmodifiable(areas),
    muscles: List<VolumeBucket>.unmodifiable(muscles),
    muscleIntensities: Map<String, double>.unmodifiable(intensities),
  );
}

/// Convenience helper reading directly from open Hive boxes.
ProgramVolumeReport computeProgramVolumeFromBoxes(
  TrainingProgram program, {
  ProgramVolumeScope requestedScope = ProgramVolumeScope.average,
}) {
  final workoutsById = Hive.isBoxOpen('workouts')
      ? {for (final w in Hive.box<Workout>('workouts').values) w.id: w}
      : const <String, Workout>{};
  final exercisesById = Hive.isBoxOpen(exerciseDefinitionsBoxName)
      ? {for (final e in exerciseDefinitionsBox().values) e.id: e}
      : const <String, ExerciseDefinition>{};

  return computeProgramVolume(
    program: program,
    workoutsById: workoutsById,
    exercisesById: exercisesById,
    requestedScope: requestedScope,
  );
}
