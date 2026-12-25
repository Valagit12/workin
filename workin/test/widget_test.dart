import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:workin/data/active_workout_store.dart';
import 'package:workin/data/exercise_catalog.dart';
import 'package:workin/data/exercise_stats_store.dart';
import 'package:workin/data/exercise_store.dart';
import 'package:workin/data/program_store.dart';
import 'package:workin/data/session_store.dart';
import 'package:workin/main.dart';
import 'package:workin/models/active_workout.dart';
import 'package:workin/models/exercise_definition.dart';
import 'package:workin/models/exercise_log.dart';
import 'package:workin/models/exercise_stats.dart';
import 'package:workin/models/training_program.dart';
import 'package:workin/models/workout.dart';
import 'package:workin/models/workout_result.dart';
import 'package:workin/screens/exercise_detail_screen.dart';
import 'package:workin/screens/program_screen.dart';
import 'package:workin/screens/workout_history_screen.dart';
import 'package:workin/widgets/session_detail_sheet.dart';
import 'package:workin/widgets/workinapp_widget.dart';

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
    await seedExerciseStatsFromHistoryIfEmpty();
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

  testWidgets('renders the redesigned Home dashboard and navigation tabs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const WorkinApp());
    await tester.pumpAndSettle();

    expect(find.text('Training Hub'), findsOneWidget);
    expect(find.text('Start workout'), findsOneWidget);
    expect(find.text('Choose exercises as you go'), findsOneWidget);
    expect(find.text('Last workouts'), findsOneWidget);
    expect(find.text('Workouts you finish will appear here.'), findsOneWidget);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Workouts'), findsOneWidget);
    expect(find.text('Program'), findsOneWidget);
    expect(find.text('Exercises'), findsOneWidget);
  });

  testWidgets('Home 7-day strip shows trained day workout and lets user tap days', (
    WidgetTester tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10);
    final twoDaysAgo = today.subtract(const Duration(days: 2));

    await saveWorkoutSession(
      workoutId: 'w-push',
      name: 'Push Day',
      performedAt: today,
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
    await saveWorkoutSession(
      workoutId: 'w-legs',
      name: 'Leg Day',
      performedAt: twoDaysAgo,
      entries: const [
        StrengthExerciseSet(
          reps: 5,
          weight: 100,
          exercise: 'Back squat',
          exerciseId: 'builtin_back_squat',
          rpe: 8,
        ),
      ],
    );

    await tester.pumpWidget(const WorkinApp());
    await tester.pumpAndSettle();

    // Latest trained day is selected by default.
    expect(find.text('Push Day'), findsOneWidget);
    expect(find.text('Barbell bench press'), findsOneWidget);

    // Tap the earlier trained day in the 7-day strip.
    await tester.tap(find.text('${twoDaysAgo.day}').first);
    await tester.pumpAndSettle();

    expect(find.text('Leg Day'), findsOneWidget);
    expect(find.text('Back squat'), findsOneWidget);
  });

  testWidgets('renders the two-week program map on Program tab', (
    WidgetTester tester,
  ) async {
    await Hive.box<Workout>('workouts').put(
      'w-push',
      WorkoutTemplate(
        id: 'w-push',
        name: 'Push Day',
        exercises: ['Barbell bench press'],
        exerciseIds: ['builtin_barbell_bench_press'],
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: ProgramScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Push Pull Legs'), findsOneWidget);
    expect(find.text('All programs'), findsOneWidget);
    expect(find.text('Push'), findsWidgets);
    expect(find.text('Pull'), findsWidgets);
    expect(find.text('Legs'), findsWidgets);
    expect(find.text('Week 1'), findsOneWidget);
    expect(find.text('Week 2'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('Sun'), findsOneWidget);
  });

  testWidgets('shows startup error screen when initialization fails', (
    WidgetTester tester,
  ) async {
    final completer = Completer<void>();
    await tester.pumpWidget(WorkinApp(initFuture: completer.future));
    completer.completeError(StateError('corrupted box'));
    await tester.pumpAndSettle();

    expect(find.text('Could not open local data'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Reset local data'), findsOneWidget);
  });

  testWidgets('rebuilds exercise stats when deleting a session from Past sessions', (
    WidgetTester tester,
  ) async {
    final workout = WorkoutTemplate(
      id: 'w-stats',
      name: 'Bench Day',
      exercises: ['Barbell bench press'],
      exerciseIds: ['builtin_barbell_bench_press'],
    );
    await Hive.box<Workout>('workouts').put(workout.id, workout);
    await saveWorkoutSession(
      workoutId: workout.id,
      name: workout.name,
      performedAt: DateTime.now(),
      entries: const [
        StrengthExerciseSet(
          reps: 5,
          weight: 100,
          exercise: 'Barbell bench press',
          exerciseId: 'builtin_barbell_bench_press',
          rpe: 8,
        ),
      ],
    );

    expect(
      exerciseStatsBox().get('builtin_barbell_bench_press')?.bestWeight,
      100,
    );

    await tester.pumpWidget(
      MaterialApp(home: WorkoutHistoryScreen(workout: workout)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bench Day'), findsWidgets);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Barbell bench press'), findsNothing);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Barbell bench press'), findsOneWidget);
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();

    expect(exerciseStatsBox().get('builtin_barbell_bench_press'), isNull);
  });

  testWidgets('shows legacy standalone ExerciseLog history on ExerciseDetailScreen', (
    WidgetTester tester,
  ) async {
    final running = exerciseDefinitionsBox().get('builtin_running')!;
    await Hive.box<ExerciseLog>(exerciseLogsBoxName).add(
      CardioExerciseLog(
        id: 'legacy-cardio-1',
        exerciseId: running.id,
        exerciseNameSnapshot: running.name,
        performedAt: DateTime.now(),
        duration: const Duration(minutes: 25),
        distance: 5,
        notes: 'Easy morning run',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: ExerciseDetailScreen(exerciseId: running.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Outdoor run'), findsOneWidget);
    expect(find.text('25:00 · 5'), findsOneWidget);
    expect(find.text('Easy morning run'), findsOneWidget);
  });

  test('round-trips Workout and WorkoutResult adapters to disk', () async {
    final tempDir = await Directory.systemTemp.createTemp('workin_disk_test_');
    try {
      final box = await Hive.openBox<WorkoutResult>(
        'disk_roundtrip_results',
        path: tempDir.path,
      );
      await box.add(
        WorkoutSessionResult(
          id: newSessionId(),
          workoutId: 'w1',
          name: 'Full Body',
          performedAt: DateTime(2026, 6, 20),
          workout: const [
            StrengthExerciseSet(
              reps: 10,
              weight: 80,
              exercise: 'Back squat',
              exerciseId: 'builtin_back_squat',
              rpe: 7.5,
            ),
            TimedRest(duration: Duration(seconds: 90)),
            TimedExerciseSet(
              duration: Duration(seconds: 45),
              exercise: 'Plank',
              exerciseId: 'builtin_plank',
              rpe: 8,
            ),
          ],
        ),
      );
      await box.close();

      final reopened = await Hive.openBox<WorkoutResult>(
        'disk_roundtrip_results',
        path: tempDir.path,
      );
      expect(reopened.length, 1);
      final loaded = reopened.getAt(0)!;
      expect(loaded.name, 'Full Body');
      expect(loaded.workoutId, 'w1');
      expect(loaded.workout.length, 3);
      expect((loaded.workout[0] as StrengthExerciseSet).weight, 80);
      expect((loaded.workout[1] as Rest).duration, const Duration(seconds: 90));
      expect(
        (loaded.workout[2] as TimedExerciseSet).duration,
        const Duration(seconds: 45),
      );
      await reopened.close();
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  testWidgets('renders all four redesigned tabs cleanly at 360px phone width', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const WorkinApp());
    await tester.pumpAndSettle();

    expect(find.text('Training Hub'), findsOneWidget);

    await tester.tap(find.text('Workouts'));
    await tester.pumpAndSettle();
    expect(find.text('Push'), findsWidgets);

    await tester.tap(find.text('Program'));
    await tester.pumpAndSettle();
    expect(find.text('Push Pull Legs'), findsWidgets);

    await tester.tap(find.text('Exercises'));
    await tester.pumpAndSettle();
    expect(find.text('Muscles'), findsOneWidget);
    expect(find.text('Equipment'), findsOneWidget);
  });

  test('unnamed workout titles default to date and session dates avoid relative days ago', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12);
    final yesterday = today.subtract(const Duration(days: 1));
    final fiveDaysAgo = today.subtract(const Duration(days: 5));

    expect(formatSessionDate(today), 'Today');
    expect(formatSessionDate(yesterday), 'Yesterday');
    expect(formatSessionDate(fiveDaysAgo), formatCalendarDate(fiveDaysAgo));
    expect(formatSessionDate(fiveDaysAgo), isNot(contains('days ago')));

    final unnamed = WorkoutSessionResult(
      id: 's-unnamed',
      name: '',
      performedAt: fiveDaysAgo,
      workout: const [],
    );
    expect(sessionDisplayTitle(unnamed), formatCalendarDate(fiveDaysAgo));
  });
}
