import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import '../models/workout_result.dart';
import 'exercise_avatar.dart';
import 'exercise_progression_card.dart';
import 'muscle_body_chooser.dart';

/// What an exercise is: its compact identity card (photo, muscles, equipment,
/// body preview, setup notes), progression chart, and structured session history.
/// Shared by [ExerciseDetailScreen] and [showExerciseCard].
class ExerciseAbout extends StatelessWidget {
  const ExerciseAbout({
    super.key,
    required this.exercise,
    required this.sessions,
    this.controls,
    this.showProgression = true,
    this.showSessionCount = true,
    this.compactHistory = false,
  });

  final ExerciseDefinition exercise;
  final List<ExerciseHistorySession> sessions;

  /// Optional controls shown between the identity card and history.
  final Widget? controls;

  final bool showProgression;
  final bool showSessionCount;
  final bool compactHistory;

  @override
  Widget build(BuildContext context) {
    final totalLoggedSets = sessions.fold<int>(
      0,
      (sum, s) => sum + s.sets.length,
    );
    // Only highlight an all-time PR badge once there's more than one set to
    // compare against, so a single logged set never gets a confusing badge.
    final best = totalLoggedSets >= 2 ? bestSetIn(sessions) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ExerciseIdentityCard(exercise: exercise),
        if (controls != null) ...[const SizedBox(height: 16), controls!],
        if (showProgression && sessions.isNotEmpty) ...[
          const SizedBox(height: 18),
          ExerciseProgressionCard(exercise: exercise, sessions: sessions),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            const Text(
              'History',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
              ),
            ),
            if (showSessionCount && sessions.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.darkSurfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${sessions.length} ${sessions.length == 1 ? 'session' : 'sessions'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (sessions.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            decoration: BoxDecoration(
              color: AppColors.darkSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.darkBorder),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No history yet',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 4),
                Text(
                  'Sets you log for this exercise will show up here.',
                  style: TextStyle(fontSize: 14, color: AppColors.darkMuted),
                ),
              ],
            ),
          )
        else if (compactHistory)
          _CompactHistoryList(
            sessions: sessions,
            exerciseName: exercise.name,
            best: best,
          )
        else
          for (var i = 0; i < sessions.length; i++) ...[
            _SessionHistoryCard(
              session: sessions[i],
              exerciseName: exercise.name,
              best: best,
            ),
            if (i != sessions.length - 1) const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ExerciseIdentityCard extends StatelessWidget {
  const _ExerciseIdentityCard({required this.exercise});

  final ExerciseDefinition exercise;

  @override
  Widget build(BuildContext context) {
    final primaryMuscle = exercise.muscles.isNotEmpty
        ? exercise.muscles.first
        : null;
    final secondaryMuscles = exercise.muscles.length > 1
        ? exercise.muscles.skip(1).toList()
        : const <String>[];
    final showBody = exercise.muscles.any((m) => m != 'Cardio');
    final note = exercise.notes.trim();
    final equip = exercise.equipment.trim();
    final gym = exercise.gym.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ExerciseAvatar.fromDefinition(
                exercise,
                size: 76,
                borderRadius: BorderRadius.circular(18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (primaryMuscle != null)
                      Text(
                        primaryMuscle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.accent,
                          height: 1.15,
                        ),
                      ),
                    if (secondaryMuscles.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        secondaryMuscles.join(', '),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.darkMuted,
                          height: 1.25,
                        ),
                      ),
                    ],
                    if (equip.isNotEmpty || gym.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (equip.isNotEmpty) _MetaPill(label: equip),
                          if (gym.isNotEmpty) _MetaPill(label: gym),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (showBody) ...[
                const SizedBox(width: 8),
                Semantics(
                  image: true,
                  label: exercise.muscles.join(', '),
                  child: MuscleBodyPreview(
                    selectedMuscles: exercise.muscles,
                    height: 84,
                  ),
                ),
              ],
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.darkBorder),
            const SizedBox(height: 10),
            const Text(
              'Setup notes',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: AppColors.darkMuted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              note,
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: AppColors.darkInk,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.darkSurfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.darkInk,
        ),
      ),
    );
  }
}

class _CompactHistoryList extends StatelessWidget {
  const _CompactHistoryList({
    required this.sessions,
    required this.exerciseName,
    required this.best,
  });

  final List<ExerciseHistorySession> sessions;
  final String exerciseName;
  final ExerciseSet? best;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < sessions.length; i++) ...[
            _CompactHistoryRow(
              session: sessions[i],
              exerciseName: exerciseName,
              best: best,
            ),
            if (i != sessions.length - 1)
              const Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: AppColors.darkBorder,
              ),
          ],
        ],
      ),
    );
  }
}

class _CompactHistoryRow extends StatelessWidget {
  const _CompactHistoryRow({
    required this.session,
    required this.exerciseName,
    required this.best,
  });

  final ExerciseHistorySession session;
  final String exerciseName;
  final ExerciseSet? best;

  @override
  Widget build(BuildContext context) {
    final dateText = formatSessionDate(session.performedAt);
    final rawTitle = session.title.trim();
    final showTitle =
        rawTitle.isNotEmpty &&
        rawTitle != dateText &&
        rawTitle.toLowerCase() != exerciseName.trim().toLowerCase();
    final sets = session.sets;
    final note = session.notes.trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 82,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateText,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (showTitle)
                      Text(
                        rawTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.darkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final set in sets)
                      _CompactSetChip(
                        set: set,
                        isPr: best != null && identical(set, best),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note,
              style: const TextStyle(fontSize: 12, color: AppColors.darkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactSetChip extends StatelessWidget {
  const _CompactSetChip({required this.set, required this.isPr});

  final ExerciseSet set;
  final bool isPr;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isPr
            ? AppColors.accent.withValues(alpha: 0.16)
            : AppColors.darkSurfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatSetShort(set),
            semanticsLabel: formatCompactSet(set),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isPr ? AppColors.accent : AppColors.darkInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (set.rpe > 0) ...[
            const SizedBox(width: 4),
            Text(
              '@${formatWorkoutNumber(set.rpe)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.darkMuted,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionHistoryCard extends StatelessWidget {
  const _SessionHistoryCard({
    required this.session,
    required this.exerciseName,
    required this.best,
  });

  final ExerciseHistorySession session;
  final String exerciseName;
  final ExerciseSet? best;

  @override
  Widget build(BuildContext context) {
    final partnerId = session.partnerId;
    final partner = partnerId == null
        ? null
        : exerciseDefinitionsBox().get(partnerId);
    final note = session.notes.trim();
    final showTitle =
        session.title.trim().isNotEmpty &&
        session.title.trim().toLowerCase() != exerciseName.trim().toLowerCase();

    var setNumber = 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: session.isOpenActive
              ? AppColors.accent.withValues(alpha: 0.55)
              : AppColors.darkBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Date + workout title + set count pill.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          formatSessionDate(session.performedAt),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.2,
                          ),
                        ),
                        if (session.isOpenActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const Text(
                              'Live',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (showTitle) ...[
                      const SizedBox(height: 1),
                      Text(
                        session.title.trim(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.darkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          if (partner != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.darkSurfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.link_rounded,
                    size: 16,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  ExerciseAvatar.fromDefinition(
                    partner,
                    size: 24,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Superset with ${partner.name}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.darkBorder),
          const SizedBox(height: 8),

          // Numbered sets with clear inline rest separators between them.
          for (final entry in session.entries)
            switch (entry) {
              final Rest rest => _RestDividerRow(duration: rest.duration),
              final ExerciseSet set => _SetRow(
                number: ++setNumber,
                set: set,
                isPr: best != null && identical(set, best),
              ),
              _ => const SizedBox.shrink(),
            },

          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: AppColors.darkBorder),
            const SizedBox(height: 8),
            Text(
              note,
              style: const TextStyle(
                fontSize: 13,
                height: 1.3,
                color: AppColors.darkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.number,
    required this.set,
    required this.isPr,
  });

  final int number;
  final ExerciseSet set;
  final bool isPr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isPr
                  ? AppColors.accent.withValues(alpha: 0.16)
                  : AppColors.darkSurfaceAlt,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: isPr ? AppColors.accent : AppColors.darkMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    formatSetShort(set),
                    semanticsLabel: formatCompactSet(set),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: isPr ? AppColors.accent : AppColors.darkInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (isPr) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'PR',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (set.rpe > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.darkSurfaceAlt,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'RPE ${formatWorkoutNumber(set.rpe)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RestDividerRow extends StatelessWidget {
  const _RestDividerRow({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          const SizedBox(width: 38),
          const Icon(
            Icons.timer_outlined,
            size: 13,
            color: AppColors.darkMuted,
          ),
          const SizedBox(width: 5),
          Text(
            '${formatClock(duration)} rest',
            semanticsLabel: '${formatDurationCompact(duration)} rest',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.darkMuted,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Divider(height: 1, color: AppColors.darkBorder),
          ),
        ],
      ),
    );
  }
}
