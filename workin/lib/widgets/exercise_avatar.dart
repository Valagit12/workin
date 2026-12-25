import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import '../appconstants.dart';
import '../data/exercise_photo_store.dart';
import '../models/exercise_definition.dart';
import '../models/exercise_taxonomy.dart';

/// Drawn exercise & equipment icon paths from the prototype (`viewBox="0 0 64 60"`).
/// Tuple: (lime accent path, muted grey path).
const Map<String, (String, String)> exerciseArtPaths = {
  'bench': (
    'M8 20h48M14 12v16M20 9v22M44 9v22M50 12v16',
    'M16 42h32M22 42v10M42 42v10M28 20v14M36 20v14',
  ),
  'squat': (
    'M8 18h48M14 10v16M50 10v16',
    'M32 14v8l-4 14 12 4-6 14M28 36l-8 6 2 12',
  ),
  'pull': (
    'M12 12h40M32 4v8',
    'M18 12l8 20h12l8-20M32 24v22M24 54l8-8 8 8',
  ),
  'db': (
    'M10 22v16M17 17v26M47 17v26M54 22v16',
    'M17 30h30',
  ),
  'cable': (
    'M12 6h40M20 6v14M20 20l14 14',
    'M12 6v48M52 6v48M6 54h12M46 54h12M28 40l12-12',
  ),
  'machine': (
    'M40 12v36M34 18h12M34 25h12M34 32h12',
    'M16 54h36M22 20v24h12M22 44v10M46 48v6',
  ),
  'body': (
    'M32 8a5 5 0 1 0 .1 0',
    'M32 20v18M20 26h24M24 54l8-16 8 16',
  ),
  'press': (
    'M20 26h22M42 18v16M50 14v26',
    'M12 12v28h16M20 40v14M10 54h30',
  ),
  'fly': (
    'M12 14v22M52 14v22M12 24h10M42 24h10',
    'M32 10v32M22 24c4 8 16 8 20 0M22 54h20M32 42v12',
  ),
  'pulldown': (
    'M8 20l8-6h32l8 6M32 6v8',
    'M22 40h20M32 40v14M20 54h24M24 30h16',
  ),
  'row': (
    'M30 22v18M30 31h16',
    'M50 10v44M10 40h16M14 40v14M40 54h16M8 54h12',
  ),
  'legpress': (
    'M38 8l18 18M33 32l14-15',
    'M8 24l10 18h12l3-10M10 54h36M18 42v12',
  ),
  'legext': (
    'M36 38l14 8M46 52l8-12',
    'M16 10v28h20M26 38v16M14 54h24',
  ),
  'legcurl': (
    'M40 28l12-6M50 12v14',
    'M8 28h32M14 28v26M34 28v26M8 54h32',
  ),
  'calf': (
    'M16 44l20-10 12 2',
    'M18 42L22 10M34 34l2-24M12 54h40M40 54V42',
  ),
  'hip': (
    'M44 18a8 8 0 1 1-16 0 8 8 0 0 1 16 0',
    'M8 38h12v16M20 32l16-2 14 4v20M44 54h12',
  ),
  'thigh': (
    'M12 28v16M52 28v16M18 40l14-14 14 14',
    'M32 8v18M22 54h20M32 40v14',
  ),
  'shoulder': (
    'M12 14h40M12 8v12M52 8v12',
    'M22 14v16h20V14M32 30v24M20 54h24',
  ),
  'raise': (
    'M8 24h12M44 24h12M8 18v12M56 18v12',
    'M32 6a4 4 0 1 0 .1 0M20 24h24M32 24v16M32 40l-7 14M32 40l7 14',
  ),
  'curl': (
    'M34 14h18M34 7v14M52 7v14',
    'M14 10v28h20l8-20M8 54h28M20 38v16',
  ),
  'pushdown': (
    'M18 28h24M30 8v20',
    'M12 8h40M52 8v46M42 54h16M18 28l-4 14M42 28l4 14',
  ),
  'crunch': (
    'M26 44L14 24M12 12a4 4 0 1 0 .1 0',
    'M8 48h22l10-18 12 18',
  ),
  'twist': (
    'M14 20c8-12 28-12 36 0M50 8v12H38',
    'M32 20v18M20 38h24M32 38v16M20 54h24',
  ),
  'smith': (
    'M6 26h52M13 18v16M51 18v16',
    'M21 6v48M43 6v48M14 54h14M36 54h14',
  ),
  'kettle': (
    'M46 40a14 14 0 1 1-28 0 14 14 0 0 1 28 0',
    'M24 28l-3-14h22l-3 14',
  ),
  'band': (
    'M12 14c22 0 18 32 40 32',
    'M12 6v16M52 38v16',
  ),
  'floorbar': (
    'M8 40h48M16 28v24M48 28v24',
    'M4 56h56M28 40l4-24 4 24',
  ),
  'dip': (
    'M8 24h16M40 24h16',
    'M12 24v30M52 24v30M32 6a4 4 0 1 0 .1 0M24 24l8-4 8 4M32 20v18l-6 10',
  ),
  'tread': (
    'M6 52h44',
    'M50 52l6-36H46M28 6a4 4 0 1 0 .1 0M28 18l-3 14 9 6-2 10M25 32l-9 10M20 24l8-4 10 6',
  ),
  'runner': (
    'M30 8a4 4 0 1 0 .1 0M20 28l10-7 12 7',
    'M30 21l-3 14 11 6-2 13M27 35l-13 12',
  ),
  'bike': (
    'M24 42a8 8 0 1 1-16 0 8 8 0 0 1 16 0M56 42a8 8 0 1 1-16 0 8 8 0 0 1 16 0',
    'M16 42l8-18h18l6 18M24 24l8 18 10-18M20 16h8M42 24l-2-10h8',
  ),
  'rower': (
    'M26 28h22',
    'M4 46h56M52 18v28M14 12a4 4 0 1 0 .1 0M14 24l4 14 12-6 10 14M14 26l12 2',
  ),
  'stairs': (
    'M8 52h12V40h12V28h12V16h12',
    'M12 32L40 6',
  ),
  'elliptical': (
    'M52 44c0 14-40 14-40 0s40-14 40 0',
    'M24 42L18 10M42 44l4-34M14 10h8M42 10h8',
  ),
  'plate': (
    'M52 30a20 20 0 1 1-40 0 20 20 0 0 1 40 0',
    'M37 30a5 5 0 1 1-10 0 5 5 0 0 1 10 0',
  ),
  'pushup': (
    'M8 48h48',
    'M14 24a4 4 0 1 0 .1 0M18 32l34 10M22 34v14',
  ),
  'carry': (
    'M8 40h14M42 40h14M8 34v12M22 34v12M42 34v12M56 34v12',
    'M32 6a4 4 0 1 0 .1 0M15 40l9-20h16l9 20M32 20v18l-6 16M32 38l6 16',
  ),
};

const Map<String, String> equipmentArtKey = {
  'Machine': 'machine',
  'Cable': 'cable',
  'Barbell': 'bench',
  'Dumbbells': 'db',
  'Smith machine': 'smith',
  'Kettlebell': 'kettle',
  'Bodyweight': 'body',
  'Band': 'band',
  'Other': 'plate',
};

final List<(RegExp, String)> _artRules = [
  (RegExp(r'kettlebell'), 'kettle'),
  (RegExp(r'smith'), 'smith'),
  (RegExp(r'\|band$'), 'band'),
  (RegExp(r'treadmill'), 'tread'),
  (RegExp(r'bike|cycling'), 'bike'),
  (RegExp(r'row(ing|er) machine|ski machine'), 'rower'),
  (RegExp(r'stair|step-up machine|stepper|climber\|cardio'), 'stairs'),
  (RegExp(r'elliptical|arc trainer'), 'elliptical'),
  (RegExp(r'\|cardio'), 'runner'),
  (RegExp(r'carry|farmer'), 'carry'),
  (RegExp(r'push-up|plank|bear crawl|mountain climber'), 'pushup'),
  (
    RegExp(r'deadlift.*\|barbell|rack pull|clean|snatch|jerk|high pull'),
    'floorbar',
  ),
  (RegExp(r'^[^|]*(pulldown|pullover machine|loaded pullover)'), 'pulldown'),
  (RegExp(r'pull-?up|chin-up|muscle-up|dead hang'), 'pull'),
  (RegExp(r'\|(rows|shrugs|lower back)\|barbell'), 'floorbar'),
  (RegExp(r'\bdip'), 'dip'),
  (
    RegExp(r'leg press|single-leg press|hack squat (m|\|)|squat press'),
    'legpress',
  ),
  (RegExp(r'extension.*\|quads.*machine'), 'legext'),
  (RegExp(r'leg curl|nordic'), 'legcurl'),
  (RegExp(r'\|calves'), 'calf'),
  (RegExp(r'thighs'), 'thigh'),
  (RegExp(r'\|glutes'), 'hip'),
  (RegExp(r'twist|rotation|woodchop|pallof'), 'twist'),
  (RegExp(r'\|(abs|obliques|stability)'), 'crunch'),
  (RegExp(r'\|rows.*(machine|cable)'), 'row'),
  (RegExp(r'\|fly.*machine|rear delt fly machine'), 'fly'),
  (RegExp(r'\|(side raises|front raises)|rear delts.*dumbbells'), 'raise'),
  (RegExp(r'shoulders\|press.*machine|viking'), 'shoulder'),
  (RegExp(r'chest\|press.*machine'), 'press'),
  (RegExp(r'\|triceps.*(cable|machine)|\|cable'), 'pushdown'),
  (RegExp(r'\|(biceps|forearms)'), 'curl'),
  (RegExp(r'squat'), 'squat'),
  (RegExp(r'\|dumbbells'), 'db'),
  (RegExp(r'\|barbell'), 'bench'),
  (RegExp(r'\|machine'), 'machine'),
  (RegExp(r'\|other'), 'plate'),
];

String artKeyForExercise({
  required String name,
  required List<String> muscles,
  String part = '',
  required String equipment,
}) {
  final area = areaForMuscles(muscles);
  final key = [
    name,
    area,
    part,
    filterEquipmentFor(equipment),
  ].join('|').toLowerCase();
  for (final (pattern, artKey) in _artRules) {
    if (pattern.hasMatch(key)) return artKey;
  }
  return 'body';
}

final Map<String, (Path, Path)> _parsedArtCache = {};

(Path, Path) _pathsForArtKey(String key) {
  return _parsedArtCache.putIfAbsent(key, () {
    final raw = exerciseArtPaths[key] ?? exerciseArtPaths['body']!;
    return (parseSvgPathData(raw.$1), parseSvgPathData(raw.$2));
  });
}

/// Renders an exercise's cropped square photo if present, or its drawn vector
/// icon otherwise.
class ExerciseAvatar extends StatelessWidget {
  const ExerciseAvatar({
    super.key,
    required this.name,
    required this.muscles,
    required this.equipment,
    this.part = '',
    this.photoPath,
    this.size = 56,
    this.borderRadius,
    this.backgroundColor,
  });

  factory ExerciseAvatar.fromDefinition(
    ExerciseDefinition exercise, {
    Key? key,
    double size = 56,
    BorderRadius? borderRadius,
    Color? backgroundColor,
  }) {
    return ExerciseAvatar(
      key: key,
      name: exercise.name,
      muscles: exercise.muscles,
      equipment: exercise.equipment,
      part: exercise.part,
      photoPath: exercise.photoPath,
      size: size,
      borderRadius: borderRadius,
      backgroundColor: backgroundColor,
    );
  }

  final String name;
  final List<String> muscles;
  final String equipment;
  final String part;
  final String? photoPath;
  final double size;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final radius =
        borderRadius ??
        BorderRadius.circular((size * 0.28).clamp(0.0, 16.0));
    final bg = backgroundColor ?? AppColors.darkSurfaceAlt;
    final ref = photoPath?.trim() ?? '';

    Widget fallback() => _DrawnExerciseArt(
      artKey: artKeyForExercise(
        name: name,
        muscles: muscles,
        part: part,
        equipment: equipment,
      ),
      size: size * 0.74,
    );

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: size,
        height: size,
        color: bg,
        alignment: Alignment.center,
        child: ref.isEmpty
            ? fallback()
            : FutureBuilder<File?>(
                future: ExercisePhotoStore.resolvePhotoFile(ref),
                builder: (context, snapshot) {
                  final file = snapshot.data;
                  if (file == null || !file.existsSync()) {
                    return fallback();
                  }
                  return Image.file(
                    file,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback(),
                  );
                },
              ),
      ),
    );
  }
}

/// Drawn icon for one of the 9 canonical equipment options.
class EquipmentIcon extends StatelessWidget {
  const EquipmentIcon({
    super.key,
    required this.equipment,
    this.size = 44,
  });

  final String equipment;
  final double size;

  @override
  Widget build(BuildContext context) {
    final canonical = filterEquipmentFor(equipment);
    final key = equipmentArtKey[canonical] ?? 'plate';
    return _DrawnExerciseArt(artKey: key, size: size);
  }
}

class _DrawnExerciseArt extends StatelessWidget {
  const _DrawnExerciseArt({required this.artKey, required this.size});

  final String artKey;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ArtPainter(artKey: artKey),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter({required this.artKey});

  final String artKey;

  @override
  void paint(Canvas canvas, Size size) {
    final (accentPath, mutedPath) = _pathsForArtKey(artKey);
    final scaleX = size.width / 64.0;
    final scaleY = size.height / 60.0;
    final scale = scaleX < scaleY ? scaleX : scaleY;
    final dx = (size.width - 64.0 * scale) / 2;
    final dy = (size.height - 60.0 * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    final mutedPaint = Paint()
      ..color = AppColors.darkMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final accentPaint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(mutedPath, mutedPaint);
    canvas.drawPath(accentPath, accentPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArtPainter oldDelegate) =>
      oldDelegate.artKey != artKey;
}
