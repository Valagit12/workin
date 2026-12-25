import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:path_drawing/path_drawing.dart';

import '../appconstants.dart';

/// Exact front & back muscle SVG paths from `BODY` in the prototype
/// (`viewBox="4 0 112 254"`). Each path defines the left half; the right half
/// is mirrored around x = 60 (`translate(120, 0) scale(-1, 1)`).
const Map<String, String> _frontBodyPaths = {
  'Neck': 'M54 28h6v14h-6z',
  'Traps': 'M53 32C50 38 44 41 37 43L53 43Z',
  'Side shoulders': 'M31 45C22 47 17 54 17 65L25 67C26 59 28 52 34 47Z',
  'Front shoulders': 'M36 46C31 51 28 58 27 67C33 64 38 58 41 50L42 45Z',
  'Chest': 'M44 45L59 45L59 71C52 75 42 74 36 67C41 60 43 53 44 45Z',
  'Biceps': 'M17 68L27 70C28 79 27 88 24 95L15 93C14 84 14 76 17 68Z',
  'Forearms': 'M14 96L24 98C24 109 20 121 16 131L8 129C8 117 10 106 14 96Z',
  'Abs': 'M49 77L59 76L59 119C54 118 50 114 48 109Z',
  'Obliques': 'M36 71C40 75 44 77 47 77L46 108L38 113C37 100 35 85 36 71Z',
  'Hip flexors': 'M39 116L47 111C50 117 54 121 59 122L59 131L52 131C46 128 41 123 38 120Z',
  'Outer thighs': 'M37 123C32 136 32 153 35 170L40 170C38 153 39 138 42 128Z',
  'Quads': 'M44 128C41 143 41 162 43 181C45 185 48 184 50 180C51 165 50 149 47 132Z',
  'Inner thighs': 'M49 133L59 134C60 149 59 167 53 181C53 165 52 149 49 133Z',
  'Shins': 'M43 189L55 189C56 203 54 221 52 237L45 237C41 221 40 203 43 189Z',
};

const Map<String, String> _backBodyPaths = {
  'Neck': 'M54 24h6v8h-6z',
  'Traps': 'M59 33L54 33C51 39 44 42 37 44C46 48 54 62 59 82Z',
  'Rear shoulders': 'M35 45C24 46 17 53 17 66L28 67C32 60 37 54 41 48Z',
  'Rotator cuff': 'M43 50C40 56 35 62 31 67L45 70L50 64C48 58 46 54 43 50Z',
  'Upper back': 'M34 70L51 67C55 74 57 81 58 89C49 87 40 81 35 76Z',
  'Lats': 'M34 79C41 85 50 90 58 92L55 104C48 106 44 110 41 113C37 102 35 91 34 79Z',
  'Lower back': 'M59 94L57 105C51 107 46 111 42 116L59 119Z',
  'Triceps': 'M17 68L28 70C29 79 28 88 24 95L15 93C13 84 14 76 17 68Z',
  'Forearms': 'M14 96L24 98C24 109 20 121 16 131L8 129C8 117 10 106 14 96Z',
  'Glutes': 'M41 118L59 121L59 145C51 149 42 147 37 141C36 132 38 124 41 118Z',
  'Hamstrings': 'M38 146C45 151 53 151 59 148C60 161 58 175 54 185L43 185C40 173 37 159 38 146Z',
  'Calves': 'M43 189L55 189C59 203 56 215 53 225L52 238L46 238L45 225C40 215 39 203 43 189Z',
};

const String _skinLimbsSvg =
    'M8 131L16 133C16 142 13 148 9 148C6 146 6 138 8 131Z'
    'M112 131L104 133C104 142 107 148 111 148C114 146 114 138 112 131Z'
    'M45 239L52 239L53 251L39 251C40 246 43 243 45 239Z'
    'M75 239L68 239L67 251L81 251C80 246 77 243 75 239Z';

const double _vbMinX = 4.0;
const double _vbWidth = 112.0;
const double _vbHeight = 254.0;

final Matrix4 _mirrorMatrix = Matrix4.identity()
  ..translateByDouble(120.0, 0.0, 0.0, 1.0)
  ..scaleByDouble(-1.0, 1.0, 1.0, 1.0);

class _CompiledMuscle {
  _CompiledMuscle(this.name, this.left)
    : right = left.transform(_mirrorMatrix.storage);

  final String name;
  final Path left;
  final Path right;

  bool contains(Offset point) => left.contains(point) || right.contains(point);

  Rect get bounds => left.getBounds().expandToInclude(right.getBounds());
}

final List<_CompiledMuscle> _frontMuscles = [
  for (final e in _frontBodyPaths.entries)
    _CompiledMuscle(e.key, parseSvgPathData(e.value)),
];

final List<_CompiledMuscle> _backMuscles = [
  for (final e in _backBodyPaths.entries)
    _CompiledMuscle(e.key, parseSvgPathData(e.value)),
];

final Path _skinLimbsPath = parseSvgPathData(_skinLimbsSvg);

/// Small read-only front+back body figure preview (used on the exercise form).
class MuscleBodyPreview extends StatelessWidget {
  const MuscleBodyPreview({
    super.key,
    required this.selectedMuscles,
    this.height = 72,
  });

  final List<String> selectedMuscles;
  final double height;

  @override
  Widget build(BuildContext context) {
    final figureWidth = height * (_vbWidth / _vbHeight);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: figureWidth,
            height: height,
            child: CustomPaint(
              painter: _BodyFigurePainter(
                muscles: _frontMuscles,
                selected: selectedMuscles.toSet(),
                interactive: false,
                onToggle: null,
              ),
            ),
          ),
          const SizedBox(width: 2),
          SizedBox(
            width: figureWidth,
            height: height,
            child: CustomPaint(
              painter: _BodyFigurePainter(
                muscles: _backMuscles,
                selected: selectedMuscles.toSet(),
                interactive: false,
                onToggle: null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive front+back body heatmap shaded by per-muscle volume intensity
/// (`0.0..1.0`). Tapping a muscle invokes [onTapMuscle].
class MuscleVolumeMap extends StatelessWidget {
  const MuscleVolumeMap({
    super.key,
    required this.intensities,
    this.height = 148,
    this.onTapMuscle,
  });

  final Map<String, double> intensities;
  final double height;
  final ValueChanged<String>? onTapMuscle;

  @override
  Widget build(BuildContext context) {
    final figureWidth = height * (_vbWidth / _vbHeight);

    Widget buildFigure(String label, List<_CompiledMuscle> muscles) {
      return Semantics(
        label: label,
        child: SizedBox(
          width: figureWidth,
          height: height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTapMuscle == null
                ? null
                : (details) {
                    final hit = _hitTestMuscleInList(
                      muscles,
                      details.localPosition,
                      Size(figureWidth, height),
                    );
                    if (hit != null) onTapMuscle!(hit);
                  },
            child: CustomPaint(
              size: Size(figureWidth, height),
              painter: _BodyFigurePainter(
                muscles: muscles,
                selected: const {},
                intensities: intensities,
                interactive: onTapMuscle != null,
                onToggle: onTapMuscle,
                textDirection: Directionality.of(context),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        buildFigure('Front volume map', _frontMuscles),
        const SizedBox(width: 14),
        buildFigure('Back volume map', _backMuscles),
      ],
    );
  }
}

/// Controller exposing global-coordinate hit-testing for [MuscleBodyChooser]
/// so press-and-hold drag-to-pick overlays can resolve the muscle under a finger.
class MuscleBodyChooserController {
  String? Function(Offset globalPosition)? _hitTest;

  String? hitTestGlobalPosition(Offset globalPosition) =>
      _hitTest?.call(globalPosition);
}

/// Interactive front & back body diagram + Full body & Cardio tiles.
class MuscleBodyChooser extends StatefulWidget {
  const MuscleBodyChooser({
    super.key,
    required this.selectedMuscles,
    required this.onToggleMuscle,
    this.highlightedMuscle,
    this.controller,
  });

  final List<String> selectedMuscles;
  final ValueChanged<String> onToggleMuscle;
  final String? highlightedMuscle;
  final MuscleBodyChooserController? controller;

  @override
  State<MuscleBodyChooser> createState() => _MuscleBodyChooserState();
}

class _MuscleBodyChooserState extends State<MuscleBodyChooser> {
  final GlobalKey _frontKey = GlobalKey();
  final GlobalKey _backKey = GlobalKey();
  final GlobalKey _fullBodyKey = GlobalKey();
  final GlobalKey _cardioKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.controller?._hitTest = _hitTestGlobal;
  }

  @override
  void didUpdateWidget(covariant MuscleBodyChooser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._hitTest = null;
      widget.controller?._hitTest = _hitTestGlobal;
    }
  }

  @override
  void dispose() {
    widget.controller?._hitTest = null;
    super.dispose();
  }

  String? _hitTestGlobal(Offset globalPos) {
    String? checkFigure(GlobalKey key, List<_CompiledMuscle> muscles) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return null;
      final local = box.globalToLocal(globalPos);
      if (local.dx < -16 ||
          local.dy < -16 ||
          local.dx > box.size.width + 16 ||
          local.dy > box.size.height + 16) {
        return null;
      }
      return _hitTestMuscleInList(muscles, local, box.size);
    }

    bool insideKey(GlobalKey key) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return false;
      final local = box.globalToLocal(globalPos);
      return local.dx >= 0 &&
          local.dy >= 0 &&
          local.dx <= box.size.width &&
          local.dy <= box.size.height;
    }

    if (insideKey(_fullBodyKey)) return 'Full body';
    if (insideKey(_cardioKey)) return 'Cardio';
    return checkFigure(_frontKey, _frontMuscles) ??
        checkFigure(_backKey, _backMuscles);
  }

  @override
  Widget build(BuildContext context) {
    final selectedSet = widget.selectedMuscles.toSet();
    if (widget.highlightedMuscle != null) {
      selectedSet.add(widget.highlightedMuscle!);
    }
    final maxFigureHeight = math.min(
      MediaQuery.sizeOf(context).height * 0.44,
      360.0,
    );

    final headerText = widget.highlightedMuscle != null
        ? widget.highlightedMuscle!
        : widget.selectedMuscles.join(', ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Text(
              headerText,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                height: 1.3,
                color: AppColors.accent,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _InteractiveBodyFigure(
                paintKey: _frontKey,
                label: 'Front body muscles',
                muscles: _frontMuscles,
                selected: selectedSet,
                maxHeight: maxFigureHeight,
                onToggle: widget.onToggleMuscle,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _InteractiveBodyFigure(
                paintKey: _backKey,
                label: 'Back body muscles',
                muscles: _backMuscles,
                selected: selectedSet,
                maxHeight: maxFigureHeight,
                onToggle: widget.onToggleMuscle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: KeyedSubtree(
                key: _fullBodyKey,
                child: _SpecialMuscleTile(
                  label: 'Full body',
                  selected: selectedSet.contains('Full body'),
                  onTap: () => widget.onToggleMuscle('Full body'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: KeyedSubtree(
                key: _cardioKey,
                child: _SpecialMuscleTile(
                  label: 'Cardio',
                  selected: selectedSet.contains('Cardio'),
                  onTap: () => widget.onToggleMuscle('Cardio'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Shows the MuscleBodyChooser inside a modal bottom sheet and returns the
/// updated ordered list of muscles (or null if dismissed via barrier without Done).
Future<List<String>?> showMuscleChooserSheet(
  BuildContext context, {
  required List<String> initialMuscles,
  bool showClear = false,
}) async {
  var current = List<String>.of(initialMuscles);

  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          void toggle(String muscle) {
            setSheetState(() {
              if (current.contains(muscle)) {
                current.remove(muscle);
              } else {
                current.add(muscle);
              }
            });
          }

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.92,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tap the muscles',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () =>
                              Navigator.of(sheetContext).pop(current),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: SingleChildScrollView(
                        child: MuscleBodyChooser(
                          selectedMuscles: current,
                          onToggleMuscle: toggle,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (showClear && current.isNotEmpty) ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(<String>[]),
                              child: const Text('Clear'),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(current),
                            child: const Text('Done'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _SpecialMuscleTile extends StatelessWidget {
  const _SpecialMuscleTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.darkSurfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: selected ? AppColors.accent : AppColors.darkInk,
            ),
          ),
        ),
      ),
    );
  }
}

String? _hitTestMuscleInList(
  List<_CompiledMuscle> muscles,
  Offset localPos,
  Size size,
) {
  final transform = _FigureTransform.forSize(size);
  final svgPoint = transform.toSvg(localPos);

  for (final muscle in muscles.reversed) {
    if (muscle.contains(svgPoint)) return muscle.name;
  }

  for (final radius in const [4.0, 8.0, 12.0, 16.0]) {
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final candidate = transform.toSvg(
        Offset(
          localPos.dx + radius * math.cos(angle),
          localPos.dy + radius * math.sin(angle),
        ),
      );
      for (final muscle in muscles.reversed) {
        if (muscle.contains(candidate)) return muscle.name;
      }
    }
  }

  return null;
}

class _InteractiveBodyFigure extends StatelessWidget {
  const _InteractiveBodyFigure({
    this.paintKey,
    required this.label,
    required this.muscles,
    required this.selected,
    required this.maxHeight,
    required this.onToggle,
  });

  final GlobalKey? paintKey;
  final String label;
  final List<_CompiledMuscle> muscles;
  final Set<String> selected;
  final double maxHeight;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: AspectRatio(
          aspectRatio: _vbWidth / _vbHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final hit = _hitTestMuscleInList(
                    muscles,
                    details.localPosition,
                    size,
                  );
                  if (hit != null) {
                    onToggle(hit);
                  }
                },
                child: CustomPaint(
                  key: paintKey,
                  size: size,
                  painter: _BodyFigurePainter(
                    muscles: muscles,
                    selected: selected,
                    interactive: true,
                    onToggle: onToggle,
                    textDirection: Directionality.of(context),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FigureTransform {
  _FigureTransform._(this.scale, this.dx, this.dy);

  factory _FigureTransform.forSize(Size size) {
    final sx = size.width / _vbWidth;
    final sy = size.height / _vbHeight;
    final scale = math.min(sx, sy);
    final dx = (size.width - _vbWidth * scale) / 2 - _vbMinX * scale;
    final dy = (size.height - _vbHeight * scale) / 2;
    return _FigureTransform._(scale, dx, dy);
  }

  final double scale;
  final double dx;
  final double dy;

  Offset toSvg(Offset local) =>
      Offset((local.dx - dx) / scale, (local.dy - dy) / scale);

  Rect toWidgetRect(Rect svgRect) => Rect.fromLTRB(
    svgRect.left * scale + dx,
    svgRect.top * scale + dy,
    svgRect.right * scale + dx,
    svgRect.bottom * scale + dy,
  );
}

class _BodyFigurePainter extends CustomPainter {
  const _BodyFigurePainter({
    required this.muscles,
    required this.selected,
    required this.interactive,
    required this.onToggle,
    this.intensities,
    this.textDirection = TextDirection.ltr,
  });

  final List<_CompiledMuscle> muscles;
  final Set<String> selected;
  final Map<String, double>? intensities;
  final bool interactive;
  final ValueChanged<String>? onToggle;
  final TextDirection textDirection;

  static const _skinColor = Color(0xFF30332B);
  static const _idleMuscleColor = Color(0xFF53574B);
  static const _heatmapIdleColor = Color(0xFF3C4036);
  static const _heatmapLowColor = Color(0xFF5C7329);

  Color _fillColorFor(String muscleName) {
    final map = intensities;
    if (map != null) {
      final level = (map[muscleName] ?? 0).clamp(0.0, 1.0);
      if (level <= 0) return _heatmapIdleColor;
      return Color.lerp(_heatmapLowColor, AppColors.accent, level)!;
    }
    return selected.contains(muscleName) ? AppColors.accent : _idleMuscleColor;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = _FigureTransform.forSize(size);
    canvas.save();
    canvas.translate(t.dx, t.dy);
    canvas.scale(t.scale, t.scale);

    final skinFill = Paint()
      ..color = _skinColor
      ..style = PaintingStyle.fill;
    final skinStroke = Paint()
      ..color = _skinColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;

    // Head + hands/feet + underlying body silhouette.
    final headRect = Rect.fromCenter(
      center: const Offset(60, 15),
      width: 20,
      height: 26,
    );
    canvas.drawOval(headRect, skinFill);
    canvas.drawOval(headRect, skinStroke);
    canvas.drawPath(_skinLimbsPath, skinFill);
    canvas.drawPath(_skinLimbsPath, skinStroke);

    for (final m in muscles) {
      canvas.drawPath(m.left, skinFill);
      canvas.drawPath(m.left, skinStroke);
      canvas.drawPath(m.right, skinFill);
      canvas.drawPath(m.right, skinStroke);
    }

    // Individual muscle overlays.
    final strokePaint = Paint()
      ..color = _skinColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final m in muscles) {
      final fillPaint = Paint()
        ..color = _fillColorFor(m.name)
        ..style = PaintingStyle.fill;
      canvas.drawPath(m.left, fillPaint);
      canvas.drawPath(m.right, fillPaint);
      if (interactive) {
        canvas.drawPath(m.left, strokePaint);
        canvas.drawPath(m.right, strokePaint);
      }
    }

    canvas.restore();
  }

  @override
  SemanticsBuilderCallback? get semanticsBuilder {
    if (!interactive) return null;
    return (Size size) {
      final t = _FigureTransform.forSize(size);
      return [
        for (final m in muscles)
          CustomPainterSemantics(
            rect: t.toWidgetRect(m.bounds),
            properties: SemanticsProperties(
              label: m.name,
              textDirection: textDirection,
              button: true,
              toggled: selected.contains(m.name),
              onTap: onToggle == null ? null : () => onToggle!(m.name),
            ),
          ),
      ];
    };
  }

  @override
  bool shouldRepaint(covariant _BodyFigurePainter oldDelegate) {
    if (oldDelegate.interactive != interactive ||
        oldDelegate.muscles != muscles ||
        oldDelegate.selected.length != selected.length ||
        !oldDelegate.selected.containsAll(selected)) {
      return true;
    }
    final oldMap = oldDelegate.intensities;
    final newMap = intensities;
    if (identical(oldMap, newMap)) return false;
    if (oldMap == null || newMap == null || oldMap.length != newMap.length) {
      return true;
    }
    for (final entry in newMap.entries) {
      if (oldMap[entry.key] != entry.value) return true;
    }
    return false;
  }
}
