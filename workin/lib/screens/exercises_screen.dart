import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import '../widgets/exercise_filter_bar.dart';
import 'exercise_detail_screen.dart';
import 'exercise_form_screen.dart';

/// Main Exercises tab: "Yours" first, then built-ins grouped by body area
/// (or by main vs secondary muscle when 1 muscle is filtered), hyphen/plural-
/// insensitive search, combined Muscles/Equipment/Gym filters, and Archived view.
class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({super.key, this.onUseExercise});

  final void Function(BuildContext context, ExerciseDefinition exercise)?
  onUseExercise;

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  ExerciseFilter _filter = ExerciseFilter.empty;
  bool _showingArchived = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openNewExercise([String initialName = '']) async {
    final created = await Navigator.of(context).push<ExerciseDefinition?>(
      MaterialPageRoute(
        builder: (_) => ExerciseFormScreen(
          initialName: initialName,
          initialMuscles: _filter.muscles,
          initialEquipment: _filter.equipment.length == 1
              ? _filter.equipment.first
              : 'Machine',
          initialGym: _filter.gyms.length == 1 ? _filter.gyms.first : '',
        ),
      ),
    );
    if (created != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ExerciseDetailScreen(
            exerciseId: created.id,
            onUseExercise: widget.onUseExercise,
          ),
        ),
      );
    }
  }

  void _openDetail(ExerciseDefinition exercise) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(
          exerciseId: exercise.id,
          onUseExercise: widget.onUseExercise,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final box = exerciseDefinitionsBox();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: Text(
          _showingArchived ? 'Archived' : 'Exercises',
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.1,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'New exercise',
            onPressed: () => _openNewExercise(),
            icon: const Icon(Icons.add, size: 28, color: AppColors.accent),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<Box<ExerciseDefinition>>(
          valueListenable: box.listenable(),
          builder: (context, box, _) {
            final archivedCount = box.values.where((e) => e.archived).length;
            final sections = buildExerciseSections(
              source: box.values,
              query: _query,
              filter: _filter,
              archived: _showingArchived,
            );

            final flatItems = <Object>[];
            for (final section in sections) {
              if (section.title.isNotEmpty) {
                flatItems.add(section.title);
              }
              flatItems.addAll(section.exercises);
            }

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                        const SizedBox(height: 12),
                        ExerciseFilterBar(
                          filter: _filter,
                          onChanged: (next) => setState(() => _filter = next),
                        ),
                      ],
                    ),
                  ),
                ),
                if (flatItems.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Text(
                                _showingArchived
                                    ? 'Nothing archived'
                                    : 'No exercises found',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (_filter.isActive) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    onPressed: () => setState(
                                      () => _filter = ExerciseFilter.empty,
                                    ),
                                    child: const Text('Clear filters'),
                                  ),
                                ),
                              ],
                              if (!_showingArchived) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    onPressed: () =>
                                        _openNewExercise(_query.trim()),
                                    child: Text(
                                      _query.trim().isNotEmpty
                                          ? 'Create “${_query.trim()}”'
                                          : 'New exercise',
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final item = flatItems[index];
                          if (item is String) {
                            return Padding(
                              padding: EdgeInsets.only(
                                top: index == 0 ? 4 : 18,
                                bottom: 6,
                              ),
                              child: Text(
                                item,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            );
                          }
                          final ex = item as ExerciseDefinition;
                          return ExerciseListRow(
                            exercise: ex,
                            lastSetLabel: lastSetLabelForExercise(ex),
                            onTap: () => _openDetail(ex),
                          );
                        },
                        childCount: flatItems.length,
                      ),
                    ),
                  ),
                if (_showingArchived || archivedCount > 0)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: TextButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _showingArchived = !_showingArchived;
                              _query = '';
                              _filter = ExerciseFilter.empty;
                            });
                          },
                          child: Text(
                            _showingArchived
                                ? 'Back to all'
                                : 'Archived ($archivedCount)',
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            );
          },
        ),
      ),
    );
  }
}
