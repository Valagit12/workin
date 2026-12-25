import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/program_store.dart';
import '../models/training_program.dart';
import '../models/workout.dart';
import '../widgets/program_volume_card.dart';
import 'add_workout_screen.dart';
import 'all_programs_screen.dart';

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _longDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Program tab: opens directly on the main program as a clean two-week map
/// (Mon–Sun × Week 1 / Week 2). For planning only, not for starting workouts.
class ProgramScreen extends StatelessWidget {
  const ProgramScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Box<TrainingProgram>>(
      valueListenable: trainingProgramsBox().listenable(),
      builder: (context, _, _) {
        final main = mainTrainingProgram();
        if (main == null) {
          return const AllProgramsScreen(isTabRoot: true);
        }
        return ProgramPlanScreen(programId: main.id, isTabRoot: true);
      },
    );
  }
}

/// Two-week map for a specific program — used both as the Program tab root
/// (main program) and when pushed from All programs or "Add to a program".
class ProgramPlanScreen extends StatefulWidget {
  const ProgramPlanScreen({
    super.key,
    required this.programId,
    this.isTabRoot = false,
    this.placingWorkoutId,
  });

  final String programId;
  final bool isTabRoot;
  final String? placingWorkoutId;

  @override
  State<ProgramPlanScreen> createState() => _ProgramPlanScreenState();
}

class _ProgramPlanScreenState extends State<ProgramPlanScreen> {
  late String? _placingWorkoutId = widget.placingWorkoutId;

  String _dayDisplayName(ProgramDay day, Box<Workout> workoutsBox) {
    if (day.workoutId != null && day.workoutId!.isNotEmpty) {
      return workoutsBox.get(day.workoutId)?.name ?? day.focus.trim();
    }
    return day.focus.trim();
  }

  Future<void> _onTapDay(
    TrainingProgram program,
    int dayIndex,
    Box<Workout> workoutsBox,
  ) async {
    normalizedTrainingProgram(program);
    final day = program.days[dayIndex];

    // Placement mode ("Add to a program"): tap toggles the workout on/off that day.
    if (_placingWorkoutId != null) {
      final placingWorkout = workoutsBox.get(_placingWorkoutId);
      if (placingWorkout != null) {
        if (day.workoutId == placingWorkout.id) {
          await setProgramDayWorkout(program.id, dayIndex, null);
        } else {
          await setProgramDayWorkout(program.id, dayIndex, placingWorkout.id);
        }
        return;
      }
    }

    final workouts = workoutsBox.values.toList();
    final weekNum = dayIndex < 7 ? 1 : 2;
    final dayLabel = _longDays[dayIndex % 7];
    final currentWorkoutId = day.workoutId;
    final isRest = day.isRest;

    final selected = await showModalBottomSheet<String>(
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
                          '$dayLabel, week $weekNum',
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
                  const SizedBox(height: 6),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final w in workouts)
                          _DayChoiceRow(
                            label: w.name,
                            trailingText: w.totalTargetSets > 0
                                ? '${w.totalTargetSets} sets'
                                : null,
                            selected: currentWorkoutId == w.id,
                            onTap: () => Navigator.of(sheetContext).pop(w.id),
                          ),
                        _DayChoiceRow(
                          label: 'Rest day',
                          selected: isRest,
                          onTap: () =>
                              Navigator.of(sheetContext).pop('__rest__'),
                        ),
                        InkWell(
                          onTap: () =>
                              Navigator.of(sheetContext).pop('__new__'),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 54),
                            child: const Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'New workout',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                ),
                                Icon(Icons.add, color: AppColors.accent),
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
          ),
        );
      },
    );

    if (!mounted || selected == null) return;

    if (selected == '__new__') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AddWorkoutScreen(
            assignToProgramId: program.id,
            assignToDayIndex: dayIndex,
          ),
        ),
      );
      return;
    }

    if (selected == '__rest__') {
      await setProgramDayWorkout(program.id, dayIndex, null);
    } else {
      await setProgramDayWorkout(program.id, dayIndex, selected);
    }
  }

  Future<void> _copyWeek1ToWeek2(TrainingProgram program) async {
    normalizedTrainingProgram(program);
    for (var i = 0; i < 7; i++) {
      program.days[i + 7].workoutId = program.days[i].workoutId;
      program.days[i + 7].focus = program.days[i].focus;
    }
    program.updatedAt = DateTime.now();
    await program.save();
  }

  Future<void> _openProgramMenu(TrainingProgram program) async {
    final choice = await showModalBottomSheet<String>(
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
                        program.name,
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
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => Navigator.of(sheetContext).pop('rename'),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    alignment: Alignment.centerLeft,
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.darkBorder),
                      ),
                    ),
                    child: const Text(
                      'Rename',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 54),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Delete',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || choice == null) return;

    if (choice == 'rename') {
      final newName = await showProgramNameSheet(
        context,
        title: 'Rename program',
        initialName: program.name,
        confirmLabel: 'Save',
      );
      if (newName != null && newName.trim().isNotEmpty) {
        await renameTrainingProgram(program.id, newName);
      }
    } else if (choice == 'delete') {
      await deleteTrainingProgram(program.id);
      if (!mounted) return;
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final programsBox = trainingProgramsBox();
    final workoutsBox = Hive.box<Workout>('workouts');
    final listenables = <Listenable>[
      programsBox.listenable(),
      workoutsBox.listenable(),
      if (Hive.isBoxOpen(exerciseDefinitionsBoxName))
        exerciseDefinitionsBox().listenable(),
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final program =
            programsBox.get(widget.programId) ?? mainTrainingProgram();
            if (program == null) {
              return Scaffold(
                appBar: AppBar(title: const Text('Program')),
                body: const Center(child: Text('No program found.')),
              );
            }

            normalizedTrainingProgram(program);
            final workouts = workoutsBox.values.toList();
            final placingWorkout = _placingWorkoutId != null
                ? workoutsBox.get(_placingWorkoutId)
                : null;
            final week1Planned = program.days
                .take(7)
                .any((d) => _dayDisplayName(d, workoutsBox).isNotEmpty);
            final week2Planned = program.days
                .skip(7)
                .take(7)
                .any((d) => _dayDisplayName(d, workoutsBox).isNotEmpty);

            return Scaffold(
              appBar: widget.isTabRoot
                  ? AppBar(
                      toolbarHeight: 76,
                      titleSpacing: 20,
                      title: Text(
                        program.name,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.0,
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const AllProgramsScreen(),
                              ),
                            );
                          },
                          child: const Text(
                            'All programs',
                            style: TextStyle(
                              color: AppColors.darkMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    )
                  : AppBar(
                      title: Text(program.name),
                      actions: [
                        IconButton(
                          tooltip: 'More for ${program.name}',
                          onPressed: () => _openProgramMenu(program),
                          icon: const Icon(
                            Icons.more_horiz_rounded,
                            color: AppColors.darkMuted,
                          ),
                        ),
                      ],
                    ),
              body: SafeArea(
                child: workouts.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'No workouts to plan yet',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Create a workout first, then choose its days here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.darkMuted),
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const AddWorkoutScreen(),
                                    ),
                                  );
                                },
                                child: const Text('Create workout'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                8,
                                20,
                                24,
                              ),
                              children: [
                                if (placingWorkout != null) ...[
                                  Text.rich(
                                    TextSpan(
                                      text: 'Tap the days for ',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        color: AppColors.darkMuted,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: placingWorkout.name,
                                          style: const TextStyle(
                                            color: AppColors.darkInk,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const TextSpan(text: '.'),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                // Week 1 / Week 2 header row.
                                const Row(
                                  children: [
                                    SizedBox(width: 40),
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          left: 2,
                                          bottom: 6,
                                        ),
                                        child: Text(
                                          'Week 1',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 6),
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          left: 2,
                                          bottom: 6,
                                        ),
                                        child: Text(
                                          'Week 2',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                // Mon–Sun rows across Week 1 and Week 2.
                                for (var i = 0; i < 7; i++) ...[
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SizedBox(
                                          width: 40,
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              _shortDays[i],
                                              style: const TextStyle(
                                                fontSize: 14,
                                                color: AppColors.darkMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: _ProgramDayTile(
                                            label: _dayDisplayName(
                                              program.days[i],
                                              workoutsBox,
                                            ),
                                            semanticLabel:
                                                'Week 1, ${_longDays[i]}: ${_dayDisplayName(program.days[i], workoutsBox).isEmpty ? 'rest' : _dayDisplayName(program.days[i], workoutsBox)}',
                                            onTap: () => _onTapDay(
                                              program,
                                              i,
                                              workoutsBox,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: _ProgramDayTile(
                                            label: _dayDisplayName(
                                              program.days[i + 7],
                                              workoutsBox,
                                            ),
                                            semanticLabel:
                                                'Week 2, ${_longDays[i]}: ${_dayDisplayName(program.days[i + 7], workoutsBox).isEmpty ? 'rest' : _dayDisplayName(program.days[i + 7], workoutsBox)}',
                                            onTap: () => _onTapDay(
                                              program,
                                              i + 7,
                                              workoutsBox,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                if (placingWorkout == null &&
                                    week1Planned &&
                                    !week2Planned) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _copyWeek1ToWeek2(program),
                                    child: const Text(
                                      'Make week 2 the same',
                                    ),
                                  ),
                                ],
                                if (!widget.isTabRoot &&
                                    placingWorkout == null &&
                                    !program.isMain) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: () async {
                                      await setMainTrainingProgram(program.id);
                                      if (!context.mounted) return;
                                      Navigator.of(context).popUntil(
                                        (route) => route.isFirst,
                                      );
                                    },
                                    child: const Text(
                                      'Make this my main program',
                                    ),
                                  ),
                                ],
                                if (week1Planned || week2Planned) ...[
                                  const SizedBox(height: 20),
                                  ProgramVolumeCard(program: program),
                                ],
                              ],
                            ),
                          ),
                          if (placingWorkout != null)
                            Container(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                10,
                                20,
                                16,
                              ),
                              width: double.infinity,
                              color: AppColors.darkBackground,
                              child: FilledButton(
                                onPressed: () {
                                  if (widget.isTabRoot) {
                                    setState(() => _placingWorkoutId = null);
                                  } else {
                                    Navigator.of(context).pop();
                                  }
                                },
                                child: const Text('Done'),
                              ),
                            ),
                        ],
                      ),
              ),
            );
      },
    );
  }
}

class _ProgramDayTile extends StatelessWidget {
  const _ProgramDayTile({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final planned = label.isNotEmpty;

    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: planned ? AppColors.accent : AppColors.darkSurface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.15,
                color: planned ? AppColors.lightInk : AppColors.darkInk,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayChoiceRow extends StatelessWidget {
  const _DayChoiceRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailingText,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.darkBorder)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.accent : AppColors.darkInk,
                ),
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Text(
                trailingText!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_rounded, color: AppColors.accent),
            ],
          ],
        ),
      ),
    );
  }
}
