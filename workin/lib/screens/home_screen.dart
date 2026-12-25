import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/active_workout_store.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../data/session_store.dart';
import '../data/workout_launcher.dart';
import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import '../widgets/exercise_avatar.dart';
import '../widgets/session_detail_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  DateTime? _selectedDay;

  DateTime _dayStart(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  Future<void> _chooseSavedWorkout(List<Workout> workouts) async {
    if (workouts.length == 1) {
      await launchWorkout(context, template: workouts.first);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Track a workout',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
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
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final workout in workouts)
                        InkWell(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            launchWorkout(context, template: workout);
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: AppColors.darkSurfaceAlt,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: AppColors.accent,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        workout.name,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${workout.exerciseIds.length} ${workout.exerciseIds.length == 1 ? 'exercise' : 'exercises'}',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: AppColors.darkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAllPastWorkouts(
    List<MapEntry<dynamic, WorkoutResult>> allSessions,
  ) async {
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
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Past workouts',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: allSessions.length,
                      separatorBuilder: (_, _) =>
                          const Divider(color: AppColors.darkBorder),
                      itemBuilder: (context, index) {
                        final entry = allSessions[index];
                        final r = entry.value;
                        final title = sessionDisplayTitle(r);
                        final when = r.performedAt != null
                            ? formatSessionDate(r.performedAt!)
                            : '';
                        return InkWell(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            showSessionDetailSheet(
                              this.context,
                              boxKey: entry.key,
                              result: r,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (when.isNotEmpty && when != title) ...[
                                  const SizedBox(width: 12),
                                  Text(
                                    when,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.darkMuted,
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
    final resultsBox = workoutResultsBox();
    final activeBox = activeWorkoutBox();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: const Text(
          AppStrings.homeTitle,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.1,
          ),
        ),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<Box<ActiveWorkout>>(
          valueListenable: activeBox.listenable(),
          builder: (context, _, _) {
            return ValueListenableBuilder<Box<Workout>>(
              valueListenable: workoutsBox.listenable(),
              builder: (context, workoutsBox, _) {
                return ValueListenableBuilder<Box<WorkoutResult>>(
                  valueListenable: resultsBox.listenable(),
                  builder: (context, _, _) {
                    final active = currentActiveWorkout();
                    final workouts = workoutsBox.values.toList();
                    final allSessions = sessionsSortedNewestFirst();

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      children: [
                        // Primary lime start / continue CTA.
                        _MainStartButton(
                          title: active != null
                              ? (active.isLive
                                  ? 'Continue workout'
                                  : 'Continue ${active.name}')
                              : 'Start workout',
                          subtitle: active == null
                              ? 'Choose exercises as you go'
                              : null,
                          activeStartedAt: active?.startedAt,
                          onTap: () {
                            if (active != null) {
                              resumeActiveWorkout(context);
                            } else {
                              launchWorkout(context);
                            }
                          },
                        ),
                        if (active == null && workouts.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _SavedWorkoutLauncherCard(
                            workouts: workouts,
                            onTap: () => _chooseSavedWorkout(workouts),
                          ),
                        ],
                        const SizedBox(height: 24),
                        _LastWorkoutsSection(
                          allSessions: allSessions,
                          selectedDay: _selectedDay,
                          dayStart: _dayStart,
                          onSelectDay: (day) =>
                              setState(() => _selectedDay = day),
                          onSeeAll: () => _showAllPastWorkouts(allSessions),
                          onTapSession: (entry) => showSessionDetailSheet(
                            context,
                            boxKey: entry.key,
                            result: entry.value,
                          ),
                        ),
                      ],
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

class _MainStartButton extends StatefulWidget {
  const _MainStartButton({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.activeStartedAt,
  });

  final String title;
  final String? subtitle;
  final DateTime? activeStartedAt;
  final VoidCallback onTap;

  @override
  State<_MainStartButton> createState() => _MainStartButtonState();
}

class _MainStartButtonState extends State<_MainStartButton> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _MainStartButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.activeStartedAt == null) != (widget.activeStartedAt == null)) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.activeStartedAt != null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final startedAt = widget.activeStartedAt;
    final subtitleText = startedAt != null
        ? formatElapsedSince(startedAt)
        : (widget.subtitle ?? '');

    return Material(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: AppColors.lightInk,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.4,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      style: const TextStyle(
                        color: AppColors.lightInk,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(
                Icons.play_arrow_rounded,
                color: AppColors.lightInk,
                size: 32,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedWorkoutLauncherCard extends StatelessWidget {
  const _SavedWorkoutLauncherCard({
    required this.workouts,
    required this.onTap,
  });

  final List<Workout> workouts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final definitionsBox = exerciseDefinitionsBox();
    final previewExercises = <ExerciseDefinition>[];
    final seenIds = <String>{};
    for (final w in workouts) {
      for (final id in w.exerciseIds) {
        if (!seenIds.add(id)) continue;
        final ex = definitionsBox.get(id);
        if (ex != null) {
          previewExercises.add(ex);
          break;
        }
      }
      if (previewExercises.length >= 3) break;
    }

    final names = workouts.take(3).map((w) => w.name).toList();
    final extra = workouts.length - names.length;
    final subtitle = extra > 0
        ? '${names.join(' · ')} +$extra'
        : names.join(' · ');

    const avatarSize = 36.0;
    const overlapStep = 22.0;
    final stackWidth = previewExercises.isEmpty
        ? 42.0
        : avatarSize + (previewExercises.length - 1) * overlapStep;

    return Material(
      color: AppColors.darkSurface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.darkBorder),
          ),
          child: Row(
            children: [
              SizedBox(
                width: stackWidth,
                height: 40,
                child: previewExercises.isEmpty
                    ? Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.darkSurfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.fitness_center_rounded,
                          color: AppColors.accent,
                          size: 20,
                        ),
                      )
                    : Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.centerLeft,
                        children: [
                          for (var i = previewExercises.length - 1; i >= 0; i--)
                            Positioned(
                              left: i * overlapStep,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.darkSurface,
                                    width: 2,
                                  ),
                                ),
                                child: ExerciseAvatar.fromDefinition(
                                  previewExercises[i],
                                  size: avatarSize - 4,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Use a saved workout',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LastWorkoutsSection extends StatelessWidget {
  const _LastWorkoutsSection({
    required this.allSessions,
    required this.selectedDay,
    required this.dayStart,
    required this.onSelectDay,
    required this.onSeeAll,
    required this.onTapSession,
  });

  final List<MapEntry<dynamic, WorkoutResult>> allSessions;
  final DateTime? selectedDay;
  final DateTime Function(DateTime) dayStart;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onSeeAll;
  final ValueChanged<MapEntry<dynamic, WorkoutResult>> onTapSession;

  static const _shortWeekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    if (allSessions.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Last workouts',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          SizedBox(height: 10),
          Text(
            'Workouts you finish will appear here.',
            style: TextStyle(color: AppColors.darkMuted),
          ),
        ],
      );
    }

    final today = dayStart(DateTime.now());
    final days = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day - (6 - i)),
    );

    List<MapEntry<dynamic, WorkoutResult>> sessionsOn(DateTime day) {
      return allSessions.where((e) {
        final dt = e.value.performedAt;
        if (dt == null) return false;
        return dayStart(dt) == day;
      }).toList();
    }

    final latestDate = allSessions.first.value.performedAt;
    final fallbackDay = latestDate != null ? dayStart(latestDate) : today;
    final activeDay =
        (selectedDay != null &&
            days.contains(selectedDay) &&
            sessionsOn(selectedDay!).isNotEmpty)
        ? selectedDay!
        : fallbackDay;

    final daySessions = sessionsOn(activeDay);
    final displayedSessions = daySessions.isNotEmpty
        ? daySessions
        : [allSessions.first];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Last workouts',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.darkMuted,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text(
                'See all',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final day in days)
              Expanded(
                child: _DayCircle(
                  weekday: _shortWeekdays[day.weekday - 1],
                  dayNumber: day.day,
                  trained: sessionsOn(day).isNotEmpty,
                  selected: day == activeDay,
                  onTap: sessionsOn(day).isNotEmpty
                      ? () => onSelectDay(day)
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final entry in displayedSessions)
          _SelectedDayWorkoutSummary(
            result: entry.value,
            onTap: () => onTapSession(entry),
          ),
      ],
    );
  }
}

class _DayCircle extends StatelessWidget {
  const _DayCircle({
    required this.weekday,
    required this.dayNumber,
    required this.trained,
    required this.selected,
    required this.onTap,
  });

  final String weekday;
  final int dayNumber;
  final bool trained;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? AppColors.accent
        : trained
        ? AppColors.darkSurfaceAlt
        : Colors.transparent;
    final fg = selected
        ? AppColors.lightInk
        : trained
        ? AppColors.darkInk
        : AppColors.darkMuted;

    final child = Column(
      children: [
        Text(
          weekday,
          style: const TextStyle(fontSize: 12, color: AppColors.darkMuted),
        ),
        const SizedBox(height: 6),
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Text(
            '$dayNumber',
            style: TextStyle(
              fontSize: 15,
              fontWeight: trained ? FontWeight.w800 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ],
    );

    if (onTap == null) return child;
    return Semantics(
      button: true,
      selected: selected,
      label: '$weekday $dayNumber',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: child,
        ),
      ),
    );
  }
}

class _SelectedDayWorkoutSummary extends StatelessWidget {
  const _SelectedDayWorkoutSummary({
    required this.result,
    required this.onTap,
  });

  final WorkoutResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final exercises = exercisesInSession(result);
    final shown = exercises.take(3).toList();
    final extra = exercises.length - shown.length;
    final title = sessionDisplayTitle(result);
    final when = result.performedAt != null
        ? formatSessionDate(result.performedAt!)
        : '';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                height: 1.12,
              ),
            ),
            if (when.isNotEmpty && when != title) ...[
              const SizedBox(height: 2),
              Text(
                when,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.darkMuted,
                ),
              ),
            ],
            for (final ex in shown) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  ExerciseAvatar.fromDefinition(ex, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      ex.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (extra > 0) ...[
              const SizedBox(height: 6),
              Text(
                'and $extra more',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.darkMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
