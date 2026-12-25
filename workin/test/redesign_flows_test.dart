import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:workin/data/active_workout_store.dart';
import 'package:workin/data/exercise_catalog.dart';
import 'package:workin/data/exercise_progression.dart';
import 'package:workin/data/exercise_stats_store.dart';
import 'package:workin/data/exercise_store.dart';
import 'package:workin/data/program_store.dart';
import 'package:workin/data/program_volume.dart';
import 'package:workin/data/session_store.dart';
import 'package:workin/main.dart';
import 'package:workin/models/active_workout.dart';
import 'package:workin/models/exercise_definition.dart';
import 'package:workin/models/exercise_log.dart';
import 'package:workin/models/exercise_stats.dart';
import 'package:workin/models/training_program.dart';
import 'package:workin/models/workout.dart';
import 'package:workin/models/workout_result.dart';
import 'package:workin/screens/add_workout_screen.dart';
import 'package:workin/screens/all_programs_screen.dart';
import 'package:workin/screens/exercise_detail_screen.dart';
import 'package:workin/screens/exercise_form_screen.dart';
import 'package:workin/screens/program_screen.dart';
import 'package:workin/screens/workouts_screen.dart';
import 'package:workin/widgets/equipment_chooser.dart';
import 'package:workin/widgets/muscle_body_chooser.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerWorkinAdapters();
    await Hive.openBox<Workout>('workouts', bytes: Uint8List(0));
    await Hive.openBox<WorkoutResult>('workout_results', bytes: Uint8List(0));
    await Hive.openBox<ExerciseDefinition>(
      exerciseDefinitionsBoxName,
      bytes: Uint8List(0),
    );
    await Hive.openBox<ExerciseLog>(exerciseLogsBoxName, bytes: Uint8List(0));
    await Hive.openBox<TrainingProgram>(
      trainingProgramsBoxName,
      bytes: Uint8List(0),
    );
    await Hive.openBox<ExerciseStats>(
      exerciseStatsBoxName,
      bytes: Uint8List(0),
    );
    await Hive.openBox<ActiveWorkout>(
      activeWorkoutBoxName,
      bytes: Uint8List(0),
    );
    await seedExerciseCatalog();
    await seedDefaultTrainingProgram();
  });

  tearDown(() async {
    await Hive.box<Workout>('workouts').clear();
    await Hive.box<WorkoutResult>('workout_results').clear();
    await Hive.box<ExerciseLog>(exerciseLogsBoxName).clear();
    await Hive.box<TrainingProgram>(trainingProgramsBoxName).clear();
    await Hive.box<ExerciseStats>(exerciseStatsBoxName).clear();
    await Hive.box<ActiveWorkout>(activeWorkoutBoxName).clear();
    await seedDefaultTrainingProgram();
  });

  tearDownAll(() async {
    await Hive.close();
  });

  group('Phase 2: Exercises search, filter, Save as new, archive & choosers', () {
    test('search ignores hyphens, plurals, and matches nicknames/gym/notes', () async {
      final all = exerciseDefinitionsBox().values.toList();

      final pullups = all.where((e) => matchesExerciseSearch(e, 'pullups'));
      expect(pullups.any((e) => e.name == 'Pull-up'), isTrue);

      final rdl = all.where((e) => matchesExerciseSearch(e, 'rdl'));
      expect(rdl.any((e) => e.name == 'Romanian deadlift'), isTrue);

      final flies = all.where((e) => matchesExerciseSearch(e, 'flies'));
      expect(flies.any((e) => e.name == 'Cable fly'), isTrue);

      final created = await saveExerciseForm(
        name: 'Blue plate press',
        muscles: const ['Chest', 'Triceps'],
        equipment: 'Machine',
        gym: 'Downtown gym',
        notes: 'Seat 4 handles wide',
        photoPath: null,
      );
      expect(created.ok, isTrue);

      expect(matchesExerciseSearch(created.exercise!, 'downtown'), isTrue);
      expect(matchesExerciseSearch(created.exercise!, 'seat 4'), isTrue);

      // Single muscle filter puts "Mainly chest" before "Also works chest".
      final sections = buildExerciseSections(
        source: exerciseDefinitionsBox().values,
        query: '',
        filter: const ExerciseFilter(muscles: ['Chest']),
      );
      final titles = sections.map((s) => s.title).toList();
      final mainlyIdx = titles.indexOf('Mainly chest');
      final alsoIdx = titles.indexOf('Also works chest');
      expect(mainlyIdx, greaterThanOrEqualTo(0));
      expect(alsoIdx, greaterThan(mainlyIdx));
    });

    test('Save as new creates separate exercise with auto-numbering and keeps original untouched', () async {
      final original = exerciseDefinitionsBox().get(
        'builtin_barbell_bench_press',
      )!;
      final res = await saveExerciseAsNew(
        original: original,
        name: original.name,
        muscles: original.muscles,
        equipment: 'Machine',
        gym: 'Travel gym',
        notes: 'Pin 5',
        photoPath: null,
      );

      expect(res.ok, isTrue);
      expect(res.exercise!.id, isNot(original.id));
      expect(res.exercise!.name, 'Barbell bench press 2');
      expect(original.equipment, 'Barbell');
      expect(original.gym, isEmpty);
      expect(historySessionsForExercise(res.exercise!), isEmpty);
    });

    test('archiving an exercise in a saved workout is blocked until swapped out', () async {
      await Hive.box<Workout>('workouts').clear();
      final bench = exerciseDefinitionsBox().get('builtin_barbell_bench_press')!;
      await Hive.box<Workout>('workouts').put(
        'w-push',
        WorkoutTemplate(
          id: 'w-push',
          name: 'Push Day',
          exercises: [bench.name],
          exerciseIds: [bench.id],
        ),
      );

      final err = await tryArchiveExercise(bench);
      expect(err, contains('Push Day'));
      expect(bench.archived, isFalse);

      // Swap it out of Push Day, then archive succeeds.
      final push = Hive.box<Workout>('workouts').get('w-push')!;
      push.exerciseIds = ['builtin_push_up'];
      push.exercises = ['Push-up'];
      await push.save();

      final errAfter = await tryArchiveExercise(bench);
      expect(errAfter, isNull);
      expect(bench.archived, isTrue);

      await restoreExercise(bench);
      expect(bench.archived, isFalse);
    });

    testWidgets('MuscleBodyChooser & EquipmentChooserGrid render cleanly at 360px', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final selectedMuscles = <String>['Chest'];
      final selectedEquip = <String>{'Machine'};

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  MuscleBodyChooser(
                    selectedMuscles: selectedMuscles,
                    onToggleMuscle: (m) {
                      if (selectedMuscles.contains(m)) {
                        selectedMuscles.remove(m);
                      } else {
                        selectedMuscles.add(m);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  EquipmentChooserGrid(
                    selectedEquipment: selectedEquip,
                    onTapEquipment: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chest'), findsOneWidget);
      expect(find.text('Full body'), findsOneWidget);
      expect(find.text('Cardio'), findsOneWidget);
      expect(find.text('Smith machine'), findsOneWidget);
      expect(find.text('Kettlebell'), findsOneWidget);

      // Verify screen-reader semantics for muscles and toggled state.
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pump();
        final frontNode = tester.getSemantics(
          find.bySemanticsLabel('Front body muscles'),
        );
        final labels = <String, Tristate>{};
        void collect(SemanticsNode node) {
          if (node.label.isNotEmpty) {
            labels[node.label] = node.flagsCollection.isToggled;
          }
          node.visitChildren((child) {
            collect(child);
            return true;
          });
        }

        collect(frontNode);
        expect(labels['Chest'], Tristate.isTrue);
        expect(labels['Quads'], Tristate.isFalse);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('Phase 4 & 5: Workouts program filter, delete keeps sessions, and Programs', () {
    testWidgets('Workouts filters by main program and deleting workout keeps sessions & clears program days', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final push = WorkoutTemplate(
        id: 'w-push',
        name: 'Push Day',
        exercises: ['Barbell bench press'],
        exerciseIds: ['builtin_barbell_bench_press'],
      );
      final arms = WorkoutTemplate(
        id: 'w-arms',
        name: 'Quick arms',
        exercises: ['Dumbbell curl'],
        exerciseIds: ['builtin_biceps_curl'],
      );
      await Hive.box<Workout>('workouts').put(push.id, push);
      await Hive.box<Workout>('workouts').put(arms.id, arms);

      // Put Push Day in main program; leave Quick arms in no program.
      final main = mainTrainingProgram()!;
      await setProgramDayWorkout(main.id, 0, push.id);

      // Log a past session for Push Day.
      await saveWorkoutSession(
        workoutId: push.id,
        name: push.name,
        entries: const [
          StrengthExerciseSet(
            reps: 8,
            weight: 75,
            exercise: 'Barbell bench press',
            exerciseId: 'builtin_barbell_bench_press',
            rpe: 8,
          ),
        ],
      );

      await tester.pumpWidget(const MaterialApp(home: WorkoutsScreen()));
      await tester.pumpAndSettle();

      // Main program selected by default: Push Day visible, Quick arms hidden until "All".
      expect(find.text('Push Day'), findsOneWidget);
      expect(find.text('Quick arms'), findsNothing);

      // Tapping the workout tile opens the preview sheet (Play button starts it).
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();
      expect(find.text('Barbell bench press'), findsOneWidget);
      expect(find.text('Start workout'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('Quick arms'), findsOneWidget);

      // Edit Push Day -> Delete workout -> past session stays, program day becomes rest!
      await tester.tap(find.byTooltip('Edit Push Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete workout'));
      await tester.pumpAndSettle();

      expect(Hive.box<Workout>('workouts').get(push.id), isNull);
      expect(workoutResultsBox().length, 1);
      expect(mainTrainingProgram()!.days[0].isRest, isTrue);
    });

    testWidgets('Program map assigns days, copies week 1 to week 2, and renders All programs at 360px', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final push = WorkoutTemplate(
        id: 'w-push',
        name: 'Push Day',
        exercises: ['Barbell bench press'],
        exerciseIds: ['builtin_barbell_bench_press'],
      );
      await Hive.box<Workout>('workouts').put(push.id, push);

      // Clear week 2 on main program so we can verify "Make week 2 the same".
      final main = mainTrainingProgram()!;
      for (var i = 7; i < 14; i++) {
        main.days[i].workoutId = null;
        main.days[i].focus = '';
      }
      await main.save();

      await tester.pumpWidget(const MaterialApp(home: ProgramScreen()));
      await tester.pumpAndSettle();

      // Tap Week 1 Tuesday (a rest day in starter PPL) -> assign Push Day.
      await tester.tap(find.bySemanticsLabel('Week 1, Tuesday: rest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();

      expect(mainTrainingProgram()!.days[1].workoutId, 'w-push');
      expect(find.text('Make week 2 the same'), findsOneWidget);

      // Copy week 1 to week 2.
      await tester.tap(find.text('Make week 2 the same'));
      await tester.pumpAndSettle();
      expect(mainTrainingProgram()!.days[8].workoutId, 'w-push');

      // Render AllProgramsScreen, ExerciseFormScreen, ExerciseDetailScreen, AddWorkoutScreen at 360px.
      await tester.pumpWidget(const MaterialApp(home: AllProgramsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Main program'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: ExerciseFormScreen()));
      await tester.pumpAndSettle();
      expect(find.text('New exercise'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: ExerciseDetailScreen(exerciseId: 'builtin_barbell_bench_press'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Barbell bench press'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: AddWorkoutScreen()));
      await tester.pumpAndSettle();
      expect(find.text('New workout'), findsOneWidget);
    });

    testWidgets('Exercise progression chart renders & switches metrics at 360px', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      for (final (daysAgo, w, r) in const [(14, 60.0, 8.0), (7, 65.0, 8.0), (1, 70.0, 6.0)]) {
        await saveWorkoutSession(
          workoutId: null,
          name: 'Bench session',
          performedAt: now.subtract(Duration(days: daysAgo)),
          entries: [
            StrengthExerciseSet(
              reps: r,
              weight: w,
              exercise: 'Barbell bench press',
              exerciseId: 'builtin_barbell_bench_press',
              rpe: 8.5,
            ),
          ],
        );
      }

      final ex = exerciseDefinitionsBox().get('builtin_barbell_bench_press')!;
      final sessions = historySessionsForExercise(ex);
      final weightSeries = buildProgressionSeries(
        exercise: ex,
        sessions: sessions,
        metric: ProgressionMetric.bestWeight,
      );
      expect(weightSeries.points.length, 3);
      expect(weightSeries.bestValue, 70);
      expect(weightSeries.delta, 5);
      expect(weightSeries.deltaLabel, '+5');
      expect(estimateOneRepMax(100, 5), closeTo(116.67, 0.1));

      await tester.pumpWidget(
        const MaterialApp(
          home: ExerciseDetailScreen(
            exerciseId: 'builtin_barbell_bench_press',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Personal Best'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(find.text('Weight'), findsOneWidget);
      expect(find.text('Est. 1RM'), findsOneWidget);
      expect(find.text('Reps'), findsNothing);
      expect(find.text('Volume'), findsNothing);

      await tester.tap(find.text('Est. 1RM'));
      await tester.pumpAndSettle();
      expect(find.text('Estimated One-Rep Max'), findsOneWidget);
    });

    test('computeProgramVolume uses explicit programmed sets without estimation', () async {
      final now = DateTime.now();
      final exercises = <String, ExerciseDefinition>{
        'bench': StrengthExerciseDefinition(
          id: 'bench',
          name: 'Bench press',
          muscles: const ['Chest', 'Front shoulders', 'Triceps'],
          equipment: 'Barbell',
          isBuiltin: true,
          createdAt: now,
        ),
        'squat': StrengthExerciseDefinition(
          id: 'squat',
          name: 'Back squat',
          muscles: const ['Quads', 'Glutes', 'Hamstrings'],
          equipment: 'Barbell',
          isBuiltin: true,
          createdAt: now,
        ),
        'untargeted': StrengthExerciseDefinition(
          id: 'untargeted',
          name: 'Calf raise',
          muscles: const ['Calves'],
          equipment: 'Machine',
          isBuiltin: true,
          createdAt: now,
        ),
        'run': CardioExerciseDefinition(
          id: 'run',
          name: 'Outdoor run',
          muscles: const ['Cardio'],
          equipment: 'Other',
          isBuiltin: true,
          createdAt: now,
          isTimed: true,
        ),
      };
      final upper = WorkoutTemplate(
        id: 'w_upper',
        name: 'Upper',
        exercises: const ['Bench press'],
        exerciseIds: const ['bench'],
        targetSets: const [4],
        targetReps: const [6],
      );
      final lower = WorkoutTemplate(
        id: 'w_lower',
        name: 'Lower',
        exercises: const ['Back squat', 'Calf raise', 'Outdoor run'],
        exerciseIds: const ['squat', 'untargeted', 'run'],
        targetSets: const [3, 0, 1],
        targetReps: const [8, 0, 1200],
      );
      final workoutsById = {'w_upper': upper, 'w_lower': lower};

      // Alternating 2-week program: Week 1 has Upper + Lower; Week 2 has Upper only.
      final days = List.generate(14, (i) => ProgramDay(index: i));
      days[0].workoutId = 'w_upper'; // W1 Mon
      days[2].workoutId = 'w_lower'; // W1 Wed
      days[7].workoutId = 'w_upper'; // W2 Mon
      final program = TrainingProgram(
        id: 'p_alt',
        name: 'Alternating',
        days: days,
        updatedAt: now,
      );

      final report = computeProgramVolume(
        program: program,
        workoutsById: workoutsById,
        exercisesById: exercises,
      );

      expect(report.showWeekToggle, isTrue);
      expect(report.untargetedExercises, 1); // Calf raise has 0 target sets (NOT estimated!)
      expect(report.bucketForMuscle('Calves')!.totalSets, 0);
      expect(report.trainingDaysPerWeek, closeTo(1.5, 0.01));
      // W1: 4 (bench) + 3 (squat) = 7; W2: 4 (bench) = 4 -> avg 5.5 sets/wk.
      expect(report.totalWorkingSetsPerWeek, closeTo(5.5, 0.01));
      expect(report.cardioSessionsPerWeek, closeTo(0.5, 0.01));

      // Chest: 4 sets W1 + 4 sets W2 -> 4.0 direct/wk, prescription 4×6.
      final chest = report.bucketForArea('Chest')!;
      expect(chest.directSets, closeTo(4.0, 0.01));
      expect(chest.indirectSets, 0);
      expect(chest.contributions.single.targetLabel, '4×6');

      // Legs: Back squat trains Quads, Glutes, Hamstrings (all Legs).
      // Area counts 3 direct sets once (avg 1.5/wk), NOT double-counting secondary Legs muscles.
      final legs = report.bucketForArea('Legs')!;
      expect(legs.directSets, closeTo(1.5, 0.01));
      expect(legs.indirectSets, 0);

      // Per-muscle breakdown still credits Glutes & Hamstrings with 0.5x each (0.75/wk).
      expect(report.bucketForMuscle('Quads')!.directSets, closeTo(1.5, 0.01));
      expect(report.bucketForMuscle('Glutes')!.indirectSets, closeTo(0.75, 0.01));
      expect(report.bucketForMuscle('Triceps')!.indirectSets, closeTo(2.0, 0.01));

      // When only Week 1 is planned, weekly volume should NOT be halved.
      days[7].workoutId = null;
      final week1Only = computeProgramVolume(
        program: program,
        workoutsById: workoutsById,
        exercisesById: exercises,
      );
      expect(week1Only.effectiveScope, ProgramVolumeScope.week1);
      expect(week1Only.showWeekToggle, isFalse);
      expect(week1Only.totalWorkingSetsPerWeek, closeTo(7.0, 0.01));
      expect(week1Only.bucketForArea('Chest')!.directSets, closeTo(4.0, 0.01));
    });

    testWidgets('Workout builder sets target sets × reps and Program volume reflects them', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final push = Hive.box<Workout>('workouts').get(defaultPplPushId)!;
      expect(push.targetSets, [4, 3, 3, 3, 3]);
      expect(push.targetReps, [6, 10, 8, 12, 12]);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AddWorkoutScreen(workout: push),
                    ),
                  );
                },
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();

      // Tap 4×6 pill on Barbell bench press and pick 5×5 preset.
      expect(find.text('4×6'), findsOneWidget);
      expect(find.text('5 exercises · 16 sets'), findsOneWidget);
      await tester.tap(find.text('4×6'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('5×5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save target'));
      await tester.pumpAndSettle();

      expect(find.text('5×5'), findsOneWidget);
      expect(find.text('5 exercises · 17 sets'), findsOneWidget);
      await tester.tap(find.text('Save workout'));
      await tester.pumpAndSettle();

      expect(push.targetSets.first, 5);
      expect(push.targetReps.first, 5);

      // Program tab volume card now shows the updated 5×5 prescription.
      await tester.pumpWidget(
        const MaterialApp(key: ValueKey('program_view'), home: ProgramScreen()),
      );
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Chest'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Weekly volume'), findsOneWidget);

      await tester.tap(find.text('Chest'));
      await tester.pumpAndSettle();
      expect(find.text('Barbell bench press'), findsOneWidget);
      expect(find.text('5×5'), findsOneWidget);
      expect(find.text('3×10'), findsOneWidget);
    });
  });
}
