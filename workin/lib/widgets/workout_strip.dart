import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../models/exercise_definition.dart';
import 'exercise_avatar.dart';

/// The workout's exercises as a row of photos. The current one is ringed, a
/// superset pair shares an underline, and a finished one carries a tick.
class WorkoutStrip extends StatelessWidget {
  const WorkoutStrip({
    super.key,
    required this.pages,
    required this.currentId,
    required this.exerciseOf,
    required this.isDone,
    required this.onSelect,
    required this.onAdd,
  });

  final List<List<String>> pages;
  final String currentId;
  final ExerciseDefinition? Function(String id) exerciseOf;
  final bool Function(String id) isDone;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final page in pages) ...[
            Container(
              padding: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: 3,
                    color: page.length > 1
                        ? AppColors.accent
                        : Colors.transparent,
                  ),
                ),
              ),
              child: Row(
                children: [
                  for (final (index, id) in page.indexed) ...[
                    if (index > 0) const SizedBox(width: 4),
                    if (exerciseOf(id) case final exercise?)
                      _StripPhoto(
                        key: ValueKey(id),
                        exercise: exercise,
                        isCurrent: id == currentId,
                        isDone: isDone(id),
                        onTap: () => onSelect(id),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          IconButton(
            tooltip: 'Add exercise',
            onPressed: onAdd,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(_StripPhoto.size),
              backgroundColor: AppColors.darkSurface,
            ),
            icon: const Icon(Icons.add, size: 28),
          ),
        ],
      ),
    );
  }
}

class _StripPhoto extends StatefulWidget {
  const _StripPhoto({
    super.key,
    required this.exercise,
    required this.isCurrent,
    required this.isDone,
    required this.onTap,
  });

  static const size = 70.0;

  final ExerciseDefinition exercise;
  final bool isCurrent;
  final bool isDone;
  final VoidCallback onTap;

  @override
  State<_StripPhoto> createState() => _StripPhotoState();
}

class _StripPhotoState extends State<_StripPhoto> {
  @override
  void initState() {
    super.initState();
    if (widget.isCurrent) _scrollIntoView();
  }

  @override
  void didUpdateWidget(_StripPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrent && !oldWidget.isCurrent) _scrollIntoView();
  }

  void _scrollIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.isCurrent,
      label: widget.isDone
          ? '${widget.exercise.name}, done'
          : widget.exercise.name,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Stack(
          children: [
            Container(
              width: _StripPhoto.size,
              height: _StripPhoto.size,
              padding: const EdgeInsets.all(3),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.medium),
                border: Border.all(
                  width: 3,
                  color: widget.isCurrent
                      ? AppColors.accent
                      : Colors.transparent,
                ),
              ),
              child: ExerciseAvatar.fromDefinition(widget.exercise, size: 64),
            ),
            if (widget.isDone)
              const Positioned(
                right: 4,
                bottom: 4,
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: AppColors.accent,
                  child: Icon(Icons.check, size: 15, color: AppColors.lightInk),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
