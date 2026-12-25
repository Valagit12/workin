import 'package:flutter/material.dart';
import 'package:workin/data/active_workout_store.dart';
import 'package:workin/data/exercise_catalog.dart';
import 'package:workin/data/exercise_stats_store.dart';
import 'package:workin/data/program_store.dart';
import 'package:workin/data/session_store.dart';
import 'package:workin/models/active_workout.dart';
import 'package:workin/models/exercise_definition.dart';
import 'package:workin/models/exercise_log.dart';
import 'package:workin/models/exercise_stats.dart';
import 'package:workin/models/training_program.dart';
import 'package:workin/models/workout_hive_adapters.dart';
import 'package:workin/widgets/workinapp_widget.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'models/workout.dart';
import 'models/workout_result.dart';

const _allBoxNames = [
  'workouts',
  workoutResultsBoxName,
  exerciseDefinitionsBoxName,
  exerciseLogsBoxName,
  trainingProgramsBoxName,
  exerciseStatsBoxName,
  activeWorkoutBoxName,
];

bool _hiveInitialized = false;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WorkinApp());
}

void registerWorkinAdapters() {
  if (!Hive.isAdapterRegistered(0)) {
    Hive.registerAdapter(WorkoutAdapter());
  }
  if (!Hive.isAdapterRegistered(1)) {
    Hive.registerAdapter(WorkoutResultAdapter());
  }
  if (!Hive.isAdapterRegistered(2)) {
    Hive.registerAdapter(ExerciseSetAdapter());
  }
  if (!Hive.isAdapterRegistered(3)) {
    Hive.registerAdapter(RestAdapter());
  }
  if (!Hive.isAdapterRegistered(4)) {
    Hive.registerAdapter(WorkoutBlockAdapter());
  }
  if (!Hive.isAdapterRegistered(5)) {
    Hive.registerAdapter(ExerciseDefinitionAdapter());
  }
  if (!Hive.isAdapterRegistered(6)) {
    Hive.registerAdapter(ExerciseLogAdapter());
  }
  if (!Hive.isAdapterRegistered(7)) {
    Hive.registerAdapter(TrainingProgramAdapter());
  }
  if (!Hive.isAdapterRegistered(8)) {
    Hive.registerAdapter(ProgramDayAdapter());
  }
  if (!Hive.isAdapterRegistered(9)) {
    Hive.registerAdapter(ExerciseStatsAdapter());
  }
  if (!Hive.isAdapterRegistered(10)) {
    Hive.registerAdapter(ActiveWorkoutAdapter());
  }
}

Future<void> openWorkinBoxes() async {
  if (!Hive.isBoxOpen('workouts')) {
    await Hive.openBox<Workout>('workouts');
  }
  if (!Hive.isBoxOpen(workoutResultsBoxName)) {
    await Hive.openBox<WorkoutResult>(workoutResultsBoxName);
  }
  if (!Hive.isBoxOpen(exerciseDefinitionsBoxName)) {
    await Hive.openBox<ExerciseDefinition>(exerciseDefinitionsBoxName);
  }
  if (!Hive.isBoxOpen(exerciseLogsBoxName)) {
    await Hive.openBox<ExerciseLog>(exerciseLogsBoxName);
  }
  if (!Hive.isBoxOpen(trainingProgramsBoxName)) {
    await Hive.openBox<TrainingProgram>(trainingProgramsBoxName);
  }
  if (!Hive.isBoxOpen(exerciseStatsBoxName)) {
    await Hive.openBox<ExerciseStats>(exerciseStatsBoxName);
  }
  if (!Hive.isBoxOpen(activeWorkoutBoxName)) {
    await Hive.openBox<ActiveWorkout>(activeWorkoutBoxName);
  }
}

Future<void> initializeApp({bool skipHiveInit = false}) async {
  final allBoxesOpen = _allBoxNames.every(Hive.isBoxOpen);
  if (allBoxesOpen) return;

  if (!skipHiveInit && !_hiveInitialized) {
    await Hive.initFlutter();
    _hiveInitialized = true;
  }

  registerWorkinAdapters();
  await openWorkinBoxes();

  await migrateLegacySessions();
  await seedExerciseCatalog();
  await seedDefaultTrainingProgram();
  await seedExerciseStatsFromHistoryIfEmpty();
}

Future<void> resetLocalData({bool skipHiveInit = false}) async {
  await Hive.close();
  for (final name in _allBoxNames) {
    await Hive.deleteBoxFromDisk(name);
  }
  await initializeApp(skipHiveInit: skipHiveInit);
}
