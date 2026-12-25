import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/active_workout_store.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../data/program_store.dart';
import '../data/session_store.dart';
import '../data/workout_launcher.dart';
import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/training_program.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import '../widgets/exercise_avatar.dart';
import 'add_workout_screen.dart';
import 'exercise_detail_screen.dart';
import 'workout_history_screen.dart';

/// Workouts tab: program chips across the top (main program first & selected,
/// "All" last), workout blocks with scrollable exercise strips, direct
/// history/edit buttons, preview sheet on tap, and play button to start.
class WorkoutsScreen extends StatefulWidget {
  const WorkoutsScreen({super.key});

  @override
  State<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends State<WorkoutsScreen> {
  String? _selectedProgramId; // null => default to main, 'all' => All

  Future<void> _openNewWorkout() async {
    final created = await Navigator.of(context).push<Workout?>(
      MaterialPageRoute(builder: (_) => const AddWorkoutScreen()),
    );
    if (created != null && mounted) {
      setState(() => _selectedProgramId = 'all');
    }
  }

  Future<void> _editWorkout(Workout workout) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AddWorkoutScreen(workout: workout)),
    );
  }

  Future<void> _openHistory(Workout workout) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WorkoutHistoryScreen(workout: workout)),
    );
  }

  Future<void> _openWorkoutPreview(
    Workout workout,
    DateTime? activeStartedAt,
    WorkoutResult? lastSession,
  ) async {
    final isInProgress = activeStartedAt != null;
    final definitionsBox = exerciseDefinitionsBox();
    final exercises = <ExerciseDefinition>[];
    for (final id in workout.exerciseIds) {
      final ex = definitionsBox.get(id);
      if (ex != null) exercises.add(ex);
    }
    final groups = normalizeSupersetGroups(
      workout.supersetGroups,
      exercises.length,
    );
    final totalSets = workout.totalTargetSets;

    final String? staticWhenLabel;
    if (isInProgress) {
      staticWhenLabel = null;
    } else if (lastSession?.performedAt != null) {
      final rel = formatRelativeDate(lastSession!.performedAt!);
      final lower = (rel == 'Today' || rel == 'Yesterday')
          ? rel.toLowerCase()
          : rel;
      staticWhenLabel = 'Last done $lower';
    } else {
      staticWhenLabel = 'Not done yet';
    }
    final exercisesCountLabel =
        '${exercises.length} ${exercises.length == 1 ? 'exercise' : 'exercises'}${totalSets > 0 ? ' · $totalSets ${totalSets == 1 ? 'set' : 'sets'}' : ''}';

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
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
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
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workout.name,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.6,
                                height: 1.12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: activeStartedAt != null
                                      ? _ElapsedTimerText(
                                          startedAt: activeStartedAt,
                                          suffix: ' · $exercisesCountLabel',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.accent,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        )
                                      : Text(
                                          '$staticWhenLabel · $exercisesCountLabel',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.darkMuted,
                                          ),
                                        ),
                                ),
                              ],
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
                  const SizedBox(height: 14),
                  if (exercises.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No exercises yet.',
                        style: TextStyle(color: AppColors.darkMuted),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: exercises.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final ex = exercises[idx];
                          final g = groups[idx];
                          final pairedWithNext =
                              g != 0 &&
                              idx + 1 < groups.length &&
                              groups[idx + 1] == g;
                          final pairedWithPrev =
                              g != 0 && idx > 0 && groups[idx - 1] == g;
                          final supersetBadge = pairedWithNext
                              ? 'A'
                              : pairedWithPrev
                              ? 'B'
                              : null;
                          final subtitle = ex.notes.trim().isNotEmpty
                              ? ex.notes.trim()
                              : exerciseMetaSubtitle(ex);
                          final targetLabel = formatExerciseTarget(
                            sets: workout.targetSetsFor(ex.id),
                            reps: workout.targetRepsFor(ex.id),
                            isTimed: ex.isTimed,
                            isCardio: ex.isCardio,
                          );

                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              Navigator.of(this.context).push(
                                MaterialPageRoute(
                                  builder: (_) => ExerciseDetailScreen(
                                    exerciseId: ex.id,
                                    onUseExercise: (ctx, item) => launchWorkout(
                                      ctx,
                                      initialExercise: item,
                                    ),
                                  ),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  ExerciseAvatar.fromDefinition(ex, size: 50),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ex.name,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            height: 1.15,
                                          ),
                                        ),
                                        if (subtitle.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            subtitle,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: AppColors.darkMuted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (targetLabel.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.darkSurfaceAlt,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        targetLabel,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.darkInk,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (supersetBadge != null) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.accent.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'SS $supersetBadge',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  AddWorkoutScreen(workout: workout),
                            ),
                          );
                        },
                        child: const Text('Edit'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            launchWorkout(context, template: workout);
                          },
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
                          label: Text(
                            isInProgress ? 'Continue workout' : 'Start workout',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final workoutsBox = Hive.box<Workout>('workouts');
    final programsBox = trainingProgramsBox();
    final resultsBox = workoutResultsBox();
    final activeBox = activeWorkoutBox();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: const Text(
          'Workouts',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.1,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'New workout',
            onPressed: _openNewWorkout,
            icon: const Icon(Icons.add, size: 28, color: AppColors.accent),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<Box<Workout>>(
          valueListenable: workoutsBox.listenable(),
          builder: (context, workoutsBox, _) {
            return ValueListenableBuilder<Box<TrainingProgram>>(
              valueListenable: programsBox.listenable(),
              builder: (context, _, _) {
                return ValueListenableBuilder<Box<WorkoutResult>>(
                  valueListenable: resultsBox.listenable(),
                  builder: (context, _, _) {
                    return ValueListenableBuilder<Box<ActiveWorkout>>(
                      valueListenable: activeBox.listenable(),
                      builder: (context, _, _) {
                        final workouts = workoutsBox.values.toList();
                        if (workouts.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'No saved workouts',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Build one here, or save a live workout when you finish it.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.darkMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                    onPressed: _openNewWorkout,
                                    child: const Text('Create workout'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        List<Workout> workoutsInProgram(TrainingProgram p) {
                          final ids = p.days
                              .map((d) => d.workoutId)
                              .whereType<String>()
                              .toSet();
                          return workouts
                              .where((w) => ids.contains(w.id))
                              .toList();
                        }

                        final programsWithWorkouts = allProgramsSorted()
                            .where((p) => workoutsInProgram(p).isNotEmpty)
                            .toList();

                        TrainingProgram? activeProgram;
                        if (_selectedProgramId != 'all' &&
                            programsWithWorkouts.isNotEmpty) {
                          activeProgram = programsWithWorkouts.firstWhere(
                            (p) => p.id == _selectedProgramId,
                            orElse: () => programsWithWorkouts.first,
                          );
                        }

                        final displayedWorkouts = activeProgram != null
                            ? workoutsInProgram(activeProgram)
                            : workouts;
                        final active = currentActiveWorkout();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (programsWithWorkouts.isNotEmpty)
                              SizedBox(
                                height: 52,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 4,
                                  ),
                                  children: [
                                    for (final p in programsWithWorkouts) ...[
                                      _ProgramFilterChip(
                                        label: p.name,
                                        selected: activeProgram?.id == p.id,
                                        onTap: () => setState(
                                          () => _selectedProgramId = p.id,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    _ProgramFilterChip(
                                      label: 'All',
                                      selected: activeProgram == null,
                                      onTap: () => setState(
                                        () => _selectedProgramId = 'all',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Expanded(
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  12,
                                  20,
                                  28,
                                ),
                                itemCount: displayedWorkouts.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 28),
                                itemBuilder: (context, index) {
                                  final w = displayedWorkouts[index];
                                  final activeStartedAt =
                                      active?.workoutId == w.id
                                      ? active!.startedAt
                                      : null;
                                  final last = latestSessionForWorkout(w.id);
                                  return _SavedWorkoutBlock(
                                    workout: w,
                                    activeStartedAt: activeStartedAt,
                                    lastSession: last,
                                    onPreview: () => _openWorkoutPreview(
                                      w,
                                      activeStartedAt,
                                      last,
                                    ),
                                    onStart: () =>
                                        launchWorkout(context, template: w),
                                    onEdit: () => _editWorkout(w),
                                    onHistory: () => _openHistory(w),
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ProgramFilterChip extends StatelessWidget {
  const _ProgramFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent : AppColors.darkSurfaceAlt,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.lightInk : AppColors.darkInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _NoScrollbarBehavior extends ScrollBehavior {
  const _NoScrollbarBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class _ElapsedTimerText extends StatefulWidget {
  const _ElapsedTimerText({
    required this.startedAt,
    required this.style,
    this.suffix = '',
  });

  final DateTime startedAt;
  final TextStyle style;
  final String suffix;

  @override
  State<_ElapsedTimerText> createState() => _ElapsedTimerTextState();
}

class _ElapsedTimerTextState extends State<_ElapsedTimerText> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      '${formatElapsedSince(widget.startedAt)}${widget.suffix}',
      style: widget.style,
    );
  }
}

class _SavedWorkoutBlock extends StatelessWidget {
  const _SavedWorkoutBlock({
    required this.workout,
    required this.activeStartedAt,
    required this.lastSession,
    required this.onPreview,
    required this.onStart,
    required this.onEdit,
    required this.onHistory,
  });

  final Workout workout;
  final DateTime? activeStartedAt;
  final WorkoutResult? lastSession;
  final VoidCallback onPreview;
  final VoidCallback onStart;
  final VoidCallback onEdit;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final isInProgress = activeStartedAt != null;
    final definitionsBox = exerciseDefinitionsBox();
    final exercises = <ExerciseDefinition>[];
    for (final id in workout.exerciseIds) {
      final ex = definitionsBox.get(id);
      if (ex != null) exercises.add(ex);
    }

    final String? whenLabel;
    if (isInProgress) {
      whenLabel = null;
    } else if (lastSession?.performedAt != null) {
      final rel = formatRelativeDate(lastSession!.performedAt!);
      final lower = (rel == 'Today' || rel == 'Yesterday')
          ? rel.toLowerCase()
          : rel;
      whenLabel = 'Last done $lower';
    } else {
      whenLabel = 'Not done yet';
    }

    final avatarStrip = SizedBox(
      height: 56,
      child: exercises.isEmpty
          ? Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.darkSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'No exercises yet',
                style: TextStyle(color: AppColors.darkMuted, fontSize: 13),
              ),
            )
          : ScrollConfiguration(
              behavior: const _NoScrollbarBehavior(),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: exercises.length,
                separatorBuilder: (_, _) => const SizedBox(width: 4),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: onPreview,
                  child: ExerciseAvatar.fromDefinition(
                    exercises[i],
                    size: 56,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
    );

    return Container(
      padding: isInProgress
          ? const EdgeInsets.fromLTRB(14, 12, 14, 14)
          : EdgeInsets.zero,
      decoration: isInProgress
          ? BoxDecoration(
              color: AppColors.darkSurface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.65),
                width: 1.5,
              ),
            )
          : null,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: onPreview,
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 92),
                      child: Text(
                        workout.name,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          height: 1.12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (activeStartedAt != null)
                      _ElapsedTimerText(
                        startedAt: activeStartedAt!,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )
                    else
                      Text(
                        whenLabel!,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.darkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: avatarStrip),
                  const SizedBox(width: 12),
                  Tooltip(
                    message: isInProgress
                        ? 'Continue ${workout.name}'
                        : 'Start ${workout.name}',
                    child: Material(
                      color: isInProgress
                          ? AppColors.accent
                          : AppColors.darkSurfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        onTap: onStart,
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            Icons.play_arrow_rounded,
                            color: isInProgress
                                ? AppColors.lightInk
                                : AppColors.accent,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: -6,
            right: -8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Past sessions for ${workout.name}',
                  onPressed: onHistory,
                  icon: const Icon(
                    Icons.history_rounded,
                    color: AppColors.darkMuted,
                  ),
                ),
                IconButton(
                  tooltip: 'Edit ${workout.name}',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.darkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
