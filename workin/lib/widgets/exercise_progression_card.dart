import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';
import '../data/exercise_progression.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import '../models/workout_result.dart';

/// Interactive progression card showing PR, trend delta, metric switcher, and
/// a touch-to-scrub dark/lime line chart across an exercise's history.
class ExerciseProgressionCard extends StatefulWidget {
  const ExerciseProgressionCard({
    super.key,
    required this.exercise,
    required this.sessions,
  });

  final ExerciseDefinition exercise;
  final List<ExerciseHistorySession> sessions;

  @override
  State<ExerciseProgressionCard> createState() =>
      _ExerciseProgressionCardState();
}

class _ExerciseProgressionCardState extends State<ExerciseProgressionCard> {
  ProgressionMetric? _selectedMetric;
  int? _scrubIndex;

  @override
  Widget build(BuildContext context) {
    final metrics = availableProgressionMetrics(
      widget.exercise,
      widget.sessions,
    );
    if (metrics.isEmpty) return const SizedBox.shrink();

    final metric =
        (_selectedMetric != null && metrics.contains(_selectedMetric))
        ? _selectedMetric!
        : metrics.first;

    final series = buildProgressionSeries(
      exercise: widget.exercise,
      sessions: widget.sessions,
      metric: metric,
    );
    if (series.points.isEmpty) return const SizedBox.shrink();

    final safeScrub =
        (_scrubIndex != null &&
            _scrubIndex! >= 0 &&
            _scrubIndex! < series.points.length)
        ? _scrubIndex
        : null;
    final inspected = safeScrub != null ? series.points[safeScrub] : null;

    final delta = series.delta;
    final deltaColor = delta == null || delta.abs() < 0.05
        ? AppColors.darkMuted
        : delta > 0
        ? AppColors.accent
        : const Color(0xFFFFB4AB);

    final overallPct = series.overallPercent;
    final String? overallBadge;
    if (overallPct != null && overallPct.abs() >= 0.5) {
      final sign = overallPct > 0 ? '+' : '−';
      overallBadge = '$sign${overallPct.abs().round()}% overall';
    } else {
      overallBadge = null;
    }

    String axisEndLabel(ProgressionPoint p, int index) {
      final firstDate = formatRelativeDate(series.points.first.performedAt);
      final lastDate = formatRelativeDate(series.points.last.performedAt);
      if (firstDate == lastDate && series.points.length >= 2) {
        return 'Session ${index + 1}';
      }
      return formatRelativeDate(p.performedAt);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top bar: section title + compact metric switcher.
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Progress',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (metrics.length > 1)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.darkSurfaceAlt,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final m in metrics)
                        GestureDetector(
                          onTap: m == metric
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _selectedMetric = m;
                                    _scrubIndex = null;
                                  });
                                },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: m == metric
                                  ? AppColors.accent
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              m.shortLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: m == metric
                                    ? AppColors.lightInk
                                    : AppColors.darkMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Stats row: Personal Best on the left, Latest + delta on the right
          // (or the scrubbed session's details while touching the chart).
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      inspected != null
                          ? formatRelativeDate(inspected.performedAt)
                          : metric.headlineLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inspected != null
                          ? inspected.valueLabel
                          : series.bestLabel,
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if ((inspected?.detailLabel ?? series.bestDetail)
                        .isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        inspected != null
                            ? inspected.detailLabel
                            : [
                                series.bestDetail,
                                if (overallBadge != null) overallBadge,
                              ].join(' · '),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.darkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (inspected != null && inspected.isPr)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Text(
                    'PR',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: AppColors.accent,
                    ),
                  ),
                )
              else if (inspected == null && series.points.length >= 2)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Latest',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          series.latestLabel,
                          style: const TextStyle(
                            fontSize: 20,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (series.deltaLabel != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: deltaColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              series.deltaLabel!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: deltaColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
            ],
          ),

          // Progression graph (always visible; shows baseline dot for 1 session,
          // full trend curve + starting baseline for 2+ sessions).
          const SizedBox(height: 14),
          _InteractiveProgressionChart(
            points: series.points,
            metric: metric,
            inMinutes: widget.exercise.isCardio,
            selectedIndex: safeScrub,
            onScrubChanged: (idx) {
              if (idx != _scrubIndex) {
                if (idx != null) HapticFeedback.selectionClick();
                setState(() => _scrubIndex = idx);
              }
            },
          ),
          const SizedBox(height: 6),
          if (series.points.length >= 2)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  axisEndLabel(series.points.first, 0),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.darkMuted,
                  ),
                ),
                Text(
                  axisEndLabel(series.points.last, series.points.length - 1),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.darkMuted,
                  ),
                ),
              ],
            )
          else
            const Text(
              'Starting point · log another session to see your trend',
              style: TextStyle(fontSize: 11, color: AppColors.darkMuted),
            ),
        ],
      ),
    );
  }
}

class _InteractiveProgressionChart extends StatelessWidget {
  const _InteractiveProgressionChart({
    required this.points,
    required this.metric,
    required this.inMinutes,
    required this.selectedIndex,
    required this.onScrubChanged,
  });

  final List<ProgressionPoint> points;
  final ProgressionMetric metric;
  final bool inMinutes;
  final int? selectedIndex;
  final ValueChanged<int?> onScrubChanged;

  static const double _rightAxisWidth = 42;
  static const double _leftPad = 6;

  int _indexForX(double dx, double width) {
    if (points.length <= 1) return 0;
    final plotWidth = math.max(1.0, width - _rightAxisWidth - _leftPad);
    final t = ((dx - _leftPad) / plotWidth).clamp(0.0, 1.0);
    return (t * (points.length - 1)).round().clamp(0, points.length - 1);
  }

  String _axisLabel(double v) {
    return switch (metric) {
      ProgressionMetric.bestTime =>
        formatDurationCompact(Duration(seconds: v.round())),
      ProgressionMetric.totalTime => inMinutes
          ? '${formatWorkoutNumber(v / 60)}m'
          : formatDurationCompact(Duration(seconds: v.round())),
      _ => formatWorkoutNumber(v),
    };
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 156,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => onScrubChanged(_indexForX(d.localPosition.dx, width)),
            onHorizontalDragStart: (d) =>
                onScrubChanged(_indexForX(d.localPosition.dx, width)),
            onHorizontalDragUpdate: (d) =>
                onScrubChanged(_indexForX(d.localPosition.dx, width)),
            onHorizontalDragEnd: (_) => onScrubChanged(null),
            child: CustomPaint(
              size: Size(width, 156),
              painter: _ProgressionChartPainter(
                points: points,
                selectedIndex: selectedIndex,
                axisFormatter: _axisLabel,
                rightAxisWidth: _rightAxisWidth,
                leftPad: _leftPad,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProgressionChartPainter extends CustomPainter {
  const _ProgressionChartPainter({
    required this.points,
    required this.selectedIndex,
    required this.axisFormatter,
    required this.rightAxisWidth,
    required this.leftPad,
  });

  final List<ProgressionPoint> points;
  final int? selectedIndex;
  final String Function(double) axisFormatter;
  final double rightAxisWidth;
  final double leftPad;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const topPad = 14.0;
    const bottomPad = 12.0;
    final plotLeft = leftPad;
    final plotRight = size.width - rightAxisWidth;
    final plotWidth = math.max(1.0, plotRight - plotLeft);
    final plotTop = topPad;
    final plotBottom = size.height - bottomPad;
    final plotHeight = math.max(1.0, plotBottom - plotTop);

    // Single-session baseline view: horizontal reference line + glowing start dot.
    if (points.length == 1) {
      final midY = plotTop + plotHeight / 2;
      final dashPaint = Paint()
        ..color = AppColors.darkBorder
        ..strokeWidth = 1.2;
      for (var x = plotLeft; x < plotRight; x += 8) {
        canvas.drawLine(
          Offset(x, midY),
          Offset(math.min(x + 4, plotRight), midY),
          dashPaint,
        );
      }
      final dot = Offset(plotLeft + plotWidth * 0.15, midY);
      canvas.drawCircle(
        dot,
        10,
        Paint()..color = AppColors.accent.withValues(alpha: 0.22),
      );
      canvas.drawCircle(dot, 5, Paint()..color = AppColors.accent);

      final tp = TextPainter(
        text: TextSpan(
          text: axisFormatter(points.first.value),
          style: const TextStyle(
            color: AppColors.darkMuted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rightAxisWidth - 4);
      tp.paint(canvas, Offset(plotRight + 6, midY - tp.height / 2));
      return;
    }

    var minVal = points.first.value;
    var maxVal = points.first.value;
    for (final p in points) {
      if (p.value < minVal) minVal = p.value;
      if (p.value > maxVal) maxVal = p.value;
    }

    // Pad vertical range slightly so flat lines sit cleanly in the middle.
    final span = maxVal - minVal;
    final yMin = span < 0.001 ? math.max(0.0, minVal - 1) : minVal - span * 0.12;
    final yMax = span < 0.001 ? maxVal + 1 : maxVal + span * 0.12;
    final ySpan = math.max(0.001, yMax - yMin);

    Offset coord(int i) {
      final x = plotLeft + (i / (points.length - 1)) * plotWidth;
      final norm = ((points[i].value - yMin) / ySpan).clamp(0.0, 1.0);
      final y = plotBottom - norm * plotHeight;
      return Offset(x, y);
    }

    // Subtle horizontal grid lines + right-aligned axis labels (top, mid, bottom).
    final gridPaint = Paint()
      ..color = AppColors.darkBorder.withValues(alpha: 0.65)
      ..strokeWidth = 1;

    final gridValues = [maxVal, (maxVal + minVal) / 2, minVal];
    for (var i = 0; i < gridValues.length; i++) {
      final gv = gridValues[i];
      if (i == 1 && span < 0.001) continue;
      final norm = ((gv - yMin) / ySpan).clamp(0.0, 1.0);
      final y = plotBottom - norm * plotHeight;
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: axisFormatter(gv),
          style: const TextStyle(
            color: AppColors.darkMuted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rightAxisWidth - 4);
      tp.paint(canvas, Offset(plotRight + 6, y - tp.height / 2));
    }

    final coords = [for (var i = 0; i < points.length; i++) coord(i)];

    // Subtle dashed baseline at starting session value so progress stands out.
    final startY = coords.first.dy;
    final basePaint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    for (var x = plotLeft; x < plotRight; x += 8) {
      canvas.drawLine(
        Offset(x, startY),
        Offset(math.min(x + 4, plotRight), startY),
        basePaint,
      );
    }

    // Smooth path + gradient area fill under the line.
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 1; i < coords.length; i++) {
      final prev = coords[i - 1];
      final curr = coords[i];
      final midX = (prev.dx + curr.dx) / 2;
      linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(coords.last.dx, plotBottom)
      ..lineTo(coords.first.dx, plotBottom)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.accent.withValues(alpha: 0.24),
          AppColors.accent.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTRB(plotLeft, plotTop, plotRight, plotBottom));
    canvas.drawPath(areaPath, areaPaint);

    final linePaint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    // Crosshair for active scrub index.
    if (selectedIndex != null) {
      final c = coords[selectedIndex!];
      final guidePaint = Paint()
        ..color = AppColors.accent.withValues(alpha: 0.45)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(c.dx, plotTop), Offset(c.dx, plotBottom), guidePaint);
    }

    // Data point dots (hide regular dots when very dense; always keep PR & selected).
    final showAllDots = points.length <= 16;
    final dotFill = Paint()..color = AppColors.darkSurface;
    final dotStroke = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    final prFill = Paint()..color = AppColors.accent;

    for (var i = 0; i < coords.length; i++) {
      final isSel = i == selectedIndex;
      final isPr = points[i].isPr;
      if (!showAllDots && !isSel && !isPr && i != coords.length - 1) continue;
      final c = coords[i];
      if (isSel) {
        canvas.drawCircle(
          c,
          9,
          Paint()..color = AppColors.accent.withValues(alpha: 0.24),
        );
        canvas.drawCircle(c, 5, prFill);
      } else if (isPr) {
        canvas.drawCircle(c, 4.5, prFill);
      } else {
        canvas.drawCircle(c, 3.5, dotFill);
        canvas.drawCircle(c, 3.5, dotStroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressionChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}
