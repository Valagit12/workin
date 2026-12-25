import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../appconstants.dart';
import '../data/program_store.dart';
import '../models/training_program.dart';
import '../models/workout.dart';
import 'program_screen.dart';

/// Shows a bottom sheet to create or rename a program.
Future<String?> showProgramNameSheet(
  BuildContext context, {
  required String title,
  String initialName = '',
  String confirmLabel = 'Create program',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ProgramNameSheet(
      title: title,
      initialName: initialName,
      confirmLabel: confirmLabel,
    ),
  );
}

class _ProgramNameSheet extends StatefulWidget {
  const _ProgramNameSheet({
    required this.title,
    required this.initialName,
    required this.confirmLabel,
  });

  final String title;
  final String initialName;
  final String confirmLabel;

  @override
  State<_ProgramNameSheet> createState() => _ProgramNameSheetState();
}

class _ProgramNameSheetState extends State<_ProgramNameSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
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
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (v) => Navigator.of(context).pop(v),
              decoration: const InputDecoration(
                counterText: '',
                hintText: 'Name it, like Strength or Travel',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_controller.text),
              child: Text(widget.confirmLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lists all saved programs (main program first), allowing the user to create,
/// open, rename, delete, or choose their main program.
class AllProgramsScreen extends StatelessWidget {
  const AllProgramsScreen({super.key, this.isTabRoot = false});

  final bool isTabRoot;

  Future<void> _createProgram(BuildContext context) async {
    final name = await showProgramNameSheet(
      context,
      title: 'New program',
      confirmLabel: 'Create program',
    );
    if (name == null || !context.mounted) return;
    final created = await createTrainingProgram(name);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProgramPlanScreen(programId: created.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final programsBox = trainingProgramsBox();
    final workoutsBox = Hive.box<Workout>('workouts');

    return Scaffold(
      appBar: isTabRoot
          ? AppBar(
              toolbarHeight: 76,
              titleSpacing: 20,
              title: const Text(
                'Program',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.1,
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'New program',
                  onPressed: () => _createProgram(context),
                  icon: const Icon(
                    Icons.add,
                    size: 28,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            )
          : AppBar(
              title: const Text('All programs'),
              actions: [
                IconButton(
                  tooltip: 'New program',
                  onPressed: () => _createProgram(context),
                  icon: const Icon(
                    Icons.add,
                    size: 28,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
      body: SafeArea(
        child: ValueListenableBuilder<Box<TrainingProgram>>(
          valueListenable: programsBox.listenable(),
          builder: (context, _, _) {
            return ValueListenableBuilder<Box<Workout>>(
              valueListenable: workoutsBox.listenable(),
              builder: (context, workoutsBox, _) {
                final programs = allProgramsSorted();

                if (programs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'No programs yet',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'A program is two weeks of workouts that you repeat.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.darkMuted),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => _createProgram(context),
                            child: const Text('Create program'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  itemCount: programs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 24),
                  itemBuilder: (context, index) {
                    final p = programs[index];
                    final uniqueNames = <String>[];
                    for (final d in p.days) {
                      final name =
                          (d.workoutId != null && d.workoutId!.isNotEmpty)
                          ? workoutsBox.get(d.workoutId)?.name ?? ''
                          : d.focus.trim();
                      if (name.isNotEmpty && !uniqueNames.contains(name)) {
                        uniqueNames.add(name);
                      }
                    }

                    return InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ProgramPlanScreen(programId: p.id),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (p.isMain) ...[
                              const SizedBox(height: 2),
                              const Text(
                                'Main program',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              uniqueNames.isNotEmpty
                                  ? uniqueNames.join(', ')
                                  : 'Nothing planned yet',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.darkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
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
