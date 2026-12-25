import 'package:hive/hive.dart';

import '../models/training_program.dart';
import '../models/workout.dart';
import 'exercise_catalog.dart';

const trainingProgramsBoxName = 'training_programs';
const defaultTrainingProgramId = 'default_two_week_program';
const defaultPplPushId = 'default_ppl_push';
const defaultPplPullId = 'default_ppl_pull';
const defaultPplLegsId = 'default_ppl_legs';

int _programIdCounter = 0;

String newProgramId() {
  _programIdCounter++;
  return 'p_${DateTime.now().microsecondsSinceEpoch}_$_programIdCounter';
}

Box<TrainingProgram> trainingProgramsBox() {
  return Hive.box<TrainingProgram>(trainingProgramsBoxName);
}

List<WorkoutTemplate> _createDefaultPplWorkouts() {
  WorkoutTemplate buildWorkout(
    String id,
    String name,
    List<(String name, int sets, int reps)> items,
  ) {
    return WorkoutTemplate(
      id: id,
      name: name,
      exercises: [for (final item in items) item.$1],
      exerciseIds: [for (final item in items) builtInExerciseIdForName(item.$1)],
      targetSets: [for (final item in items) item.$2],
      targetReps: [for (final item in items) item.$3],
    );
  }

  return [
    buildWorkout(defaultPplPushId, 'Push', const [
      ('Barbell bench press', 4, 6),
      ('Incline dumbbell bench press', 3, 10),
      ('Overhead press', 3, 8),
      ('Dumbbell lateral raise', 3, 12),
      ('Rope pushdown', 3, 12),
    ]),
    buildWorkout(defaultPplPullId, 'Pull', const [
      ('Lat pulldown', 3, 10),
      ('Seated cable row', 3, 10),
      ('Face pull', 3, 15),
      ('Dumbbell curl', 3, 10),
      ('Incline dumbbell curl', 3, 12),
    ]),
    buildWorkout(defaultPplLegsId, 'Legs', const [
      ('Back squat', 4, 6),
      ('Romanian deadlift', 3, 8),
      ('Leg extension', 3, 12),
      ('Seated leg curl', 3, 12),
      ('Standing calf raise machine', 3, 15),
    ]),
  ];
}

TrainingProgram createDefaultTrainingProgram({
  bool isMain = true,
  bool withPplSchedule = true,
}) {
  final days = List.generate(14, (index) => ProgramDay(index: index));
  if (withPplSchedule) {
    // Classic 3-day Push / Pull / Legs repeated across both weeks: Mon / Wed / Fri.
    days[0].workoutId = defaultPplPushId;
    days[2].workoutId = defaultPplPullId;
    days[4].workoutId = defaultPplLegsId;
    days[7].workoutId = defaultPplPushId;
    days[9].workoutId = defaultPplPullId;
    days[11].workoutId = defaultPplLegsId;
  }
  return TrainingProgram(
    id: defaultTrainingProgramId,
    name: withPplSchedule ? 'Push Pull Legs' : 'Two-week program',
    days: days,
    updatedAt: DateTime.now(),
    isMain: isMain,
  );
}

TrainingProgram normalizedTrainingProgram(TrainingProgram program) {
  if (program.days.length == 14 &&
      program.days.indexed.every((entry) => entry.$2.index == entry.$1)) {
    return program;
  }

  final existingDays = <int, ProgramDay>{
    for (final day in program.days) day.index: day,
  };

  program.days = List.generate(
    14,
    (index) => existingDays[index] ?? ProgramDay(index: index),
  );
  return program;
}

/// Returns all programs with the main program first.
List<TrainingProgram> allProgramsSorted() {
  final list = trainingProgramsBox().values.toList()
    ..sort((a, b) {
      if (a.isMain != b.isMain) return a.isMain ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return list;
}

/// Returns the single main program, or `null` if no programs exist.
TrainingProgram? mainTrainingProgram() {
  final box = trainingProgramsBox();
  if (box.isEmpty) return null;
  for (final program in box.values) {
    if (program.isMain) return program;
  }
  return box.values.first;
}

/// Ensures exactly one program is marked `isMain` whenever programs exist.
Future<void> ensureSingleMainProgram() async {
  final box = trainingProgramsBox();
  if (box.isEmpty) return;

  final programs = box.values.toList();
  final mains = programs.where((p) => p.isMain).toList();
  final chosen = mains.isNotEmpty ? mains.first : programs.first;

  for (final program in programs) {
    final shouldBeMain = program.id == chosen.id;
    if (program.isMain != shouldBeMain) {
      program.isMain = shouldBeMain;
      await program.save();
    }
  }
}

Future<TrainingProgram> createTrainingProgram(
  String name, {
  bool? makeMain,
}) async {
  final box = trainingProgramsBox();
  final trimmed = name.trim();
  final resolvedName = trimmed.isEmpty
      ? 'Program ${box.length + 1}'
      : trimmed;
  final shouldBeMain = makeMain ?? box.isEmpty;

  final program = TrainingProgram(
    id: newProgramId(),
    name: resolvedName,
    days: List.generate(14, (index) => ProgramDay(index: index)),
    updatedAt: DateTime.now(),
    isMain: shouldBeMain,
  );

  await box.put(program.id, program);
  if (shouldBeMain) {
    await setMainTrainingProgram(program.id);
  } else {
    await ensureSingleMainProgram();
  }
  return program;
}

Future<void> setMainTrainingProgram(String programId) async {
  final box = trainingProgramsBox();
  if (!box.containsKey(programId)) return;

  for (final program in box.values) {
    final shouldBeMain = program.id == programId;
    if (program.isMain != shouldBeMain) {
      program.isMain = shouldBeMain;
      await program.save();
    }
  }
}

Future<void> renameTrainingProgram(String programId, String newName) async {
  final program = trainingProgramsBox().get(programId);
  final trimmed = newName.trim();
  if (program == null || trimmed.isEmpty) return;
  program.name = trimmed;
  program.updatedAt = DateTime.now();
  await program.save();
}

Future<void> deleteTrainingProgram(String programId) async {
  final box = trainingProgramsBox();
  await box.delete(programId);
  await ensureSingleMainProgram();
}

Future<void> setProgramDayWorkout(
  String programId,
  int dayIndex,
  String? workoutId,
) async {
  final program = trainingProgramsBox().get(programId);
  if (program == null || dayIndex < 0 || dayIndex >= 14) return;
  normalizedTrainingProgram(program);
  final day = program.days[dayIndex];
  day.workoutId = (workoutId == null || workoutId.isEmpty) ? null : workoutId;
  day.focus = '';
  program.updatedAt = DateTime.now();
  await program.save();
}

/// Turns any program days referencing [workoutId] into rest days.
Future<void> clearWorkoutFromPrograms(String workoutId) async {
  if (!Hive.isBoxOpen(trainingProgramsBoxName)) return;

  for (final program in trainingProgramsBox().values) {
    var changed = false;
    for (final day in program.days) {
      if (day.workoutId == workoutId) {
        day.workoutId = null;
        day.focus = '';
        changed = true;
      }
    }
    if (changed) {
      program.updatedAt = DateTime.now();
      await program.save();
    }
  }
}

String _programMatchKey(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\s+(day|workout)$'), '')
      .replaceFirst(RegExp(r's$'), '');
}

/// Converts legacy free-text `ProgramDay.focus` values to matching workout IDs
/// (or rest days for `"Rest"`), preserving any unmapped free text as-is.
Future<void> migrateLegacyProgramDays() async {
  if (!Hive.isBoxOpen(trainingProgramsBoxName)) return;

  final workouts = Hive.isBoxOpen('workouts')
      ? Hive.box<Workout>('workouts').values.toList()
      : const <Workout>[];
  final workoutByKey = <String, Workout>{};
  final workoutById = <String, Workout>{};
  for (final workout in workouts) {
    workoutById[workout.id] = workout;
    final key = _programMatchKey(workout.name);
    if (key.isNotEmpty) {
      workoutByKey.putIfAbsent(key, () => workout);
    }
  }

  for (final program in trainingProgramsBox().values) {
    final beforeLen = program.days.length;
    normalizedTrainingProgram(program);
    var changed = beforeLen != 14;

    for (final day in program.days) {
      if (day.workoutId != null && day.workoutId!.isNotEmpty) {
        continue;
      }
      final trimmed = day.focus.trim();
      if (trimmed.isEmpty) continue;

      if (trimmed.toLowerCase() == 'rest') {
        day.focus = '';
        day.workoutId = null;
        changed = true;
        continue;
      }

      if (workoutById.containsKey(trimmed)) {
        day.workoutId = trimmed;
        day.focus = '';
        changed = true;
        continue;
      }

      final matched = workoutByKey[_programMatchKey(trimmed)];
      if (matched != null) {
        day.workoutId = matched.id;
        day.focus = '';
        changed = true;
      }
      // Otherwise keep `day.focus` intact so unmapped free text is never lost.
    }

    if (changed) {
      await program.save();
    }
  }

  await ensureSingleMainProgram();
}

Future<void> seedDefaultTrainingProgram() async {
  final box = trainingProgramsBox();
  final workoutsBox = Hive.isBoxOpen('workouts')
      ? Hive.box<Workout>('workouts')
      : null;

  final existingDefault = box.get(defaultTrainingProgramId);
  final isUntouchedBlankDefault =
      box.length == 1 &&
      existingDefault != null &&
      existingDefault.name == 'Two-week program' &&
      existingDefault.days.every((d) => d.isRest);

  if (box.isEmpty || isUntouchedBlankDefault) {
    final seedPpl = workoutsBox != null;
    if (seedPpl) {
      for (final workout in _createDefaultPplWorkouts()) {
        if (!workoutsBox.containsKey(workout.id)) {
          await workoutsBox.put(workout.id, workout);
        }
      }
    }
    await box.put(
      defaultTrainingProgramId,
      createDefaultTrainingProgram(isMain: true, withPplSchedule: seedPpl),
    );
  }

  // Upgrade previously seeded default PPL workouts that predate target sets/reps.
  if (workoutsBox != null) {
    for (final template in _createDefaultPplWorkouts()) {
      final existing = workoutsBox.get(template.id);
      if (existing != null &&
          existing.targetSets.isEmpty &&
          existing.exerciseIds.length == template.exerciseIds.length) {
        existing.targetSets = List<int>.of(template.targetSets);
        existing.targetReps = List<int>.of(template.targetReps);
        await existing.save();
      }
    }
  }

  await migrateLegacyProgramDays();
}
