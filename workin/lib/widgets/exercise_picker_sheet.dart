import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import '../screens/exercise_form_screen.dart';
import 'exercise_filter_bar.dart';

enum ExercisePickMode { add, substitute, pair, build }

class ExercisePickResult {
  const ExercisePickResult({
    required this.exercise,
    this.alsoUpdatePlan = false,
  });

  final ExerciseDefinition exercise;
  final bool alsoUpdatePlan;
}

/// Reusable bottom-sheet exercise picker for workout builder, adding an
/// exercise to a live workout, substituting one, or pairing a superset.
Future<ExercisePickResult?> showExercisePickerSheet(
  BuildContext context, {
  required ExercisePickMode mode,
  required Set<String> excludeIds,
  Set<String> prioritizeIds = const {},
  ExerciseDefinition? substituting,
  String? templateName,
  bool hasExistingExercises = false,
}) {
  return showModalBottomSheet<ExercisePickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _ExercisePickerSheetBody(
      mode: mode,
      excludeIds: excludeIds,
      prioritizeIds: prioritizeIds,
      substituting: substituting,
      templateName: templateName,
      hasExistingExercises: hasExistingExercises,
    ),
  );
}

class _ExercisePickerSheetBody extends StatefulWidget {
  const _ExercisePickerSheetBody({
    required this.mode,
    required this.excludeIds,
    required this.prioritizeIds,
    required this.substituting,
    required this.templateName,
    required this.hasExistingExercises,
  });

  final ExercisePickMode mode;
  final Set<String> excludeIds;
  final Set<String> prioritizeIds;
  final ExerciseDefinition? substituting;
  final String? templateName;
  final bool hasExistingExercises;

  @override
  State<_ExercisePickerSheetBody> createState() =>
      _ExercisePickerSheetBodyState();
}

class _ExercisePickerSheetBodyState extends State<_ExercisePickerSheetBody> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  ExerciseFilter _filter = ExerciseFilter.empty;
  bool _showAll = false;
  bool _alsoUpdatePlan = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _title {
    final current = widget.substituting;
    if (widget.mode == ExercisePickMode.substitute && current != null) {
      if (!_showAll && current.primaryArea.isNotEmpty) {
        return 'Substitute ${current.primaryArea.toLowerCase()} exercise';
      }
      return 'Substitute exercise';
    }
    return switch (widget.mode) {
      ExercisePickMode.pair => 'Superset with',
      ExercisePickMode.build => 'Add exercise',
      ExercisePickMode.substitute => 'Substitute exercise',
      ExercisePickMode.add =>
        widget.hasExistingExercises ? 'Next exercise' : 'First exercise',
    };
  }

  Future<void> _createNewMachine() async {
    final current = widget.substituting;
    final created = await Navigator.of(context).push<ExerciseDefinition?>(
      MaterialPageRoute(
        builder: (_) => ExerciseFormScreen(
          initialName: _query.trim(),
          initialMuscles: current != null
              ? current.muscles
              : _filter.muscles,
          initialEquipment: _filter.equipment.length == 1
              ? _filter.equipment.first
              : 'Machine',
          initialGym: current != null
              ? current.gym
              : (_filter.gyms.length == 1 ? _filter.gyms.first : ''),
          initialKinId: current != null ? (current.kinId ?? current.id) : null,
          createAndUse: true,
        ),
      ),
    );
    if (created != null && mounted) {
      Navigator.of(context).pop(
        ExercisePickResult(
          exercise: created,
          alsoUpdatePlan: _alsoUpdatePlan,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.substituting;
    final showPlanCheckbox =
        widget.templateName != null &&
        (widget.mode == ExercisePickMode.add ||
            widget.mode == ExercisePickMode.substitute);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Name, muscle or equipment',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              ExerciseFilterBar(
                filter: _filter,
                onChanged: (next) => setState(() => _filter = next),
              ),
              if (showPlanCheckbox) ...[
                const SizedBox(height: 8),
                InkWell(
                  onTap: () =>
                      setState(() => _alsoUpdatePlan = !_alsoUpdatePlan),
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _alsoUpdatePlan,
                        activeColor: AppColors.accent,
                        checkColor: AppColors.lightInk,
                        onChanged: (v) =>
                            setState(() => _alsoUpdatePlan = v ?? false),
                      ),
                      Expanded(
                        child: Text(
                          'Also change it in the ${widget.templateName} plan',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Expanded(
                child: ValueListenableBuilder<Box<ExerciseDefinition>>(
                  valueListenable: exerciseDefinitionsBox().listenable(),
                  builder: (context, box, _) {
                    final sameAreaOnly =
                        current != null &&
                        !_showAll &&
                        _query.trim().isEmpty &&
                        !_filter.isActive &&
                        current.primaryArea.isNotEmpty;

                    final source = sameAreaOnly
                        ? box.values.where(
                            (e) => e.primaryArea == current.primaryArea,
                          )
                        : box.values;

                    final sections = buildExerciseSections(
                      source: source,
                      query: _query,
                      filter: _filter,
                      excludeIds: widget.excludeIds,
                      preferGym: current?.gym,
                      prioritizeIds: widget.prioritizeIds,
                      groupByPart: sameAreaOnly,
                      firstGroupName: current == null
                          ? null
                          : (sameAreaOnly ? current.part : current.primaryArea),
                    );

                    if (sections.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Nothing matches. Add it as a new machine.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.darkMuted),
                              ),
                              if (_filter.isActive) ...[
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: () => setState(
                                    () => _filter = ExerciseFilter.empty,
                                  ),
                                  child: const Text('Clear filters'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }

                    final flatItems = <Object>[];
                    for (final section in sections) {
                      if (section.title.isNotEmpty) {
                        flatItems.add(section.title);
                      }
                      flatItems.addAll(section.exercises);
                    }
                    if (current != null && !_showAll) {
                      flatItems.add(_ShowAllToken());
                    }

                    return ListView.builder(
                      itemCount: flatItems.length,
                      itemBuilder: (context, index) {
                        final item = flatItems[index];
                        if (item is _ShowAllToken) {
                          return Center(
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _showAll = true),
                              child: const Text('Show every exercise'),
                            ),
                          );
                        }
                        if (item is String) {
                          return Padding(
                            padding: EdgeInsets.only(
                              top: index == 0 ? 4 : 16,
                              bottom: 6,
                            ),
                            child: Text(
                              item,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }
                        final ex = item as ExerciseDefinition;
                        return ExerciseListRow(
                          exercise: ex,
                          lastSetLabel: lastSetLabelForExercise(ex),
                          onTap: () => Navigator.of(context).pop(
                            ExercisePickResult(
                              exercise: ex,
                              alsoUpdatePlan: _alsoUpdatePlan,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _createNewMachine,
                icon: const Icon(Icons.add),
                label: const Text('New machine'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShowAllToken {}
