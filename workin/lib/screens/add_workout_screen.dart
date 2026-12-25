import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../appconstants.dart';
import '../data/active_workout_store.dart';
import '../data/exercise_catalog.dart';
import '../data/program_store.dart';
import '../data/saved_workout_store.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/exercise_avatar.dart';
import '../widgets/exercise_picker_sheet.dart';
import '../widgets/target_sets_reps_sheet.dart';

class _BuilderItem {
  _BuilderItem({
    required this.exerciseId,
    this.group = 0,
    required this.sets,
    required this.reps,
  });

  final String exerciseId;
  int group;
  int sets;
  int reps;
}

/// Redesigned Workout Builder matching the prototype: name field, drag-to-reorder
/// exercise list with avatars & 3-dot superset/remove menu, picker sheet, and
/// optional direct placement onto a program day.
class AddWorkoutScreen extends StatefulWidget {
  const AddWorkoutScreen({
    super.key,
    this.workout,
    this.assignToProgramId,
    this.assignToDayIndex,
  });

  final Workout? workout;
  final String? assignToProgramId;
  final int? assignToDayIndex;

  @override
  State<AddWorkoutScreen> createState() => _AddWorkoutScreenState();
}

class _AddWorkoutScreenState extends State<AddWorkoutScreen> {
  final TextEditingController _nameController = TextEditingController();
  final List<_BuilderItem> _items = [];
  String? _nameError;
  String? _itemsError;
  bool _allowPop = false;
  late final String _initialSnapshot;

  bool get _isEdit => widget.workout != null;

  @override
  void initState() {
    super.initState();
    final w = widget.workout;
    if (w != null) {
      _nameController.text = w.name;
      final groups = w.normalizedSupersetGroups();
      final sets = w.normalizedTargetSets();
      final reps = w.normalizedTargetReps();
      for (var i = 0; i < w.exerciseIds.length; i++) {
        _items.add(
          _BuilderItem(
            exerciseId: w.exerciseIds[i],
            group: i < groups.length ? groups[i] : 0,
            sets: i < sets.length ? sets[i] : 0,
            reps: i < reps.length ? reps[i] : 0,
          ),
        );
      }
    }
    _initialSnapshot = _snapshot();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _snapshot() =>
      '${_nameController.text}|${_items.map((i) => '${i.exerciseId}:${i.group}:${i.sets}x${i.reps}').join(',')}';

  bool get _isDirty => _snapshot() != _initialSnapshot;

  void _tidyGroups() {
    final normalized = normalizeSupersetGroups(
      _items.map((i) => i.group).toList(),
      _items.length,
    );
    for (var i = 0; i < _items.length; i++) {
      _items[i].group = normalized[i];
    }
  }

  ExerciseDefinition? _exById(String id) => exerciseDefinitionsBox().get(id);

  Future<void> _addExercise() async {
    FocusScope.of(context).unfocus();
    final picked = await showExercisePickerSheet(
      context,
      mode: ExercisePickMode.build,
      excludeIds: _items.map((i) => i.exerciseId).toSet(),
    );
    if (picked == null || !mounted) return;
    final target = defaultTargetForExercise(picked.exercise);
    setState(() {
      _items.add(
        _BuilderItem(
          exerciseId: picked.exercise.id,
          sets: target.sets,
          reps: target.reps,
        ),
      );
      _itemsError = null;
    });
  }

  Future<void> _editTarget(int index) async {
    FocusScope.of(context).unfocus();
    final item = _items[index];
    final ex = _exById(item.exerciseId);
    final picked = await showTargetSetsRepsSheet(
      context,
      exerciseName: ex?.name ?? item.exerciseId,
      initialSets: item.sets,
      initialReps: item.reps,
      isTimed: ex?.isTimed ?? false,
      isCardio: ex?.isCardio ?? false,
    );
    if (picked == null || !mounted) return;
    setState(() {
      item.sets = picked.sets;
      item.reps = picked.reps;
    });
  }

  Future<void> _openItemMenu(int index) async {
    final item = _items[index];
    final ex = _exById(item.exerciseId);
    final next = index + 1 < _items.length ? _items[index + 1] : null;
    final nextEx = next != null ? _exById(next.exerciseId) : null;
    final canLink = item.group == 0 && next != null && next.group == 0;

    final action = await showModalBottomSheet<String>(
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
                        ex?.name ?? item.exerciseId,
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
                if (canLink && nextEx != null)
                  _SheetOption(
                    label: 'Superset with ${nextEx.name}',
                    onTap: () => Navigator.of(sheetContext).pop('link'),
                  ),
                if (item.group != 0)
                  _SheetOption(
                    label: 'Break the superset',
                    onTap: () => Navigator.of(sheetContext).pop('unlink'),
                  ),
                _SheetOption(
                  label: 'Remove',
                  destructive: true,
                  showDivider: false,
                  onTap: () => Navigator.of(sheetContext).pop('remove'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    setState(() {
      switch (action) {
        case 'link':
          final nextGroup =
              _items.fold<int>(0, (m, x) => x.group > m ? x.group : m) + 1;
          _items[index].group = nextGroup;
          _items[index + 1].group = nextGroup;
        case 'unlink':
          final g = _items[index].group;
          for (final x in _items) {
            if (x.group == g) x.group = 0;
          }
        case 'remove':
          _items.removeAt(index);
      }
      _tidyGroups();
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _nameError = 'Give this workout a name.');
      return;
    }
    if (_items.isEmpty) {
      setState(() => _itemsError = 'Add at least one exercise first.');
      return;
    }

    _tidyGroups();
    final exerciseIds = _items.map((i) => i.exerciseId).toList();
    final exerciseNames = exerciseIds
        .map((id) => _exById(id)?.name ?? id)
        .toList();
    final supersetGroups = _items.map((i) => i.group).toList();
    final targetSets = _items.map((i) => i.sets).toList();
    final targetReps = _items.map((i) => i.reps).toList();

    final box = Hive.box<Workout>('workouts');
    late final Workout saved;

    if (widget.workout != null) {
      saved = widget.workout!;
      saved.name = name;
      saved.exercises = exerciseNames;
      saved.exerciseIds = exerciseIds;
      saved.supersetGroups = supersetGroups;
      saved.targetSets = targetSets;
      saved.targetReps = targetReps;
      await saved.save();
    } else {
      final id = 'w_${DateTime.now().microsecondsSinceEpoch}';
      saved = WorkoutTemplate(
        id: id,
        name: name,
        exercises: exerciseNames,
        exerciseIds: exerciseIds,
        supersetGroups: supersetGroups,
        targetSets: targetSets,
        targetReps: targetReps,
      );
      await box.put(saved.id, saved);

      if (widget.assignToProgramId != null && widget.assignToDayIndex != null) {
        await setProgramDayWorkout(
          widget.assignToProgramId!,
          widget.assignToDayIndex!,
          saved.id,
        );
      }
    }

    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(saved);
  }

  Future<void> _confirmDelete() async {
    final existing = widget.workout;
    if (existing == null) return;

    final active = currentActiveWorkout();
    if (active != null && active.workoutId == existing.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${existing.name} is still open. Finish or discard it first.',
          ),
        ),
      );
      return;
    }

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        final colorScheme = Theme.of(context).colorScheme;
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
                        'Delete ${existing.name}?',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Past sessions stay in your history. Any program day using this workout becomes a rest day.',
                  style: TextStyle(color: AppColors.darkMuted),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.error,
                    foregroundColor: colorScheme.onError,
                  ),
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                  child: const Text('Delete workout'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirmed != true || !mounted) return;
    await clearWorkoutFromPrograms(existing.id);
    await existing.delete();
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(null);
  }

  Future<void> _confirmDiscard() async {
    final discard = await showConfirmDialog(
      context,
      title: 'Discard your changes?',
      message: 'Your edits will not be saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      isDestructive: true,
    );
    if (!discard || !mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(null);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEdit ? 'Edit workout' : 'New workout'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _nameController,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() => _nameError = null),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Workout name',
                        errorText: _nameError,
                      ),
                    ),
                    if (_items.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Builder(
                        builder: (_) {
                          final totalSets = _items.fold<int>(
                            0,
                            (sum, i) => sum + (i.sets > 0 ? i.sets : 0),
                          );
                          return Text(
                            '${_items.length} ${_items.length == 1 ? 'exercise' : 'exercises'} · $totalSets ${totalSets == 1 ? 'set' : 'sets'}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.darkMuted,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: _items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_itemsError != null) ...[
                              Text(
                                _itemsError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            OutlinedButton.icon(
                              onPressed: _addExercise,
                              icon: const Icon(Icons.add),
                              label: const Text('Add exercise'),
                            ),
                          ],
                        ),
                      )
                    : ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        itemCount: _items.length + 1,
                        onReorder: (oldIndex, newIndex) {
                          if (oldIndex >= _items.length) return;
                          if (newIndex > _items.length) {
                            newIndex = _items.length;
                          }
                          setState(() {
                            if (newIndex > oldIndex) newIndex -= 1;
                            final moved = _items.removeAt(oldIndex);
                            _items.insert(newIndex, moved);
                            _tidyGroups();
                          });
                        },
                        itemBuilder: (context, index) {
                          if (index == _items.length) {
                            return Padding(
                              key: const ValueKey('__add_btn__'),
                              padding: const EdgeInsets.only(top: 12),
                              child: OutlinedButton.icon(
                                onPressed: _addExercise,
                                icon: const Icon(Icons.add),
                                label: const Text('Add exercise'),
                              ),
                            );
                          }

                          final item = _items[index];
                          final ex = _exById(item.exerciseId);
                          final isA =
                              item.group != 0 &&
                              index + 1 < _items.length &&
                              _items[index + 1].group == item.group;
                          final isB =
                              item.group != 0 &&
                              index > 0 &&
                              _items[index - 1].group == item.group;
                          final paired = isA || isB;

                          return Container(
                            key: ValueKey(item.exerciseId),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: EdgeInsets.only(
                              left: paired ? 10 : 0,
                              top: 4,
                              bottom: 4,
                            ),
                            decoration: paired
                                ? const BoxDecoration(
                                    border: Border(
                                      left: BorderSide(
                                        color: AppColors.accent,
                                        width: 3,
                                      ),
                                    ),
                                  )
                                : null,
                            child: Row(
                              children: [
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const SizedBox(
                                    width: 36,
                                    height: 48,
                                    child: Icon(
                                      Icons.drag_handle_rounded,
                                      color: AppColors.darkMuted,
                                    ),
                                  ),
                                ),
                                if (ex != null)
                                  ExerciseAvatar.fromDefinition(ex, size: 48),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ex?.name ?? item.exerciseId,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      if (paired)
                                        Text(
                                          isA ? 'Superset A' : 'Superset B',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.accent,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Builder(
                                  builder: (_) {
                                    final targetLabel = formatExerciseTarget(
                                      sets: item.sets,
                                      reps: item.reps,
                                      isTimed: ex?.isTimed ?? false,
                                      isCardio: ex?.isCardio ?? false,
                                    );
                                    final hasTarget = targetLabel.isNotEmpty;
                                    return Tooltip(
                                      message:
                                          'Target sets and reps for ${ex?.name ?? item.exerciseId}',
                                      child: Material(
                                        color: hasTarget
                                            ? AppColors.darkSurfaceAlt
                                            : AppColors.darkSurface,
                                        borderRadius: BorderRadius.circular(10),
                                        child: InkWell(
                                          onTap: () => _editTarget(index),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: hasTarget
                                                    ? AppColors.darkBorder
                                                    : AppColors.accent
                                                          .withValues(
                                                            alpha: 0.5,
                                                          ),
                                              ),
                                            ),
                                            child: Text(
                                              hasTarget ? targetLabel : 'Sets',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: hasTarget
                                                    ? AppColors.accent
                                                    : AppColors.darkMuted,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                IconButton(
                                  tooltip:
                                      'More for ${ex?.name ?? item.exerciseId}',
                                  onPressed: () => _openItemMenu(index),
                                  icon: const Icon(
                                    Icons.more_horiz_rounded,
                                    color: AppColors.darkMuted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                width: double.infinity,
                color: AppColors.darkBackground,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      onPressed: _save,
                      child: const Text('Save workout'),
                    ),
                    if (_isEdit) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _confirmDelete,
                        child: Text(
                          'Delete workout',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.showDivider = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        alignment: Alignment.centerLeft,
        decoration: showDivider
            ? const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.darkBorder),
                ),
              )
            : null,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: destructive
                ? Theme.of(context).colorScheme.error
                : AppColors.darkInk,
          ),
        ),
      ),
    );
  }
}
