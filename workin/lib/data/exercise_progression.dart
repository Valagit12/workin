import 'dart:math' as math;

import '../models/exercise_definition.dart';
import '../models/workout_result.dart';
import 'exercise_store.dart';

/// Metrics available for plotting an exercise's progression over time.
enum ProgressionMetric {
  bestWeight,
  estimated1Rm,
  bestReps,
  totalReps,
  bestTime,
  totalTime,
  distance,
}

extension ProgressionMetricMeta on ProgressionMetric {
  String get shortLabel => switch (this) {
    ProgressionMetric.bestWeight => 'Weight',
    ProgressionMetric.estimated1Rm => 'Est. 1RM',
    ProgressionMetric.bestReps => 'Reps',
    ProgressionMetric.totalReps => 'Total reps',
    ProgressionMetric.bestTime => 'Best time',
    ProgressionMetric.totalTime => 'Total time',
    ProgressionMetric.distance => 'Distance',
  };

  String get headlineLabel => switch (this) {
    ProgressionMetric.bestWeight => 'Personal Best',
    ProgressionMetric.estimated1Rm => 'Estimated One-Rep Max',
    ProgressionMetric.bestReps => 'Most reps in a set',
    ProgressionMetric.totalReps => 'Most total reps',
    ProgressionMetric.bestTime => 'Longest set',
    ProgressionMetric.totalTime => 'Longest session',
    ProgressionMetric.distance => 'Best distance',
  };
}

/// One chronological session point on an exercise's progression chart.
class ProgressionPoint {
  const ProgressionPoint({
    required this.performedAt,
    required this.value,
    required this.valueLabel,
    required this.detailLabel,
    required this.isPr,
  });

  final DateTime performedAt;
  final double value;
  final String valueLabel;
  final String detailLabel;
  final bool isPr;
}

/// Computed progression series and headline stats for one metric.
class ProgressionSeries {
  const ProgressionSeries({
    required this.metric,
    required this.points,
    required this.bestValue,
    required this.bestLabel,
    required this.bestDetail,
    required this.latestLabel,
    required this.delta,
    required this.deltaLabel,
    required this.overallPercent,
  });

  final ProgressionMetric metric;

  /// Chronological (oldest -> newest) session points.
  final List<ProgressionPoint> points;
  final double bestValue;
  final String bestLabel;
  final String bestDetail;
  final String latestLabel;

  /// Difference between latest session and previous session (null if < 2).
  final double? delta;

  /// Formatted difference vs. previous session, e.g. "+2.5" or "-10s".
  final String? deltaLabel;

  /// Percentage change from the first recorded session to the latest (null if < 2 or start == 0).
  final double? overallPercent;
}

/// Epley estimated 1-rep max (returns raw weight for singles or non-positive reps).
double estimateOneRepMax(double weight, double reps) {
  if (weight <= 0) return 0;
  if (reps <= 1) return weight;
  return weight * (1 + reps / 30.0);
}

/// Returns the ordered list of progression metrics appropriate for [exercise]
/// given its recorded [sessions].
List<ProgressionMetric> availableProgressionMetrics(
  ExerciseDefinition exercise,
  List<ExerciseHistorySession> sessions,
) {
  final allSets = [for (final s in sessions) ...s.sets];
  if (allSets.isEmpty) return const [];

  final strengthSets = allSets.whereType<StrengthExerciseSet>().toList();
  final timedSets = allSets.whereType<TimedExerciseSet>().toList();

  if (exercise.isCardio || (timedSets.isNotEmpty && strengthSets.isEmpty)) {
    final hasDistance = timedSets.any((s) => s.distance > 0);
    if (exercise.isCardio) {
      return [
        ProgressionMetric.totalTime,
        if (hasDistance) ProgressionMetric.distance,
      ];
    }
    return [ProgressionMetric.bestTime, ProgressionMetric.totalTime];
  }

  final hasWeight = strengthSets.any((s) => s.weight > 0);
  if (!hasWeight) {
    return const [ProgressionMetric.bestReps, ProgressionMetric.totalReps];
  }

  return const [
    ProgressionMetric.bestWeight,
    ProgressionMetric.estimated1Rm,
  ];
}

/// Builds a chronological [ProgressionSeries] for [metric] across [sessions].
ProgressionSeries buildProgressionSeries({
  required ExerciseDefinition exercise,
  required List<ExerciseHistorySession> sessions,
  required ProgressionMetric metric,
}) {
  // Sessions come newest-first from historySessionsForExercise; sort oldest-first.
  final ordered = List<ExerciseHistorySession>.of(sessions)
    ..sort((a, b) => a.performedAt.compareTo(b.performedAt));

  final rawPoints = <({DateTime at, double value, String label, String detail})>[];

  for (final session in ordered) {
    final point = _extractSessionPoint(
      session: session,
      metric: metric,
      inMinutes: exercise.isCardio,
    );
    if (point != null) {
      rawPoints.add(point);
    }
  }

  if (rawPoints.isEmpty) {
    return ProgressionSeries(
      metric: metric,
      points: const [],
      bestValue: 0,
      bestLabel: '—',
      bestDetail: '',
      latestLabel: '—',
      delta: null,
      deltaLabel: null,
      overallPercent: null,
    );
  }

  // Track running PRs so every milestone dot can be highlighted.
  var runningBest = double.negativeInfinity;
  var bestIndex = 0;
  final points = <ProgressionPoint>[];

  for (var i = 0; i < rawPoints.length; i++) {
    final p = rawPoints[i];
    final isNewPr = p.value > runningBest && p.value > 0;
    if (p.value > runningBest) {
      runningBest = p.value;
      bestIndex = i;
    }
    points.add(
      ProgressionPoint(
        performedAt: p.at,
        value: p.value,
        valueLabel: p.label,
        detailLabel: p.detail,
        isPr: isNewPr && i > 0,
      ),
    );
  }

  // Always mark the overall highest point as PR when > 0.
  final best = rawPoints[bestIndex];
  if (best.value > 0) {
    final existing = points[bestIndex];
    points[bestIndex] = ProgressionPoint(
      performedAt: existing.performedAt,
      value: existing.value,
      valueLabel: existing.valueLabel,
      detailLabel: existing.detailLabel,
      isPr: true,
    );
  }

  double? delta;
  String? deltaLabel;
  double? overallPercent;
  if (rawPoints.length >= 2) {
    final prev = rawPoints[rawPoints.length - 2].value;
    final curr = rawPoints.last.value;
    delta = curr - prev;
    deltaLabel = _formatDelta(delta, metric, inMinutes: exercise.isCardio);
    final first = rawPoints.first.value;
    if (first > 0) {
      overallPercent = ((curr - first) / first) * 100;
    }
  }

  return ProgressionSeries(
    metric: metric,
    points: points,
    bestValue: best.value,
    bestLabel: best.label,
    bestDetail: best.detail,
    latestLabel: rawPoints.last.label,
    delta: delta,
    deltaLabel: deltaLabel,
    overallPercent: overallPercent,
  );
}

({DateTime at, double value, String label, String detail})?
_extractSessionPoint({
  required ExerciseHistorySession session,
  required ProgressionMetric metric,
  required bool inMinutes,
}) {
  final strength = session.sets.whereType<StrengthExerciseSet>().toList();
  final timed = session.sets.whereType<TimedExerciseSet>().toList();

  switch (metric) {
    case ProgressionMetric.bestWeight:
      if (strength.isEmpty) return null;
      StrengthExerciseSet top = strength.first;
      for (final s in strength.skip(1)) {
        if (s.weight > top.weight ||
            (s.weight == top.weight && s.reps > top.reps)) {
          top = s;
        }
      }
      return (
        at: session.performedAt,
        value: top.weight,
        label: formatWorkoutNumber(top.weight),
        detail: formatCompactSet(top),
      );

    case ProgressionMetric.estimated1Rm:
      if (strength.isEmpty) return null;
      StrengthExerciseSet? topSet;
      var best1Rm = 0.0;
      for (final s in strength) {
        final est = estimateOneRepMax(s.weight, s.reps);
        if (est > best1Rm) {
          best1Rm = est;
          topSet = s;
        }
      }
      if (topSet == null || best1Rm <= 0) return null;
      final rounded = (best1Rm * 2).round() / 2;
      return (
        at: session.performedAt,
        value: rounded,
        label: formatWorkoutNumber(rounded),
        detail: 'from ${formatCompactSet(topSet)}',
      );

    case ProgressionMetric.bestReps:
      if (strength.isEmpty) return null;
      StrengthExerciseSet topRepSet = strength.first;
      for (final s in strength.skip(1)) {
        if (s.reps > topRepSet.reps ||
            (s.reps == topRepSet.reps && s.weight > topRepSet.weight)) {
          topRepSet = s;
        }
      }
      return (
        at: session.performedAt,
        value: topRepSet.reps,
        label: '${formatWorkoutNumber(topRepSet.reps)} reps',
        detail: topRepSet.weight > 0
            ? 'at ${formatCompactSet(topRepSet)}'
            : '${strength.length} ${strength.length == 1 ? 'set' : 'sets'}',
      );

    case ProgressionMetric.totalReps:
      if (strength.isEmpty) return null;
      var sumReps = 0.0;
      for (final s in strength) {
        sumReps += s.reps;
      }
      return (
        at: session.performedAt,
        value: sumReps,
        label: '${formatWorkoutNumber(sumReps)} reps',
        detail: '${strength.length} ${strength.length == 1 ? 'set' : 'sets'}',
      );

    case ProgressionMetric.bestTime:
      if (timed.isEmpty) return null;
      var maxSec = 0;
      for (final s in timed) {
        maxSec = math.max(maxSec, s.duration.inSeconds);
      }
      return (
        at: session.performedAt,
        value: maxSec.toDouble(),
        label: formatDurationCompact(Duration(seconds: maxSec)),
        detail: '${timed.length} ${timed.length == 1 ? 'set' : 'sets'}',
      );

    case ProgressionMetric.totalTime:
      if (timed.isEmpty) return null;
      var totalSec = 0;
      for (final s in timed) {
        totalSec += s.duration.inSeconds;
      }
      final label = inMinutes
          ? '${formatWorkoutNumber(totalSec / 60)} min'
          : formatDurationCompact(Duration(seconds: totalSec));
      return (
        at: session.performedAt,
        value: totalSec.toDouble(),
        label: label,
        detail: '${timed.length} ${timed.length == 1 ? 'entry' : 'entries'}',
      );

    case ProgressionMetric.distance:
      final withDist = timed.where((s) => s.distance > 0).toList();
      if (withDist.isEmpty) return null;
      var totalDist = 0.0;
      for (final s in withDist) {
        totalDist += s.distance;
      }
      return (
        at: session.performedAt,
        value: totalDist,
        label: formatWorkoutNumber(totalDist),
        detail: '${withDist.length} ${withDist.length == 1 ? 'entry' : 'entries'}',
      );
  }
}

String? _formatDelta(
  double delta,
  ProgressionMetric metric, {
  required bool inMinutes,
}) {
  if (delta.abs() < 0.05) return null;
  final sign = delta > 0 ? '+' : '−';
  final mag = delta.abs();
  return switch (metric) {
    ProgressionMetric.bestWeight ||
    ProgressionMetric.estimated1Rm ||
    ProgressionMetric.distance => '$sign${formatWorkoutNumber(mag)}',
    ProgressionMetric.bestReps ||
    ProgressionMetric.totalReps => '$sign${formatWorkoutNumber(mag)} reps',
    ProgressionMetric.bestTime =>
      '$sign${formatDurationCompact(Duration(seconds: mag.round()))}',
    ProgressionMetric.totalTime => inMinutes
        ? '$sign${formatWorkoutNumber(mag / 60)} min'
        : '$sign${formatDurationCompact(Duration(seconds: mag.round()))}',
  };
}
