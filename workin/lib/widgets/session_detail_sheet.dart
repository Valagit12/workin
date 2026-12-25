import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../data/session_store.dart';
import '../data/workout_launcher.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import '../screens/exercise_detail_screen.dart';
import 'exercise_avatar.dart';

/// Resolves the ordered unique exercises logged in [result].
List<ExerciseDefinition> exercisesInSession(WorkoutResult result) {
  final box = exerciseDefinitionsBox();
  final seen = <String>{};
  final list = <ExerciseDefinition>[];
  for (final set in result.workout.whereType<ExerciseSet>()) {
    ExerciseDefinition? ex;
    if (set.exerciseId.isNotEmpty) {
      ex = box.get(set.exerciseId);
    }
    ex ??= findExerciseByName(set.exercise);
    if (ex != null && seen.add(ex.id)) {
      list.add(ex);
    }
  }
  return list;
}

/// Titles an unnamed workout session as the calendar date it was done.
String sessionDisplayTitle(WorkoutResult result) {
  final raw = result.name.trim();
  if (raw.isNotEmpty && raw != 'Live workout') return raw;
  return result.performedAt != null
      ? formatCalendarDate(result.performedAt!)
      : 'Workout';
}

/// Shows the session details bottom sheet with per-exercise cards, numbered
/// sets with rests reported directly between them, and "Delete session".
Future<void> showSessionDetailSheet(
  BuildContext context, {
  required dynamic boxKey,
  required WorkoutResult result,
}) async {
  final exercises = exercisesInSession(result);
  final title = sessionDisplayTitle(result);

  List<WorkoutObject> entriesFor(ExerciseDefinition ex) {
    final normalized = normalizeExerciseName(ex.name);
    final partnerId = result.exerciseIds.isNotEmpty
        ? supersetPartnerOf(ex.id, result.exerciseIds, result.supersetGroups)
        : null;
    return exerciseTimeline(
      result.workout,
      isExercise: (set) => set.exerciseId.isNotEmpty
          ? set.exerciseId == ex.id
          : normalizeExerciseName(set.exercise) == normalized,
      isPartner: (set) => partnerId != null && set.exerciseId == partnerId,
    );
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.darkBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.6,
                          height: 1.12,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: exercises.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final ex = exercises[i];
                      return _SessionExerciseCard(
                        exercise: ex,
                        entries: entriesFor(ex),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ExerciseDetailScreen(
                                exerciseId: ex.id,
                                onUseExercise: (ctx, item) =>
                                    launchWorkout(ctx, initialExercise: item),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await deleteWorkoutSession(boxKey);
                    },
                    child: Text(
                      'Delete session',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SessionExerciseCard extends StatelessWidget {
  const _SessionExerciseCard({
    required this.exercise,
    required this.entries,
    required this.onTap,
  });

  final ExerciseDefinition exercise;
  final List<WorkoutObject> entries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    var setNumber = 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.darkBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                ExerciseAvatar.fromDefinition(
                  exercise,
                  size: 40,
                  borderRadius: BorderRadius.circular(11),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    exercise.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.darkMuted,
                ),
              ],
            ),
          ),
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: AppColors.darkBorder),
            const SizedBox(height: 6),
            for (final entry in entries)
              switch (entry) {
                final Rest rest => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      const SizedBox(width: 34),
                      const Icon(
                        Icons.timer_outlined,
                        size: 13,
                        color: AppColors.darkMuted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${formatClock(rest.duration)} rest',
                        semanticsLabel:
                            '${formatDurationCompact(rest.duration)} rest',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Divider(height: 1, color: AppColors.darkBorder),
                      ),
                    ],
                  ),
                ),
                final ExerciseSet set => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.darkSurfaceAlt,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '${++setNumber}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: AppColors.darkMuted,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          formatSetShort(set),
                          semanticsLabel: formatCompactSet(set),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (set.rpe > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.darkSurfaceAlt,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            'RPE ${formatWorkoutNumber(set.rpe)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.darkMuted,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _ => const SizedBox.shrink(),
              },
          ],
        ],
      ),
    );
  }
}
