import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import '../models/workout_result.dart';

/// One logged set or rest, with its place in the workout's entries.
typedef LoggedEntry = ({int index, WorkoutObject entry, bool isBest});

/// Today's sets and rests, followed by the sets still to match from last time.
class SetPills extends StatefulWidget {
  const SetPills({
    super.key,
    required this.logged,
    required this.toMatch,
    required this.onTapSet,
    required this.onTapRest,
  });

  final List<LoggedEntry> logged;
  final List<ExerciseSet> toMatch;
  final ValueChanged<int> onTapSet;
  final ValueChanged<int> onTapRest;

  @override
  State<SetPills> createState() => _SetPillsState();
}

class _SetPillsState extends State<SetPills> {
  final _latest = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showLatest();
  }

  @override
  void didUpdateWidget(SetPills oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.logged.length != oldWidget.logged.length) _showLatest();
  }

  void _showLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final latest = _latest.currentContext;
      if (latest == null) return;
      Scrollable.ensureVisible(
        latest,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          spacing: 8,
          children: [
            for (final (position, item) in widget.logged.indexed)
              KeyedSubtree(
                key: position == widget.logged.length - 1 ? _latest : null,
                child: switch (item.entry) {
                  final Rest rest => _Pill(
                    text: formatClock(rest.duration),
                    semanticLabel:
                        'Rest ${formatDurationCompact(rest.duration)}. Remove',
                    icon: Icons.timer_outlined,
                    background: AppColors.darkSurface,
                    foreground: AppColors.darkMuted,
                    onTap: () => widget.onTapRest(item.index),
                  ),
                  final ExerciseSet set => _Pill(
                    text: formatSetShort(set),
                    badge: set.rpe > 0
                        ? '@${formatWorkoutNumber(set.rpe)}'
                        : null,
                    semanticLabel: '${formatCompactSet(set)}, logged. Change',
                    icon: item.isBest ? Icons.star_rounded : null,
                    background: AppColors.accent,
                    foreground: AppColors.lightInk,
                    onTap: () => widget.onTapSet(item.index),
                  ),
                  _ => const SizedBox.shrink(),
                },
              ),
            for (final set in widget.toMatch)
              _Pill(
                text: formatSetShort(set),
                semanticLabel: '${formatCompactSet(set)} last time',
                foreground: AppColors.darkMuted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Filled when [background] is given, outlined otherwise.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.semanticLabel,
    required this.foreground,
    this.badge,
    this.background,
    this.icon,
    this.onTap,
  });

  final String text;
  final String semanticLabel;
  final Color foreground;
  final String? badge;
  final Color? background;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final background = this.background;
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: background ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: background == null
              ? const BorderSide(color: AppColors.darkBorder, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 48,
            constraints: const BoxConstraints(minWidth: 60),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                if (icon != null) Icon(icon, size: 17, color: foreground),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: foreground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (badge != null)
                  Text(
                    badge!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: foreground.withValues(alpha: 0.72),
                      fontFeatures: const [FontFeature.tabularFigures()],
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
