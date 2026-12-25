import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:workin/data/active_workout_store.dart';
import 'package:workin/data/exercise_catalog.dart';
import 'package:workin/data/session_store.dart';
import 'package:workin/data/workout_logging.dart';
import 'package:workin/main.dart';
import 'package:workin/models/active_workout.dart';
import 'package:workin/models/exercise_definition.dart';
import 'package:workin/models/exercise_log.dart';
import 'package:workin/models/exercise_stats.dart';
import 'package:workin/models/training_program.dart';
import 'package:workin/models/workout.dart';
import 'package:workin/models/workout_result.dart';
import 'package:workin/screens/live_workout_screen.dart';
import 'package:workin/widgets/value_wheel.dart';

const bench = 'builtin_barbell_bench_press';
const curl = 'builtin_biceps_curl';
const run = 'builtin_running';

ExerciseDefinition exercise(String id) => exerciseDefinitionsBox().get(id)!;

StrengthExerciseSet lift(String id, double weight, double reps) =>
    StrengthExerciseSet(
      reps: reps,
      weight: weight,
      exercise: exercise(id).name,
      exerciseId: id,
      rpe: 0,
    );

TimedRest rest(int seconds) => TimedRest(duration: Duration(seconds: seconds));

ActiveWorkout workout(List<String> ids, {List<int>? groups}) => ActiveWorkout(
  sessionId: newSessionId(),
  name: 'Live workout',
  exerciseIds: ids,
  supersetGroups: groups ?? List.filled(ids.length, 0),
  startedAt: DateTime.now(),
);

Future<void> saveLastWeek(
  List<WorkoutObject> entries, {
  List<String> ids = const [bench],
  List<int> groups = const [0],
  int daysAgo = 7,
}) => saveWorkoutSession(
  name: 'Push',
  entries: entries,
  performedAt: DateTime.now().subtract(Duration(days: daysAgo)),
  exerciseIds: ids,
  supersetGroups: groups,
);

/// Entries as short text: `bench 100×5`, `rest 120`.
List<String> summary(ActiveWorkout active) => [
  for (final entry in active.entries)
    switch (entry) {
      final Rest rest => 'rest ${rest.duration.inSeconds}',
      final StrengthExerciseSet set =>
        '${set.exerciseId == bench ? 'bench' : 'curl'} '
            '${formatWorkoutNumber(set.weight)}×${formatWorkoutNumber(set.reps)}',
      _ => '$entry',
    },
];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerWorkinAdapters();
    final empty = Uint8List(0);
    await Hive.openBox<Workout>('workouts', bytes: empty);
    await Hive.openBox<WorkoutResult>(workoutResultsBoxName, bytes: empty);
    await Hive.openBox<ExerciseDefinition>(
      exerciseDefinitionsBoxName,
      bytes: empty,
    );
    await Hive.openBox<ExerciseLog>(exerciseLogsBoxName, bytes: empty);
    await Hive.openBox<TrainingProgram>('training_programs', bytes: empty);
    await Hive.openBox<ExerciseStats>('exercise_stats', bytes: empty);
    await Hive.openBox<ActiveWorkout>(activeWorkoutBoxName, bytes: empty);
    await seedExerciseCatalog();
  });

  tearDown(() async {
    await Hive.box<Workout>('workouts').clear();
    await workoutResultsBox().clear();
    await activeWorkoutBox().clear();
  });

  tearDownAll(Hive.close);

  group('what the next set starts from', () {
    late final last = [lift(bench, 100, 5), lift(bench, 105, 3)];

    test('follows last time set by set while today matches it', () async {
      expect(startingSet(today: [], lastTime: last), last[0]);
      expect(
        startingSet(today: [lift(bench, 100, 5)], lastTime: last),
        last[1],
      );
    });

    test('repeats the set just done once today differs or runs longer', () {
      final heavier = lift(bench, 110, 5);
      expect(startingSet(today: [heavier], lastTime: last), heavier);
      final third = lift(bench, 105, 3);
      expect(startingSet(today: [last[0], third], lastTime: last), third);
      expect(startingSet(today: [], lastTime: []), isNull);
    });

    test('a hand-picked switch to time survives a refill', () {
      final draft = SetDraft.forExercise(exercise(bench));
      refreshDraft(draft, today: [], lastTime: last);
      expect((draft.weight, draft.reps), (100, 5));
      draft
        ..timed = true
        ..filledAt = null;
      refreshDraft(draft, today: [], lastTime: last);
      expect((draft.timed, draft.seconds), (true, 30));
    });
  });

  group('rest between sets', () {
    test('carries over from the last session with more than one set', () async {
      await saveLastWeek([lift(bench, 100, 5), rest(120), lift(bench, 100, 5)]);
      await saveLastWeek([lift(bench, 100, 5)], daysAgo: 2);
      final active = workout([bench]);
      expect(restBetweenSets(active, bench), const Duration(minutes: 2));

      logSet(active, lift(bench, 100, 5));
      logSet(active, lift(bench, 100, 5));
      expect(summary(active), ['bench 100×5', 'rest 120', 'bench 100×5']);
    });

    test('"No rest" chosen today beats last time', () async {
      await saveLastWeek([lift(bench, 100, 5), rest(120), lift(bench, 100, 5)]);
      final active = workout([bench]);
      setRestBetweenSets(active, bench, Duration.zero);
      logSet(active, lift(bench, 100, 5));
      logSet(active, lift(bench, 100, 5));
      expect(summary(active), ['bench 100×5', 'bench 100×5']);
    });

    test('a superset rests once per round and shares the choice', () {
      final active = workout([bench, curl], groups: [1, 1]);
      setRestBetweenSets(active, curl, const Duration(seconds: 90));
      expect(restBetweenSets(active, bench), const Duration(seconds: 90));
      for (var round = 0; round < 2; round++) {
        logSet(active, lift(bench, 100, 5));
        logSet(active, lift(curl, 15, 10));
      }
      expect(summary(active), [
        'bench 100×5',
        'curl 15×10',
        'rest 90',
        'bench 100×5',
        'curl 15×10',
      ]);
    });

    test('undoing or removing a set takes its rest with it', () {
      final active = workout([bench]);
      setRestBetweenSets(active, bench, const Duration(seconds: 60));
      logSet(active, lift(bench, 100, 5));
      logSet(active, lift(bench, 105, 5));
      logSet(active, lift(bench, 110, 5));

      final undone = undoLastSet(active) as StrengthExerciseSet;
      expect(undone.weight, 110);
      expect(summary(active), ['bench 100×5', 'rest 60', 'bench 105×5']);

      removeEntry(active, 0);
      expect(summary(active), ['bench 105×5']);
      undoLastSet(active);
      expect(active.entries, isEmpty);
      expect(undoLastSet(active), isNull);
    });
  });

  test('substituting keeps logged sets, and undo leaves them alone', () {
    final active = workout([bench]);
    logSet(active, lift(bench, 100, 5));
    substituteExercise(active, bench, curl);
    expect(active.exerciseIds, [curl]);
    expect(setsLoggedFor(active, bench), hasLength(1));
    expect(canUndoSet(active), isFalse);
    expect(undoLastSet(active), isNull);
    expect(active.entries, hasLength(1));
  });

  group('supersets', () {
    test('pairing brings the partner alongside, and breaking splits it', () {
      final active = workout([bench, run, curl]);
      pairSuperset(active, bench, curl);
      expect(active.pages, [
        [bench, curl],
        [run],
      ]);
      breakSuperset(active, curl);
      expect(active.pages, [
        [bench],
        [curl],
        [run],
      ]);
    });

    test('pairing with someone new frees the old partner', () {
      final active = workout([bench, curl, run], groups: [1, 1, 0]);
      pairSuperset(active, bench, run);
      expect(active.pages, [
        [bench, run],
        [curl],
      ]);
    });

    test('remembers the last partner unless it is busy or archived', () async {
      await saveLastWeek(
        [lift(bench, 100, 5), lift(curl, 15, 10)],
        ids: [bench, curl],
        groups: [1, 1],
      );
      expect(lastSupersetPartner(workout([bench]), exercise(bench)), curl);
      expect(
        lastSupersetPartner(
          workout([bench, curl, run], groups: [0, 1, 1]),
          exercise(bench),
        ),
        isNull,
      );
      exercise(curl).archived = true;
      addTearDown(() => exercise(curl).archived = false);
      expect(lastSupersetPartner(workout([bench]), exercise(bench)), isNull);
    });
  });

  test('a best set must beat every earlier one', () async {
    await saveLastWeek([lift(bench, 100, 5)]);
    final past = pastSessionsFor(exercise(bench));
    final heavier = lift(bench, 105, 3);
    expect(isNewBest(heavier, earlierToday: [], past: past), isTrue);
    expect(isNewBest(heavier, earlierToday: [heavier], past: past), isFalse);
    expect(
      isNewBest(lift(bench, 100, 5), earlierToday: [], past: past),
      isFalse,
    );
    expect(isNewBest(heavier, earlierToday: [], past: []), isFalse);
  });

  test('wheels reach past the current value and keep odd ones', () {
    final values = wheelValues(from: 0, to: 500, step: 2.5, current: 21.25);
    expect(values.sublist(7, 11), [17.5, 20, 21.25, 22.5]);
    expect(wheelValues(from: 1, to: 100, step: 1, current: 95).last, 115);
    expect(
      wheelValues(from: 0, to: 50, step: 0.1, current: 0.3),
      hasLength(501),
    );
    expect(formatWorkoutNumber(21.25), '21.25');
    expect(formatWorkoutNumber(22.5), '22.5');
  });

  group('logging screen on a small phone', () {
    Future<ActiveWorkout> open(
      WidgetTester tester,
      List<String> ids, {
      List<int>? groups,
    }) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final active = workout(ids, groups: groups);
      await saveActiveWorkout(active);
      await tester.pumpWidget(const MaterialApp(home: LiveWorkoutScreen()));
      await tester.pumpAndSettle();
      return active;
    }

    Future<void> press(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }

    testWidgets('repeats last time in one tap per set', (tester) async {
      await saveLastWeek([
        lift(bench, 115, 20),
        rest(120),
        lift(bench, 120, 15),
      ]);
      final active = await open(tester, [bench]);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scroll.position.maxScrollExtent, 0, reason: 'fits the screen');

      await press(tester, 'Log set');
      await press(tester, 'Log set');
      expect(summary(active), ['bench 115×20', 'rest 120', 'bench 120×15']);
      expect(find.text('2:00'), findsOneWidget);
    });

    testWidgets('spinning a wheel changes what is logged', (tester) async {
      final active = await open(tester, [bench]);
      const row = ValueWheel.rowHeight;
      await tester.drag(find.byType(ValueWheel).first, const Offset(0, -row));
      await tester.pumpAndSettle();
      // Tapping the row above the middle brings it there.
      final reps = tester.getCenter(find.byType(ValueWheel).last);
      await tester.tapAt(reps - const Offset(0, row));
      await tester.pumpAndSettle();
      await press(tester, 'Log set');
      expect(summary(active), ['bench 22.5×7']);
    });

    testWidgets('undo is always there and puts the set back on the wheels', (
      tester,
    ) async {
      final active = await open(tester, [bench, curl]);
      IconButton undoButton() => tester.widget(
        find.ancestor(
          of: find.byIcon(Icons.undo),
          matching: find.byType(IconButton),
        ),
      );
      expect(undoButton().onPressed, isNull);

      expect(find.byTooltip('Next exercise'), findsNothing);
      await press(tester, 'Log set');
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text(exercise(curl).name), findsOneWidget);
      await press(tester, 'Undo last set');
      expect(active.entries, isEmpty);
      expect(find.text(exercise(bench).name), findsOneWidget);
      expect(undoButton().onPressed, isNull);
    });

    testWidgets('a superset alternates and ignores a stray second tap', (
      tester,
    ) async {
      final active = await open(tester, [bench, curl], groups: [1, 1]);
      await tester.tap(find.byTooltip('Log set'));
      await tester.pump();
      await tester.tap(find.byTooltip('Log set'));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(summary(active), ['bench 20×8']);
      expect(find.text(exercise(curl).name), findsOneWidget);

      await press(tester, 'Log set');
      expect(summary(active), hasLength(2));
      expect(find.text(exercise(bench).name), findsOneWidget);
    });

    testWidgets('a logged set can be fixed or removed', (tester) async {
      final active = await open(tester, [bench]);
      await press(tester, 'Log set');
      await tester.tap(find.text('20×8'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('More weight'));
      await tester.tap(find.bySemanticsLabel('Less reps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(summary(active), ['bench 22.5×7']);

      await tester.tap(find.text('22.5×7'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(active.entries, isEmpty);
    });

    testWidgets('effort applies to one set only', (tester) async {
      final active = await open(tester, [bench]);
      await tester.tap(find.text('Add RPE'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('8.5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await press(tester, 'Log set');
      await press(tester, 'Log set');
      expect(setsLoggedFor(active, bench).map((set) => set.rpe), [8.5, 0]);
    });

    testWidgets('more options sets rest & superset, while exercise dropdown stays compact', (
      tester,
    ) async {
      await saveLastWeek(
        [lift(bench, 100, 5), lift(curl, 15, 10)],
        ids: [bench, curl],
        groups: [1, 1],
      );
      final active = await open(tester, [bench, run]);

      // Dropdown shows compact history without Progress, session count, or Rest/Superset.
      await tester.tap(find.text(exercise(bench).name));
      await tester.pumpAndSettle();
      expect(find.text('History'), findsOneWidget);
      expect(find.text('100×5'), findsNWidgets(2));
      expect(find.text('Progress'), findsNothing);
      expect(find.text('1 session'), findsNothing);
      expect(find.text('Rest between sets'), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Rest and Superset live in More options (⋯).
      await press(tester, 'More options');
      expect(find.text('Rest'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      await tester.tap(find.text('Rest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1:30'));
      await tester.pumpAndSettle();
      expect(restBetweenSets(active, bench), const Duration(seconds: 90));

      await press(tester, 'More options');
      expect(find.text('1:30'), findsOneWidget);
      await tester.tap(find.text('Superset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Superset with ${exercise(curl).name}'));
      await tester.pumpAndSettle();
      expect(active.pages.first, [bench, curl]);

      await press(tester, 'More options');
      await tester.tap(find.text('Superset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Break superset'));
      await tester.pumpAndSettle();
      expect(active.pages, [
        [bench],
        [curl],
        [run],
      ]);
    });

    testWidgets('substituting can be undone', (tester) async {
      final active = await open(tester, [bench]);
      await press(tester, 'Log set');
      await press(tester, 'More options');
      await tester.tap(find.text('Substitute'));
      await tester.pumpAndSettle();
      expect(find.text('Substitute chest exercise'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'push-up');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push-up').last);
      await tester.pumpAndSettle();
      expect(active.exerciseIds, ['builtin_push_up']);
      expect(
        find.text('Substituted. 1 set stays on ${exercise(bench).name}'),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(active.exerciseIds, [bench]);
    });

    testWidgets('finishing keeps sets, pairs and a repeatable workout', (
      tester,
    ) async {
      await open(tester, [bench, curl, run], groups: [1, 1, 0]);
      await press(tester, 'Log set');
      await press(tester, 'Log set');

      // Closing and reopening the app picks up where it stopped.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const MaterialApp(home: LiveWorkoutScreen()));
      await tester.pumpAndSettle();
      expect(find.text('20×8'), findsOneWidget);

      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Morning mix');
      await tester.tap(find.text('Save it so I can repeat it'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
      await tester.pumpAndSettle();

      expect(currentActiveWorkout(), isNull);
      final session = workoutResultsBox().values.single;
      expect(session.name, 'Morning mix');
      expect(session.exerciseIds, [bench, curl]);
      expect(session.supersetGroups, [1, 1]);
      final saved = Hive.box<Workout>('workouts').get(session.workoutId)!;
      expect(saved.exerciseIds, [bench, curl]);
      expect(saved.supersetGroups, [1, 1]);
    });

    testWidgets('cardio logs time, with an optional distance', (tester) async {
      final active = await open(tester, [run]);
      await press(tester, 'More options');
      await tester.tap(find.text('Distance'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ValueWheel).last,
        const Offset(0, -ValueWheel.rowHeight),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await press(tester, 'Log set');
      final set = active.entries.single as TimedExerciseSet;
      expect(set.duration, const Duration(minutes: 20));
      expect(set.distance, 0.1);
    });
  });
}
