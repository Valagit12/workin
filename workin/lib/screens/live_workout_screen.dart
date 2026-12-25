import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/active_workout_store.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../data/saved_workout_store.dart';
import '../data/workout_logging.dart';
import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import '../widgets/app_sheet.dart';
import '../widgets/change_set_sheet.dart';
import '../widgets/choice_grid_sheet.dart';
import '../widgets/exercise_avatar.dart';
import '../widgets/exercise_card_sheet.dart';
import '../widgets/exercise_picker_sheet.dart';
import '../widgets/finish_workout_sheet.dart';
import '../widgets/set_options_sheet.dart';
import '../widgets/set_pills.dart';
import '../widgets/value_wheel.dart';
import '../widgets/workout_strip.dart';

/// Logs the open workout, whether it started empty or from a saved one. Every
/// change is saved right away, so an unfinished workout survives closing the
/// app.
class LiveWorkoutScreen extends StatefulWidget {
  const LiveWorkoutScreen({super.key, this.initialExerciseId});

  final String? initialExerciseId;

  @override
  State<LiveWorkoutScreen> createState() => _LiveWorkoutScreenState();
}

class _LiveWorkoutScreenState extends State<LiveWorkoutScreen> {
  late String? _currentId = widget.initialExerciseId;
  final Map<String, SetDraft> _drafts = {};
  PageController? _pageController;
  int? _animatingToPage;

  /// Runs briefly after a set is logged. A superset moves to the other exercise
  /// then, so a stray second tap would log a set there.
  Timer? _settling;

  @override
  void dispose() {
    _settling?.cancel();
    _pageController?.dispose();
    super.dispose();
  }

  PageController _controllerFor(int initialPage) {
    return _pageController ??= PageController(initialPage: initialPage);
  }

  void _syncPageController(int targetIndex) {
    final controller = _pageController;
    if (controller == null || !controller.hasClients) return;
    final settledPage = controller.page?.round();
    if (settledPage == targetIndex || _animatingToPage == targetIndex) return;
    _animatingToPage = targetIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) {
        _animatingToPage = null;
        return;
      }
      final current = controller.page?.round();
      if (current == targetIndex) {
        _animatingToPage = null;
        return;
      }
      controller
          .animateToPage(
            targetIndex,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (_animatingToPage == targetIndex) {
              _animatingToPage = null;
            }
          });
    });
  }

  void _show(String exerciseId) => setState(() => _currentId = exerciseId);

  SetDraft _draftFor(ActiveWorkout active, ExerciseDefinition exercise) {
    final plan = savedWorkout(active.workoutId);
    final draft = _drafts.putIfAbsent(
      exercise.id,
      () => SetDraft.forExercise(
        exercise,
        targetReps: plan?.targetRepsFor(exercise.id) ?? 0,
      ),
    );
    refreshDraft(
      draft,
      today: setsLoggedFor(active, exercise.id),
      lastTime: _lastTime(exercise),
    );
    return draft;
  }

  List<ExerciseSet> _lastTime(ExerciseDefinition exercise) =>
      pastSessionsFor(exercise).firstOrNull?.sets ?? const [];

  bool _isDone(ActiveWorkout active, String exerciseId) {
    final exercise = exerciseDefinitionsBox().get(exerciseId);
    final plan = savedWorkout(active.workoutId);
    return exercise != null &&
        isExerciseDone(
          today: setsLoggedFor(active, exerciseId),
          lastTime: _lastTime(exercise),
          targetSets: plan?.targetSetsFor(exerciseId) ?? 0,
        );
  }

  // --- Sets -------------------------------------------------------------------

  Future<void> _log(
    ActiveWorkout active,
    ExerciseDefinition exercise,
    List<String> page,
  ) async {
    if (_settling?.isActive ?? false) return;
    _settling = Timer(const Duration(milliseconds: 350), () {});
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    HapticFeedback.mediumImpact();

    final draft = _draftFor(active, exercise);
    logSet(active, draft.toSet(exercise));
    draft
      ..rpe = 0
      ..distance = 0;
    if (page.length > 1) {
      _show(page.firstWhere((id) => id != exercise.id));
    }
    await saveActiveWorkout(active);
  }

  Future<void> _undo(ActiveWorkout active) async {
    final set = undoLastSet(active);
    if (set == null) return;
    // Put the values back on the wheels, ready to log again.
    _drafts[set.exerciseId]?.fillFrom(
      set,
      loggedCount: setsLoggedFor(active, set.exerciseId).length,
    );
    _show(set.exerciseId);
    await saveActiveWorkout(active);
  }

  Future<void> _changeSet(
    ActiveWorkout active,
    ExerciseDefinition exercise,
    int index,
  ) async {
    final change = await showChangeSetSheet(
      context,
      set: active.entries[index] as ExerciseSet,
      inMinutes: exercise.isCardio,
    );
    if (change == null) return;
    if (change.replacement case final replacement?) {
      replaceEntry(active, index, replacement);
    } else {
      removeEntry(active, index);
    }
    _drafts[exercise.id]?.filledAt = null;
    await saveActiveWorkout(active);
  }

  Future<void> _removeRest(ActiveWorkout active, int index) async {
    removeEntry(active, index);
    await saveActiveWorkout(active);
  }

  // --- Exercises --------------------------------------------------------------

  Future<void> _addExercise(ActiveWorkout active) async {
    final plan = savedWorkout(active.workoutId);
    final picked = await showExercisePickerSheet(
      context,
      mode: ExercisePickMode.add,
      excludeIds: active.exerciseIds.toSet(),
      templateName: plan?.name,
      hasExistingExercises: active.exerciseIds.isNotEmpty,
    );
    if (picked == null || !mounted) return;

    addExercise(active, picked.exercise.id);
    _show(picked.exercise.id);
    await saveActiveWorkout(active);
    if (picked.alsoUpdatePlan && plan != null) {
      await addToSavedWorkout(plan, picked.exercise);
    }
  }

  Future<void> _substitute(
    ActiveWorkout active,
    ExerciseDefinition current,
  ) async {
    final plan = savedWorkout(active.workoutId);
    final picked = await showExercisePickerSheet(
      context,
      mode: ExercisePickMode.substitute,
      excludeIds: active.exerciseIds.toSet(),
      substituting: current,
      templateName: plan?.name,
    );
    if (picked == null || !mounted) return;

    final replacement = picked.exercise;
    Future<void> replace(ExerciseDefinition from, ExerciseDefinition to) async {
      substituteExercise(active, from.id, to.id);
      if (mounted) _show(to.id);
      await saveActiveWorkout(active);
      if (picked.alsoUpdatePlan && plan != null) {
        await substituteInSavedWorkout(plan, from, to);
      }
    }

    await replace(current, replacement);
    if (!mounted) return;

    final kept = setsLoggedFor(active, current.id).length;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 6),
          content: Text(
            kept == 0
                ? 'Substituted with ${replacement.name}'
                : 'Substituted. $kept ${kept == 1 ? 'set stays' : 'sets stay'} '
                      'on ${current.name}',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => replace(replacement, current),
          ),
        ),
      );
  }

  Future<void> _chooseRest(
    ActiveWorkout active,
    ExerciseDefinition exercise,
  ) async {
    final rest = await showChoiceGridSheet<Duration>(
      context,
      title: 'Rest between sets',
      values: const [
        Duration(seconds: 30),
        Duration(minutes: 1),
        Duration(seconds: 90),
        Duration(minutes: 2),
        Duration(minutes: 3),
        Duration(minutes: 5),
      ],
      labelOf: formatClock,
      selected: restBetweenSets(active, exercise.id),
      clearLabel: 'No rest',
      clearValue: Duration.zero,
    );
    if (rest == null) return;
    setRestBetweenSets(active, exercise.id, rest);
    await saveActiveWorkout(active);
  }

  Future<void> _manageSuperset(
    ActiveWorkout active,
    ExerciseDefinition exercise,
  ) async {
    final currentPartnerId = supersetPartnerOf(
      exercise.id,
      active.exerciseIds,
      active.supersetGroups,
    );
    final currentPartner = currentPartnerId == null
        ? null
        : exerciseDefinitionsBox().get(currentPartnerId);
    final suggestedId = currentPartnerId == null
        ? lastSupersetPartner(active, exercise)
        : null;
    final suggestedPartner = suggestedId == null
        ? null
        : exerciseDefinitionsBox().get(suggestedId);

    Future<void> pickPartner() async {
      final free = <String>{};
      final taken = {exercise.id};
      for (final page in active.pages) {
        (page.length > 1 ? taken : free).addAll(page);
      }
      final picked = await showExercisePickerSheet(
        context,
        mode: ExercisePickMode.pair,
        excludeIds: taken,
        prioritizeIds: free.difference(taken),
      );
      if (picked == null || !mounted) return;
      pairSuperset(active, exercise.id, picked.exercise.id);
      await saveActiveWorkout(active);
    }

    // If neither paired nor suggested, go straight to the partner picker.
    if (currentPartner == null && suggestedPartner == null) {
      await pickPartner();
      return;
    }

    final action = await showAppSheet<String>(
      context,
      builder: (sheetContext) => AppSheet(
        title: 'Superset',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (currentPartner != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ExerciseAvatar.fromDefinition(
                  currentPartner,
                  size: 44,
                ),
                title: Text(
                  currentPartner.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Currently paired',
                  style: TextStyle(color: AppColors.darkMuted),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(sheetContext).pop('pick'),
                child: const Text('Change partner'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop('break'),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Break superset'),
              ),
            ] else if (suggestedPartner != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ExerciseAvatar.fromDefinition(
                  suggestedPartner,
                  size: 44,
                ),
                title: Text(
                  suggestedPartner.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Paired last time',
                  style: TextStyle(color: AppColors.darkMuted),
                ),
                onTap: () => Navigator.of(sheetContext).pop('suggested'),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop('suggested'),
                child: Text('Superset with ${suggestedPartner.name}'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(sheetContext).pop('pick'),
                child: const Text('Choose another exercise'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'break':
        breakSuperset(active, exercise.id);
        await saveActiveWorkout(active);
      case 'suggested':
        if (suggestedId != null) {
          pairSuperset(active, exercise.id, suggestedId);
          await saveActiveWorkout(active);
        }
      case 'pick':
        await pickPartner();
    }
  }

  Future<void> _openOptions(
    ActiveWorkout active,
    ExerciseDefinition exercise,
    SetDraft draft,
  ) async {
    final partnerId = supersetPartnerOf(
      exercise.id,
      active.exerciseIds,
      active.supersetGroups,
    );
    final option = await showSetOptionsSheet(
      context,
      exercise: exercise,
      draft: draft,
      rest: restBetweenSets(active, exercise.id),
      supersetPartner: partnerId == null
          ? null
          : exerciseDefinitionsBox().get(partnerId),
    );
    if (option == null || !mounted) return;
    switch (option) {
      case SetOption.rest:
        await _chooseRest(active, exercise);
      case SetOption.superset:
        await _manageSuperset(active, exercise);
      case SetOption.substitute:
        await _substitute(active, exercise);
      case SetOption.distance:
        final distance = await showDistanceSheet(
          context,
          distance: draft.distance,
        );
        if (distance != null && mounted) {
          setState(() => draft.distance = distance);
        }
      case SetOption.toggleTimed:
        setState(() {
          draft
            ..timed = !draft.timed
            ..filledAt = null;
        });
    }
  }

  Future<void> _pickEffort(SetDraft draft) async {
    final rpe = await showEffortSheet(context, selected: draft.rpe);
    if (rpe != null && mounted) {
      setState(() => draft.rpe = rpe);
    }
  }

  // --- Finishing --------------------------------------------------------------

  Future<void> _finish(ActiveWorkout active) async {
    final choice = await showFinishWorkoutSheet(context, active);
    if (choice == null || !mounted) return;
    // Its Undo would bring the finished workout back.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    switch (choice) {
      case DiscardWorkout():
        await clearActiveWorkout();
      case SaveWorkout(:final name, :final keepAsWorkout):
        await finishActiveWorkout(
          active,
          name: name,
          keepAsWorkout: keepAsWorkout,
        );
    }
    if (mounted) Navigator.of(context).pop();
  }

  // --- Layout -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        activeWorkoutBox().listenable(),
        exerciseDefinitionsBox().listenable(),
      ]),
      builder: (context, _) {
        final active = currentActiveWorkout();
        if (active == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Workout')),
            body: const Center(child: Text('No active workout.')),
          );
        }

        final appBar = AppBar(
          toolbarHeight: 64,
          title: Text(active.name),
          actions: [
            TextButton(
              onPressed: () => _finish(active),
              child: const Text('Finish'),
            ),
            const SizedBox(width: 8),
          ],
        );

        final pages = active.pages;
        final orderedIds = [for (final p in pages) ...p];
        if (orderedIds.isEmpty) {
          return Scaffold(
            appBar: appBar,
            body: _EmptyWorkout(onChoose: () => _addExercise(active)),
          );
        }

        final currentIndex = orderedIds.contains(_currentId)
            ? orderedIds.indexOf(_currentId!)
            : 0;
        final currentId = orderedIds[currentIndex];
        final page = pages.firstWhere((p) => p.contains(currentId));
        final exercise = exerciseDefinitionsBox().get(currentId);
        if (exercise == null) {
          return Scaffold(
            appBar: appBar,
            body: const Center(child: Text('Exercise not found.')),
          );
        }

        final controller = _controllerFor(currentIndex);
        _syncPageController(currentIndex);

        return Scaffold(
          appBar: appBar,
          body: Column(
            children: [
              WorkoutStrip(
                pages: pages,
                currentId: currentId,
                exerciseOf: exerciseDefinitionsBox().get,
                isDone: (id) => _isDone(active, id),
                onSelect: _show,
                onAdd: () => _addExercise(active),
              ),
              Expanded(
                child: PageView.builder(
                  controller: controller,
                  itemCount: orderedIds.length,
                  onPageChanged: (index) {
                    if (index < 0 || index >= orderedIds.length) return;
                    if (_animatingToPage != null) {
                      if (index == _animatingToPage) _animatingToPage = null;
                      return;
                    }
                    final nextId = orderedIds[index];
                    if (nextId != _currentId) {
                      HapticFeedback.selectionClick();
                      setState(() => _currentId = nextId);
                    }
                  },
                  itemBuilder: (context, index) {
                    final pageExercise = exerciseDefinitionsBox().get(
                      orderedIds[index],
                    );
                    if (pageExercise == null) {
                      return const Center(child: Text('Exercise not found.'));
                    }
                    final pageDraft = _draftFor(active, pageExercise);
                    return CustomScrollView(
                      slivers: [
                        SliverList.list(
                          children: [
                            _ExerciseTitle(
                              name: pageExercise.name,
                              onTap: () =>
                                  showExerciseCard(context, pageExercise.id),
                              onMore: () =>
                                  _openOptions(active, pageExercise, pageDraft),
                            ),
                            _pills(active, pageExercise),
                          ],
                        ),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _DraftWheels(
                                    key: ValueKey((
                                      pageExercise.id,
                                      pageDraft.timed,
                                      pageDraft.revision,
                                    )),
                                    draft: pageDraft,
                                    inMinutes: pageExercise.isCardio,
                                  ),
                                  const SizedBox(height: 14),
                                  _EffortChip(
                                    rpe: pageDraft.rpe,
                                    onTap: () => _pickEffort(pageDraft),
                                    onClear: pageDraft.rpe > 0
                                        ? () => setState(
                                            () => pageDraft.rpe = 0,
                                          )
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          bottomNavigationBar: _LogBar(
            onUndo: canUndoSet(active) ? () => _undo(active) : null,
            onLog: () => _log(active, exercise, page),
          ),
        );
      },
    );
  }

  Widget _pills(ActiveWorkout active, ExerciseDefinition exercise) {
    final past = pastSessionsFor(exercise);
    final today = setsLoggedFor(active, exercise.id);
    final pageIds = active.pages
        .firstWhere((page) => page.contains(exercise.id))
        .toSet();
    final timeline = exerciseTimeline(
      active.entries,
      isExercise: (set) => set.exerciseId == exercise.id,
      isPartner: (set) => pageIds.contains(set.exerciseId),
    );
    return SetPills(
      key: ValueKey(exercise.id),
      logged: [
        for (final entry in timeline)
          (
            index: active.entries.indexWhere((e) => identical(e, entry)),
            entry: entry,
            isBest:
                entry is ExerciseSet &&
                isNewBest(
                  entry,
                  earlierToday: today.takeWhile((s) => !identical(s, entry)),
                  past: past,
                ),
          ),
      ],
      toMatch: _lastTime(exercise).skip(today.length).toList(),
      onTapSet: (index) => _changeSet(active, exercise, index),
      onTapRest: (index) => _removeRest(active, index),
    );
  }
}

class _EmptyWorkout extends StatelessWidget {
  const _EmptyWorkout({required this.onChoose});

  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(
              child: Center(
                child: Text(
                  'What are you starting with?',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ),
            ),
            FilledButton(
              onPressed: onChoose,
              child: const Text('Choose exercise'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseTitle extends StatelessWidget {
  const _ExerciseTitle({
    required this.name,
    required this.onTap,
    required this.onMore,
  });

  final String name;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10, top: 4, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.only(left: 20),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          height: 1.1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down,
                      color: AppColors.darkMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'More options',
            onPressed: onMore,
            iconSize: 28,
            color: AppColors.darkMuted,
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ),
    );
  }
}

/// The wheels for the next set: weight and reps, or a time.
class _DraftWheels extends StatelessWidget {
  const _DraftWheels({super.key, required this.draft, required this.inMinutes});

  final SetDraft draft;
  final bool inMinutes;

  @override
  Widget build(BuildContext context) {
    if (draft.timed) {
      final seconds = draft.seconds.toDouble();
      return WheelRow(
        wheels: [
          ValueWheel(
            label: 'Time',
            values: inMinutes
                ? wheelValues(from: 60, to: 10800, step: 60, current: seconds)
                : wheelValues(from: 5, to: 1800, step: 5, current: seconds),
            initialValue: seconds,
            format: (value) => formatClock(Duration(seconds: value.round())),
            onChanged: (value) => draft.seconds = value.round(),
          ),
        ],
      );
    }
    final reps = draft.reps.toDouble();
    return WheelRow(
      separator: '×',
      wheels: [
        ValueWheel(
          label: 'Weight',
          values: wheelValues(
            from: 0,
            to: 500,
            step: 2.5,
            current: draft.weight,
          ),
          initialValue: draft.weight,
          format: formatWorkoutNumber,
          onChanged: (value) => draft.weight = value,
        ),
        ValueWheel(
          label: 'Reps',
          values: wheelValues(from: 1, to: 100, step: 1, current: reps),
          initialValue: reps,
          format: formatWorkoutNumber,
          onChanged: (value) => draft.reps = value.round(),
        ),
      ],
    );
  }
}

/// Undo and log, within reach of a thumb.
class _LogBar extends StatelessWidget {
  const _LogBar({required this.onUndo, required this.onLog});

  final VoidCallback? onUndo;
  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    const square = Size.square(76);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(26),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Row(
          spacing: 12,
          children: [
            IconButton(
              tooltip: 'Undo last set',
              onPressed: onUndo,
              iconSize: 30,
              style: IconButton.styleFrom(
                fixedSize: square,
                shape: shape,
                backgroundColor: AppColors.darkSurface,
                disabledBackgroundColor: AppColors.darkSurface,
                foregroundColor: AppColors.darkInk,
                disabledForegroundColor: AppColors.darkBorder,
              ),
              icon: const Icon(Icons.undo),
            ),
            Expanded(
              child: IconButton(
                tooltip: 'Log set',
                onPressed: onLog,
                iconSize: 44,
                style: IconButton.styleFrom(
                  fixedSize: const Size.fromHeight(76),
                  shape: shape,
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.lightInk,
                ),
                icon: const Icon(Icons.check_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EffortChip extends StatelessWidget {
  const _EffortChip({
    required this.rpe,
    required this.onTap,
    this.onClear,
  });

  final double rpe;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final active = rpe > 0;
    final anchor = effortAnchors[rpe];
    final label = active
        ? 'RPE ${formatWorkoutNumber(rpe)}${anchor != null ? ' · $anchor' : ''}'
        : 'Add RPE';

    return Material(
      color: active
          ? AppColors.accent.withValues(alpha: 0.14)
          : AppColors.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: active
              ? AppColors.accent.withValues(alpha: 0.55)
              : AppColors.darkBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 8, onClear != null ? 8 : 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: active ? AppColors.accent : AppColors.darkMuted,
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onClear,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
