import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import '../data/workout_logging.dart';
import '../models/exercise_definition.dart';
import '../models/workout_result.dart';
import 'app_sheet.dart';
import 'value_wheel.dart';

enum SetOption { rest, superset, substitute, toggleTimed, distance }

/// Action menu (`⋯`) for the exercise currently being logged: rest between
/// sets, superset pairing, substitute, and time/distance options.
Future<SetOption?> showSetOptionsSheet(
  BuildContext context, {
  required ExerciseDefinition exercise,
  required SetDraft draft,
  required Duration rest,
  ExerciseDefinition? supersetPartner,
}) => showAppSheet<SetOption>(
  context,
  builder: (_) => AppSheet(
    title: exercise.name,
    child: GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.55,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _OptionTile(
          option: SetOption.rest,
          icon: Icons.timer_outlined,
          label: 'Rest',
          subtitle: rest > Duration.zero ? formatClock(rest) : 'None',
        ),
        _OptionTile(
          option: SetOption.superset,
          icon: Icons.link_rounded,
          label: 'Superset',
          subtitle: supersetPartner?.name ?? 'Off',
        ),
        const _OptionTile(
          option: SetOption.substitute,
          icon: Icons.swap_horiz,
          label: 'Substitute',
        ),
        if (exercise.isCardio)
          _OptionTile(
            option: SetOption.distance,
            icon: Icons.route_outlined,
            label: 'Distance',
            subtitle: draft.distance > 0
                ? formatWorkoutNumber(draft.distance)
                : null,
          )
        else
          _OptionTile(
            option: SetOption.toggleTimed,
            icon: draft.timed ? Icons.tag : Icons.hourglass_bottom_rounded,
            label: draft.timed ? 'Count reps' : 'Use time',
          ),
      ],
    ),
  ),
);

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.icon,
    required this.label,
    this.subtitle,
  });

  final SetOption option;
  final IconData icon;
  final String label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.darkSurfaceAlt,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(option),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: AppColors.accent),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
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

/// Asks how far the next cardio set went.
Future<double?> showDistanceSheet(
  BuildContext context, {
  required double distance,
}) {
  var chosen = distance;
  return showAppSheet<double>(
    context,
    builder: (context) => AppSheet(
      title: 'Distance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WheelRow(
            wheels: [
              ValueWheel(
                label: 'Distance',
                values: wheelValues(
                  from: 0,
                  to: 50,
                  step: 0.1,
                  current: chosen,
                ),
                initialValue: chosen,
                format: formatWorkoutNumber,
                onChanged: (value) => chosen = value,
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(chosen),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
