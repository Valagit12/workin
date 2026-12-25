import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:workin/data/active_workout_store.dart';
import 'package:workin/data/exercise_catalog.dart';
import 'package:workin/data/exercise_photo_store.dart';
import 'package:workin/data/exercise_stats_store.dart';
import 'package:workin/data/program_store.dart';
import 'package:workin/data/session_store.dart';
import 'package:workin/main.dart';
import 'package:workin/models/active_workout.dart';
import 'package:workin/models/exercise_definition.dart';
import 'package:workin/models/exercise_stats.dart';
import 'package:workin/models/exercise_taxonomy.dart';
import 'package:workin/models/training_program.dart';
import 'package:workin/models/workout.dart';
import 'package:workin/models/workout_hive_adapters.dart';
import 'package:workin/models/workout_result.dart';

/// Exact binary writers from commit 7110417 so we test real on-disk migration.
class _Legacy7110417WorkoutResult {
  _Legacy7110417WorkoutResult(this.id, this.name, this.workout);
  final String id;
  final String name;
  final List<Object> workout;
}

class _Legacy7110417ExerciseSet {
  _Legacy7110417ExerciseSet({
    required this.reps,
    required this.weight,
    required this.exercise,
    required this.rpe,
  });
  final double reps;
  final double weight;
  final String exercise;
  final double rpe;
}

class _Legacy7110417Rest {
  _Legacy7110417Rest(this.seconds);
  final int seconds;
}

class _Legacy7110417WorkoutResultAdapter
    extends TypeAdapter<_Legacy7110417WorkoutResult> {
  @override
  final int typeId = 1;

  @override
  _Legacy7110417WorkoutResult read(BinaryReader reader) =>
      throw UnimplementedError();

  @override
  void write(BinaryWriter writer, _Legacy7110417WorkoutResult obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.workout);
  }
}

class _Legacy7110417ExerciseSetAdapter
    extends TypeAdapter<_Legacy7110417ExerciseSet> {
  @override
  final int typeId = 2;

  @override
  _Legacy7110417ExerciseSet read(BinaryReader reader) =>
      throw UnimplementedError();

  @override
  void write(BinaryWriter writer, _Legacy7110417ExerciseSet obj) {
    writer
      ..writeDouble(obj.reps)
      ..writeDouble(obj.weight)
      ..writeString(obj.exercise)
      ..writeDouble(obj.rpe);
  }
}

class _Legacy7110417RestAdapter extends TypeAdapter<_Legacy7110417Rest> {
  @override
  final int typeId = 3;

  @override
  _Legacy7110417Rest read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, _Legacy7110417Rest obj) {
    writer.writeInt(obj.seconds);
  }
}

/// Writes sessions the way the app did before superset pairs were recorded.
class _Legacy7FieldWorkoutResultAdapter extends TypeAdapter<WorkoutResult> {
  @override
  final int typeId = 1;

  @override
  WorkoutResult read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, WorkoutResult obj) {
    writer
      ..writeByte(7)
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
      ..write(obj.hasOwnSessionId);
  }
}

/// Writes the open workout the way the app did before it remembered rests.
class _Legacy7FieldActiveWorkoutAdapter extends TypeAdapter<ActiveWorkout> {
  @override
  final int typeId = 10;

  @override
  ActiveWorkout read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, ActiveWorkout obj) {
    writer
      ..writeByte(7)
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
      ..write(obj.startedAt.millisecondsSinceEpoch);
  }
}

class _Legacy8FieldExerciseDef {
  _Legacy8FieldExerciseDef({
    required this.id,
    required this.name,
    required this.muscleGroup,
    required this.equipment,
    this.trackingType = 'strength',
  });
  final String id;
  final String name;
  final String muscleGroup;
  final String equipment;
  final String trackingType;
}

class _Legacy8FieldExerciseDefAdapter
    extends TypeAdapter<_Legacy8FieldExerciseDef> {
  @override
  final int typeId = 5;

  @override
  _Legacy8FieldExerciseDef read(BinaryReader reader) =>
      throw UnimplementedError();

  @override
  void write(BinaryWriter writer, _Legacy8FieldExerciseDef obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.muscleGroup)
      ..writeByte(3)
      ..write(obj.equipment)
      ..writeByte(4)
      ..write(false)
      ..writeByte(5)
      ..write(DateTime(2026, 1, 1).millisecondsSinceEpoch)
      ..writeByte(6)
      ..write(obj.trackingType)
      ..writeByte(7)
      ..write(false);
  }
}

class _Legacy6FieldWorkoutAdapter extends TypeAdapter<Workout> {
  @override
  final int typeId = 0;

  @override
  Workout read(BinaryReader reader) => WorkoutAdapter().read(reader);

  @override
  void write(BinaryWriter writer, Workout obj) {
    writer
      ..writeByte(6)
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
      ..write(obj.supersetGroups);
  }
}

void main() {
  test('reads and migrates WorkoutResult data saved in 7110417 binary format', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_7110417_');
    try {
      // 1. Write using the exact 7110417 adapters on typeIds 1, 2, 3.
      Hive.registerAdapter(_Legacy7110417WorkoutResultAdapter(), override: true);
      Hive.registerAdapter(_Legacy7110417ExerciseSetAdapter(), override: true);
      Hive.registerAdapter(_Legacy7110417RestAdapter(), override: true);

      final legacyBox = await Hive.openBox<dynamic>(
        'legacy_7110417_results',
        path: tempDir.path,
      );
      await legacyBox.add(
        _Legacy7110417WorkoutResult('push-template-id', 'Push Day', [
          _Legacy7110417ExerciseSet(
            reps: 8,
            weight: 62.5,
            exercise: 'Barbell Bench Press',
            rpe: 8.5,
          ),
          _Legacy7110417Rest(90),
          _Legacy7110417ExerciseSet(
            reps: 10,
            weight: 0,
            exercise: 'Push-Up',
            rpe: 7,
          ),
        ]),
      );
      await legacyBox.close();

      // 2. Switch back to current adapters and reopen the exact same file.
      ExerciseSetAdapter.readLegacyRecord = false;
      RestAdapter.readLegacyRecord = false;
      Hive.registerAdapter(WorkoutResultAdapter(), override: true);
      Hive.registerAdapter(ExerciseSetAdapter(), override: true);
      Hive.registerAdapter(RestAdapter(), override: true);

      final reopened = await Hive.openBox<WorkoutResult>(
        'legacy_7110417_results',
        path: tempDir.path,
      );
      expect(reopened.length, 1);
      expect(ExerciseSetAdapter.readLegacyRecord, isTrue);
      expect(RestAdapter.readLegacyRecord, isTrue);

      final loaded = reopened.getAt(0)!;
      expect(loaded.name, 'Push Day');
      expect(loaded.workoutId, 'push-template-id');
      expect(loaded.hasOwnSessionId, isFalse);
      expect(loaded.workout.length, 3);

      final firstSet = loaded.workout[0] as StrengthExerciseSet;
      expect(firstSet.exercise, 'Barbell Bench Press');
      expect(firstSet.reps, 8);
      expect(firstSet.weight, 62.5);
      expect(firstSet.rpe, 8.5);

      final rest = loaded.workout[1] as Rest;
      expect(rest.duration, const Duration(seconds: 90));

      final secondSet = loaded.workout[2] as StrengthExerciseSet;
      expect(secondSet.exercise, 'Push-Up');
      expect(secondSet.reps, 10);
      expect(secondSet.weight, 0);

      // 3. Re-save & compact in the new format and verify it reopens without legacy reads.
      loaded.id = newSessionId();
      loaded.hasOwnSessionId = true;
      await reopened.putAt(0, loaded);
      await reopened.compact();
      await reopened.close();

      ExerciseSetAdapter.readLegacyRecord = false;
      RestAdapter.readLegacyRecord = false;
      final upgraded = await Hive.openBox<WorkoutResult>(
        'legacy_7110417_results',
        path: tempDir.path,
      );
      final after = upgraded.getAt(0)!;
      expect(ExerciseSetAdapter.readLegacyRecord, isFalse);
      expect(RestAdapter.readLegacyRecord, isFalse);
      expect(after.hasOwnSessionId, isTrue);
      expect(after.workoutId, 'push-template-id');
      expect((after.workout[0] as StrengthExerciseSet).weight, 62.5);
      expect((after.workout[1] as Rest).duration, const Duration(seconds: 90));
      await upgraded.close();
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('reads sessions and an open workout saved before pairs and rests', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_7field_');
    addTearDown(() => tempDir.delete(recursive: true));
    const set = StrengthExerciseSet(
      reps: 5,
      weight: 80,
      exercise: 'Barbell bench press',
      exerciseId: 'builtin_barbell_bench_press',
      rpe: 8,
    );

    Hive.registerAdapter(_Legacy7FieldWorkoutResultAdapter(), override: true);
    Hive.registerAdapter(_Legacy7FieldActiveWorkoutAdapter(), override: true);
    Hive.registerAdapter(ExerciseSetAdapter(), override: true);
    final oldResults = await Hive.openBox<WorkoutResult>(
      'old_results',
      path: tempDir.path,
    );
    await oldResults.add(
      WorkoutSessionResult(id: 's1', name: 'Push', workout: const [set]),
    );
    await oldResults.close();
    final oldActive = await Hive.openBox<ActiveWorkout>(
      'old_active',
      path: tempDir.path,
    );
    await oldActive.add(
      ActiveWorkout(
        sessionId: 's2',
        name: 'Live workout',
        exerciseIds: ['builtin_barbell_bench_press'],
        supersetGroups: [0],
        entries: const [set],
        startedAt: DateTime(2026, 6, 20),
      ),
    );
    await oldActive.close();

    Hive.registerAdapter(WorkoutResultAdapter(), override: true);
    Hive.registerAdapter(ActiveWorkoutAdapter(), override: true);
    final results = await Hive.openBox<WorkoutResult>(
      'old_results',
      path: tempDir.path,
    );
    final result = results.getAt(0)!;
    expect(result.workout, hasLength(1));
    expect(result.exerciseIds, isEmpty);
    expect(result.supersetGroups, isEmpty);
    final activeBox = await Hive.openBox<ActiveWorkout>(
      'old_active',
      path: tempDir.path,
    );
    final active = activeBox.getAt(0)!;
    expect(active.entries, hasLength(1));
    expect(active.restSeconds, isEmpty);

    // The new fields survive being saved and read back.
    active.restSeconds = {'builtin_barbell_bench_press': 90};
    await activeBox.putAt(0, active);
    await activeBox.close();
    final again = await Hive.openBox<ActiveWorkout>(
      'old_active',
      path: tempDir.path,
    );
    expect(again.getAt(0)!.restSeconds, {'builtin_barbell_bench_press': 90});
    await again.close();
    await results.close();
  });

  test('converts legacy ExerciseDefinition muscles and preserves unmapped text', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_ex_legacy_');
    try {
      Hive.registerAdapter(_Legacy8FieldExerciseDefAdapter(), override: true);
      final legacyBox = await Hive.openBox<dynamic>(
        'legacy_exercises',
        path: tempDir.path,
      );
      await legacyBox.put(
        'e1',
        _Legacy8FieldExerciseDef(
          id: 'e1',
          name: 'Bench',
          muscleGroup: 'Chest',
          equipment: 'Barbell',
        ),
      );
      await legacyBox.put(
        'e2',
        _Legacy8FieldExerciseDef(
          id: 'e2',
          name: 'RDL',
          muscleGroup: 'Hamstrings',
          equipment: 'Barbell',
        ),
      );
      await legacyBox.put(
        'e3',
        _Legacy8FieldExerciseDef(
          id: 'e3',
          name: 'Odd Move',
          muscleGroup: 'Grip & Wrists',
          equipment: 'Bike',
        ),
      );
      await legacyBox.put(
        'e4',
        _Legacy8FieldExerciseDef(
          id: 'e4',
          name: 'Swim',
          muscleGroup: 'Cardio',
          equipment: 'Pool',
          trackingType: 'cardio',
        ),
      );
      await legacyBox.close();

      Hive.registerAdapter(ExerciseDefinitionAdapter(), override: true);
      final box = await Hive.openBox<ExerciseDefinition>(
        'legacy_exercises',
        path: tempDir.path,
      );

      final e1 = box.get('e1')!;
      expect(e1.muscles, ['Chest']);
      expect(e1.equipment, 'Barbell');
      expect(e1.filterEquipment, 'Barbell');

      final e2 = box.get('e2')!;
      expect(e2.muscles, ['Hamstrings']);

      // Unmapped free-text muscleGroup does not invent muscles; equipment is preserved.
      final e3 = box.get('e3')!;
      expect(e3.muscles, isEmpty);
      expect(e3.legacyMuscleGroup, 'Grip & Wrists');
      expect(e3.equipment, 'Bike');
      expect(e3.filterEquipment, 'Other');

      final e4 = box.get('e4')!;
      expect(e4.muscles, ['Cardio']);
      expect(e4.equipment, 'Pool');
      expect(e4.filterEquipment, 'Other');
      expect(e4.isCardio, isTrue);

      await box.close();
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('loads all 495 built-in exercises without duplicates or overwriting edits', () async {
    registerWorkinAdapters();
    final raw = await File('assets/exercises.txt').readAsString();
    final parsed = parseBuiltInExercises(raw);

    expect(parsed.length, 495);
    expect(allMuscles.length, 25);
    expect(exerciseAreas.length, 8);
    expect(allEquipment.length, 9);

    // Every parsed exercise has canonical muscles and equipment.
    for (final ex in parsed) {
      expect(ex.muscles, isNotEmpty, reason: '${ex.name} should have muscles');
      expect(allEquipment.contains(ex.equipment), isTrue);
    }

    // Legacy builtin_ IDs preserved.
    final byId = {for (final ex in parsed) ex.id: ex};
    expect(byId['builtin_barbell_bench_press']?.name, 'Barbell bench press');
    expect(byId['builtin_biceps_curl']?.name, 'Dumbbell curl');
    expect(byId['builtin_cable_row']?.name, 'Seated cable row');
    expect(byId['builtin_lunge']?.name, 'Dumbbell lunge');
    expect(byId['builtin_running']?.name, 'Outdoor run');
    expect(byId['builtin_cycling']?.name, 'Outdoor cycling');
    expect(byId['builtin_plank']?.isTimed, isTrue);
    expect(byId['builtin_romanian_deadlift']?.searchAliases, contains('rdl'));
    expect(byId['builtin_deadlift']?.muscles.first, 'Glutes');

    // Seed into an in-memory box, edit one built-in, reseed and verify preservation.
    final box = await Hive.openBox<ExerciseDefinition>(
      exerciseDefinitionsBoxName,
      bytes: Uint8List(0),
    );
    await seedExerciseCatalog(rawCatalog: raw);
    expect(box.length, 495);

    final bench = box.get('builtin_barbell_bench_press')!;
    bench.name = 'Competition bench';
    bench.gym = 'Main gym';
    bench.notes = 'Eyes under bar';
    bench.userEdited = true;
    await bench.save();

    await seedExerciseCatalog(rawCatalog: raw);
    expect(box.length, 495);
    expect(box.get('builtin_barbell_bench_press')!.name, 'Competition bench');
    expect(box.get('builtin_barbell_bench_press')!.gym, 'Main gym');
    expect(box.get('builtin_barbell_bench_press')!.notes, 'Eyes under bar');

    await box.close();
  });

  test('stores exercise photos as files and keeps only filename reference', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_photos_');
    ExercisePhotoStore.setBaseDirectoryForTesting(tempDir);
    try {
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final ref = await ExercisePhotoStore.savePhotoBytes(bytes);
      expect(ref.contains('/'), isFalse);

      final file = await ExercisePhotoStore.resolvePhotoFile(ref);
      expect(file, isNotNull);
      expect(await file!.exists(), isTrue);
      expect(await file.readAsBytes(), bytes);

      await ExercisePhotoStore.deletePhoto(ref);
      expect(await file.exists(), isFalse);
    } finally {
      ExercisePhotoStore.setBaseDirectoryForTesting(null);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  test('persists sessions with unique IDs, optional templates, and ActiveWorkout', () async {
    registerWorkinAdapters();
    final resultsBox = await Hive.openBox<WorkoutResult>(
      workoutResultsBoxName,
      bytes: Uint8List(0),
    );
    final statsBox = await Hive.openBox<ExerciseStats>(
      exerciseStatsBoxName,
      bytes: Uint8List(0),
    );
    final activeBox = await Hive.openBox<ActiveWorkout>(
      activeWorkoutBoxName,
      bytes: Uint8List(0),
    );

    final live = await saveWorkoutSession(
      workoutId: null,
      name: 'Live workout',
      entries: const [
        TimedExerciseSet(
          duration: Duration(minutes: 20),
          distance: 4.5,
          exercise: 'Outdoor run',
          exerciseId: 'builtin_running',
          rpe: 7,
        ),
      ],
    );
    final templated = await saveWorkoutSession(
      workoutId: 'w-push',
      name: 'Push Day',
      entries: const [
        StrengthExerciseSet(
          reps: 8,
          weight: 70,
          exercise: 'Barbell bench press',
          exerciseId: 'builtin_barbell_bench_press',
          rpe: 8,
        ),
      ],
    );

    expect(live.id, isNotEmpty);
    expect(live.id, isNot(templated.id));
    expect(live.workoutId, isNull);
    expect(templated.workoutId, 'w-push');
    expect(sessionsForWorkout('w-push').length, 1);

    final active = ActiveWorkout(
      sessionId: newSessionId(),
      workoutId: null,
      name: 'Live workout',
      exerciseIds: ['builtin_barbell_bench_press'],
      entries: const [
        StrengthExerciseSet(
          reps: 5,
          weight: 80,
          exercise: 'Barbell bench press',
          exerciseId: 'builtin_barbell_bench_press',
          rpe: 8,
        ),
      ],
      startedAt: DateTime(2026, 6, 20),
    );
    await saveActiveWorkout(active);
    expect(currentActiveWorkout()?.sessionId, active.sessionId);
    expect(currentActiveWorkout()?.entries.length, 1);

    await clearActiveWorkout();
    expect(currentActiveWorkout(), isNull);

    await resultsBox.close();
    await statsBox.close();
    await activeBox.close();
  });

  test('supports multiple programs, single main invariant, and legacy day migration', () async {
    registerWorkinAdapters();
    final workoutsBox = await Hive.openBox<Workout>(
      'workouts',
      bytes: Uint8List(0),
    );
    final programsBox = await Hive.openBox<TrainingProgram>(
      trainingProgramsBoxName,
      bytes: Uint8List(0),
    );

    await workoutsBox.put(
      'w-push',
      WorkoutTemplate(
        id: 'w-push',
        name: 'Push Day',
        exercises: ['Barbell bench press'],
        exerciseIds: ['builtin_barbell_bench_press'],
      ),
    );

    // Seed an old program with free-text focus values.
    await programsBox.put(
      defaultTrainingProgramId,
      TrainingProgram(
        id: defaultTrainingProgramId,
        name: 'Old plan',
        days: [
          ProgramDay(index: 0, focus: 'Push'),
          ProgramDay(index: 1, focus: 'Rest'),
          ProgramDay(index: 2, focus: 'Mobility work'),
        ],
        updatedAt: DateTime(2026, 5, 1),
        isMain: false,
      ),
    );

    await migrateLegacyProgramDays();

    final migrated = programsBox.get(defaultTrainingProgramId)!;
    expect(migrated.isMain, isTrue);
    expect(migrated.days.length, 14);
    expect(migrated.days[0].workoutId, 'w-push');
    expect(migrated.days[0].focus, isEmpty);
    expect(migrated.days[1].isRest, isTrue);
    expect(migrated.days[2].workoutId, isNull);
    expect(migrated.days[2].focus, 'Mobility work');

    // Create a second program and switch main.
    final travel = await createTrainingProgram('Travel weeks');
    expect(allProgramsSorted().map((p) => p.id).toList(), [
      defaultTrainingProgramId,
      travel.id,
    ]);

    await setMainTrainingProgram(travel.id);
    expect(mainTrainingProgram()?.id, travel.id);
    expect(
      programsBox.values.where((p) => p.isMain).length,
      1,
    );

    // Deleting the main program promotes the remaining one.
    await deleteTrainingProgram(travel.id);
    expect(mainTrainingProgram()?.id, defaultTrainingProgramId);

    // Clearing a workout from programs turns its days into rest days.
    await clearWorkoutFromPrograms('w-push');
    expect(programsBox.get(defaultTrainingProgramId)!.days[0].isRest, isTrue);

    await workoutsBox.close();
    await programsBox.close();
  });

  test('reads Workout saved before targetSets and targetReps fields', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_6field_w_');
    addTearDown(() => tempDir.delete(recursive: true));

    Hive.registerAdapter(_Legacy6FieldWorkoutAdapter(), override: true);
    final oldBox = await Hive.openBox<Workout>(
      'old_workouts',
      path: tempDir.path,
    );
    await oldBox.put(
      'w-old',
      WorkoutTemplate(
        id: 'w-old',
        name: 'Old Push',
        exercises: const ['Barbell bench press', 'Rope pushdown'],
        exerciseIds: const [
          'builtin_barbell_bench_press',
          'builtin_rope_pushdown',
        ],
        supersetGroups: const [0, 0],
      ),
    );
    await oldBox.close();

    Hive.registerAdapter(WorkoutAdapter(), override: true);
    final reopened = await Hive.openBox<Workout>(
      'old_workouts',
      path: tempDir.path,
    );
    final loaded = reopened.get('w-old')!;
    expect(loaded.name, 'Old Push');
    expect(loaded.exerciseIds.length, 2);
    expect(loaded.targetSets, isEmpty);
    expect(loaded.targetReps, isEmpty);
    expect(loaded.normalizedTargetSets(), [0, 0]);
    expect(loaded.normalizedTargetReps(), [0, 0]);
    expect(loaded.totalTargetSets, 0);
    await reopened.close();
  });
}
