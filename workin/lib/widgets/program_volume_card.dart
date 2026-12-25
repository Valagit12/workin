import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/program_volume.dart';
import '../data/saved_workout_store.dart';
import '../models/training_program.dart';
import '../screens/add_workout_screen.dart';
import 'exercise_avatar.dart';
import 'muscle_body_chooser.dart';

enum _VolumeGrouping { areas, muscles }

/// Weekly training volume breakdown shown on the Program planner screen.
/// Displays a front/back muscle heatmap and direct + secondary weekly set bars
/// so users can spot under- or over-programmed muscle groups while planning.
class ProgramVolumeCard extends StatefulWidget {
  const ProgramVolumeCard({super.key, required this.program});

  final TrainingProgram program;

  @override
  State<ProgramVolumeCard> createState() => _ProgramVolumeCardState();
}

class _ProgramVolumeCardState extends State<ProgramVolumeCard> {
  _VolumeGrouping _grouping = _VolumeGrouping.areas;
  ProgramVolumeScope _scope = ProgramVolumeScope.average;
  bool _showUntrainedMuscles = false;

  void _openBucketDetail(VolumeBucket bucket, ProgramVolumeReport report) {
    HapticFeedback.selectionClick();
    final exercisesBox = exerciseDefinitionsBox();
    final periodUnit = report.effectiveScope == ProgramVolumeScope.average
        ? 'sets / wk'
        : 'sets (${report.effectiveScope.shortLabel})';

    showModalBottomSheet<void>(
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
              maxHeight: MediaQuery.sizeOf(context).height * 0.78,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bucket.name,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              bucket.totalSets <= 0
                                  ? 'No sets planned'
                                  : _breakdownSubtitle(bucket, periodUnit),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.darkMuted,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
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
                  if (bucket.contributions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'None of the scheduled workouts train this yet.',
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.darkMuted,
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: bucket.contributions.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: AppColors.darkBorder),
                        itemBuilder: (context, index) {
                          final item = bucket.contributions[index];
                          final ex = exercisesBox.get(item.exerciseId);
                          final workout = savedWorkout(item.workoutId);
                          final roleLabel = item.isDirect
                              ? 'Primary'
                              : 'Secondary · 0.5×';
                          final daysText = item.dayLabels.join(', ');
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: workout == null
                                ? null
                                : () {
                                    Navigator.of(sheetContext).pop();
                                    Navigator.of(this.context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            AddWorkoutScreen(workout: workout),
                                      ),
                                    );
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  if (ex != null) ...[
                                    ExerciseAvatar.fromDefinition(ex, size: 40),
                                    const SizedBox(width: 12),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.exerciseName,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${item.workoutName} · $daysText · $roleLabel',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: AppColors.darkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '+${formatVolumeSets(item.setsPerWeek)}',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: item.isDirect
                                              ? AppColors.accent
                                              : AppColors.accent.withValues(
                                                  alpha: 0.72,
                                                ),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      if (item.targetLabel.isNotEmpty)
                                        Text(
                                          item.targetLabel,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.darkMuted,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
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

  String _breakdownSubtitle(VolumeBucket bucket, String unit) {
    final total = formatVolumeSets(bucket.totalSets);
    if (bucket.directSets > 0 && bucket.indirectSets > 0) {
      return '$total $unit (${formatVolumeSets(bucket.directSets)} direct + ${formatVolumeSets(bucket.indirectSets)} secondary)';
    }
    if (bucket.directSets > 0) {
      return '$total $unit (all direct)';
    }
    return '$total $unit (secondary only)';
  }

  String _summaryLine(ProgramVolumeReport report) {
    final daysStr = formatVolumeSets(report.trainingDaysPerWeek);
    final setsStr = formatVolumeSets(report.totalWorkingSetsPerWeek);
    final dayWord = report.trainingDaysPerWeek == 1 ? 'day' : 'days';
    final scopeSuffix = switch (report.effectiveScope) {
      ProgramVolumeScope.average => '/wk',
      ProgramVolumeScope.week1 => ' in wk 1',
      ProgramVolumeScope.week2 => ' in wk 2',
    };
    final parts = <String>[
      '$daysStr $dayWord$scopeSuffix',
      '$setsStr sets$scopeSuffix',
      if (report.cardioSessionsPerWeek > 0)
        '${formatVolumeSets(report.cardioSessionsPerWeek)} cardio',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final report = computeProgramVolumeFromBoxes(
      widget.program,
      requestedScope: _scope,
    );
    if (!report.hasPlannedWorkouts) return const SizedBox.shrink();

    final isAreas = _grouping == _VolumeGrouping.areas;
    final allBuckets = isAreas ? report.areas : report.muscles;
    final trainedMuscles = isAreas
        ? allBuckets
        : allBuckets.where((b) => b.totalSets > 0).toList();
    final untrainedMuscles = isAreas
        ? const <VolumeBucket>[]
        : allBuckets
              .where((b) => b.totalSets <= 0 && b.name != 'Full body')
              .toList();

    final visibleBuckets = isAreas
        ? allBuckets
        : (_showUntrainedMuscles
              ? [...trainedMuscles, ...untrainedMuscles]
              : trainedMuscles);

    final maxBucketSets = allBuckets.fold<double>(
      0,
      (best, b) => math.max(best, b.totalSets),
    );
    // Keep a sensible minimum visual scale (12 sets/wk) so a 3-set muscle
    // doesn't look maxed out when it's the only thing scheduled so far.
    final barScaleMax = math.max(maxBucketSets, 12.0);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Areas/Muscles switcher.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Weekly volume',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _summaryLine(report),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkMuted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _CompactSegmentedToggle<_VolumeGrouping>(
                value: _grouping,
                options: const [
                  (_VolumeGrouping.areas, 'Areas'),
                  (_VolumeGrouping.muscles, 'Muscles'),
                ],
                onChanged: (next) {
                  HapticFeedback.selectionClick();
                  setState(() => _grouping = next);
                },
              ),
            ],
          ),

          // Week 1 / Week 2 / Avg selector only when the two weeks differ.
          if (report.showWeekToggle) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: _CompactSegmentedToggle<ProgramVolumeScope>(
                value: _scope,
                options: const [
                  (ProgramVolumeScope.average, 'Avg'),
                  (ProgramVolumeScope.week1, 'Wk 1'),
                  (ProgramVolumeScope.week2, 'Wk 2'),
                ],
                onChanged: (next) {
                  HapticFeedback.selectionClick();
                  setState(() => _scope = next);
                },
              ),
            ),
          ],

          // Front + Back muscle volume heatmap.
          if (report.totalWorkingSetsPerWeek > 0) ...[
            const SizedBox(height: 16),
            Center(
              child: MuscleVolumeMap(
                intensities: report.muscleIntensities,
                height: 146,
                onTapMuscle: (muscle) {
                  final bucket = report.bucketForMuscle(muscle);
                  if (bucket != null) {
                    _openBucketDetail(bucket, report);
                  }
                },
              ),
            ),
            const SizedBox(height: 14),
          ] else
            const SizedBox(height: 12),

          // Horizontal stacked bars (Direct + Secondary 0.5x).
          if (visibleBuckets.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Add strength exercises to see per-muscle volume.',
                style: TextStyle(fontSize: 14, color: AppColors.darkMuted),
              ),
            )
          else ...[
            for (var i = 0; i < visibleBuckets.length; i++) ...[
              _VolumeBarRow(
                bucket: visibleBuckets[i],
                scaleMax: barScaleMax,
                onTap: () => _openBucketDetail(visibleBuckets[i], report),
              ),
              if (i != visibleBuckets.length - 1) const SizedBox(height: 6),
            ],
          ],

          if (!isAreas && untrainedMuscles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(
                    () => _showUntrainedMuscles = !_showUntrainedMuscles,
                  );
                },
                child: Text(
                  _showUntrainedMuscles
                      ? 'Hide untrained'
                      : 'Show untrained (${untrainedMuscles.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkMuted,
                  ),
                ),
              ),
            ),
          ],

          // Legend.
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.darkBorder),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _LegendDot(color: AppColors.accent, label: 'Direct'),
              _LegendDot(
                color: AppColors.accent.withValues(alpha: 0.42),
                label: 'Secondary (0.5×)',
              ),
            ],
          ),
          if (report.untargetedExercises > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${report.untargetedExercises} ${report.untargetedExercises == 1 ? 'exercise has' : 'exercises have'} no target sets yet. Edit the workout to set them.',
              style: const TextStyle(
                fontSize: 12,
                height: 1.3,
                color: AppColors.darkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactSegmentedToggle<T> extends StatelessWidget {
  const _CompactSegmentedToggle({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.darkSurfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (optionValue, label) in options)
            GestureDetector(
              onTap: optionValue == value ? null : () => onChanged(optionValue),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: optionValue == value
                      ? AppColors.accent
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: optionValue == value
                        ? AppColors.lightInk
                        : AppColors.darkMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VolumeBarRow extends StatelessWidget {
  const _VolumeBarRow({
    required this.bucket,
    required this.scaleMax,
    required this.onTap,
  });

  final VolumeBucket bucket;
  final double scaleMax;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = bucket.totalSets;
    final directRatio = (bucket.directSets / scaleMax).clamp(0.0, 1.0);
    final indirectRatio = (bucket.indirectSets / scaleMax).clamp(
      0.0,
      1.0 - directRatio,
    );
    final isEmpty = total <= 0;

    return Semantics(
      button: true,
      label: '${bucket.name}: ${formatVolumeSets(total)} sets per week',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        bucket.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isEmpty
                              ? FontWeight.w600
                              : FontWeight.w800,
                          color: isEmpty
                              ? AppColors.darkMuted
                              : AppColors.darkInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatVolumeSets(total),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: isEmpty ? AppColors.darkMuted : AppColors.darkInk,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'sets',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkMuted.withValues(
                          alpha: isEmpty ? 0.65 : 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 8,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final trackW = constraints.maxWidth;
                        final directW = trackW * directRatio;
                        final indirectW = trackW * indirectRatio;
                        return Stack(
                          children: [
                            Container(
                              width: trackW,
                              color: AppColors.darkSurfaceAlt,
                            ),
                            if (directW > 0)
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                width: directW,
                                child: Container(color: AppColors.accent),
                              ),
                            if (indirectW > 0)
                              Positioned(
                                left: directW,
                                top: 0,
                                bottom: 0,
                                width: indirectW,
                                child: Container(
                                  color: AppColors.accent.withValues(
                                    alpha: 0.42,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.darkMuted,
          ),
        ),
      ],
    );
  }
}
