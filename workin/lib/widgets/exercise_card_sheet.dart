import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/exercise_catalog.dart';
import '../data/workout_logging.dart';
import '../models/exercise_definition.dart';
import '../screens/exercise_form_screen.dart';
import 'app_sheet.dart';
import 'exercise_about.dart';

/// Quick in-workout peek at an exercise: muscles, equipment, setup notes, and
/// compressed past history (no progression graph or workout controls).
Future<void> showExerciseCard(BuildContext context, String exerciseId) =>
    showAppSheet<void>(
      context,
      builder: (_) => _ExerciseCard(exerciseId: exerciseId),
    );

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.exerciseId});

  final String exerciseId;

  Future<void> _edit(BuildContext context, ExerciseDefinition exercise) =>
      Navigator.of(context).push<ExerciseDefinition?>(
        MaterialPageRoute(
          builder: (_) => ExerciseFormScreen(existing: exercise),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: exerciseDefinitionsBox().listenable(),
      builder: (context, _) {
        final exercise = exerciseDefinitionsBox().get(exerciseId);
        if (exercise == null) return const SizedBox.shrink();

        return AppSheet(
          title: exercise.name,
          actions: [
            IconButton(
              tooltip: 'Edit exercise',
              onPressed: () => _edit(context, exercise),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
          child: ExerciseAbout(
            exercise: exercise,
            sessions: pastSessionsFor(exercise),
            showProgression: false,
            showSessionCount: false,
            compactHistory: true,
          ),
        );
      },
    );
  }
}
