import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/active_workout_store.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../data/session_store.dart';
import '../models/exercise_definition.dart';
import '../models/exercise_log.dart';
import '../widgets/exercise_about.dart';
import 'exercise_form_screen.dart';

/// One exercise on its own page: what it is, what was lifted before, and a
/// button to train it.
class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({
    super.key,
    required this.exerciseId,
    this.onUseExercise,
  });

  final String exerciseId;

  /// Called to start a workout with the exercise, or to go to it in the open
  /// one.
  final void Function(BuildContext context, ExerciseDefinition exercise)?
  onUseExercise;

  Future<void> _edit(BuildContext context, ExerciseDefinition exercise) async {
    final saved = await Navigator.of(context).push<ExerciseDefinition?>(
      MaterialPageRoute(builder: (_) => ExerciseFormScreen(existing: exercise)),
    );
    // Editing can branch off a new exercise, which then takes this page.
    if (saved == null || saved.id == exercise.id || !context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(
          exerciseId: saved.id,
          onUseExercise: onUseExercise,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        exerciseDefinitionsBox().listenable(),
        workoutResultsBox().listenable(),
        Hive.box<ExerciseLog>(exerciseLogsBoxName).listenable(),
        activeWorkoutBox().listenable(),
      ]),
      builder: (context, _) {
        final exercise = exerciseDefinitionsBox().get(exerciseId);
        if (exercise == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Exercise not found.')),
          );
        }
        final onUse = onUseExercise;
        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: 'Edit exercise',
                onPressed: () => _edit(context, exercise),
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Text(
                exercise.name,
                style: const TextStyle(
                  fontSize: 27,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 16),
              ExerciseAbout(
                exercise: exercise,
                sessions: historySessionsForExercise(exercise),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: exercise.archived
                ? FilledButton(
                    onPressed: () => restoreExercise(exercise),
                    child: const Text('Restore from archive'),
                  )
                : FilledButton(
                    onPressed: onUse == null
                        ? null
                        : () => onUse(context, exercise),
                    child: Text(_useLabel(exercise)),
                  ),
          ),
        );
      },
    );
  }

  static String _useLabel(ExerciseDefinition exercise) {
    final active = currentActiveWorkout();
    if (active == null) return 'Start workout';
    return active.exerciseIds.contains(exercise.id)
        ? 'Go to ${active.name}'
        : 'Add to ${active.name}';
  }
}
