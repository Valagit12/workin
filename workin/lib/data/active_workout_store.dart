import 'package:hive/hive.dart';

import '../models/active_workout.dart';

const activeWorkoutBoxName = 'active_workout';
const _currentActiveWorkoutKey = 'current';

Box<ActiveWorkout> activeWorkoutBox() {
  return Hive.box<ActiveWorkout>(activeWorkoutBoxName);
}

ActiveWorkout? currentActiveWorkout() {
  if (!Hive.isBoxOpen(activeWorkoutBoxName)) return null;
  return activeWorkoutBox().get(_currentActiveWorkoutKey);
}

Future<void> saveActiveWorkout(ActiveWorkout active) async {
  await activeWorkoutBox().put(_currentActiveWorkoutKey, active);
}

Future<void> clearActiveWorkout() async {
  if (!Hive.isBoxOpen(activeWorkoutBoxName)) return;
  await activeWorkoutBox().delete(_currentActiveWorkoutKey);
}

/// Formats the elapsed duration since [startedAt] as `MM:SS` or `H:MM:SS`.
String formatElapsedSince(DateTime startedAt, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(startedAt);
  final totalSecs = diff.isNegative ? 0 : diff.inSeconds;
  final hours = totalSecs ~/ 3600;
  final mins = (totalSecs % 3600) ~/ 60;
  final secs = totalSecs % 60;
  final mm = mins.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:$mm:$ss';
  return '$mm:$ss';
}
