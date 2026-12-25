import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import '../data/session_store.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import '../widgets/session_detail_sheet.dart';

/// Past sessions list for a saved workout template. Each session card shows
/// the workout name and its date (`Today`, `Yesterday`, or calendar date).
/// Tapping a card opens the full session breakdown sheet.
class WorkoutHistoryScreen extends StatelessWidget {
  const WorkoutHistoryScreen({super.key, required this.workout});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final box = workoutResultsBox();

    return Scaffold(
      appBar: AppBar(title: Text(workout.name)),
      body: SafeArea(
        child: ValueListenableBuilder<Box<WorkoutResult>>(
          valueListenable: box.listenable(),
          builder: (context, _, _) {
            final results = sessionsForWorkout(workout.id);

            if (results.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 26,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 36,
                          color: AppColors.darkMuted,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No sessions yet',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Finish this workout once and your past sessions will show up here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.darkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = results[index];
                return _PastSessionCard(
                  result: entry.value,
                  onTap: () => showSessionDetailSheet(
                    context,
                    boxKey: entry.key,
                    result: entry.value,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _PastSessionCard extends StatelessWidget {
  const _PastSessionCard({required this.result, required this.onTap});

  final WorkoutResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = sessionDisplayTitle(result);
    final dateLabel = result.performedAt != null
        ? formatSessionDate(result.performedAt!)
        : null;
    final showDate = dateLabel != null && dateLabel != title;

    return Material(
      color: AppColors.darkSurface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.darkBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (showDate) ...[
                      const SizedBox(height: 3),
                      Text(
                        dateLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.darkMuted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
