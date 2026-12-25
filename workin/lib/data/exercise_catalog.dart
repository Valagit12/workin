import 'package:flutter/services.dart' show rootBundle;
import 'package:hive/hive.dart';

import '../models/exercise_definition.dart';
import '../models/exercise_log.dart';
import '../models/exercise_stats.dart';
import '../models/exercise_taxonomy.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import 'exercise_stats_store.dart';

const exerciseDefinitionsBoxName = 'exercise_definitions';
const exerciseLogsBoxName = 'exercise_logs';
const exerciseCatalogAssetPath = 'assets/exercises.txt';

/// Preserves pre-redesign `builtin_` IDs for exercises whose canonical names
/// changed in the 495-exercise list so existing history stays linked.
const Map<String, String> legacyBuiltInIdAliases = {
  'dumbbell curl': 'builtin_biceps_curl',
  'seated cable row': 'builtin_cable_row',
  'dumbbell lunge': 'builtin_lunge',
  'outdoor run': 'builtin_running',
  'outdoor cycling': 'builtin_cycling',
};

String normalizeExerciseName(String name) {
  return name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

String _slugExerciseName(String name) {
  final slug = normalizeExerciseName(
    name,
  ).replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'_+'), '_');

  return slug.replaceAll(RegExp(r'^_|_$'), '');
}

String customExerciseId(String name) {
  return 'custom_${_slugExerciseName(name)}';
}

String builtInExerciseIdForName(String name) {
  final normalized = normalizeExerciseName(name);
  return legacyBuiltInIdAliases[normalized] ??
      'builtin_${_slugExerciseName(name)}';
}

/// Parses `assets/exercises.txt` into canonical built-in [ExerciseDefinition]s.
List<ExerciseDefinition> parseBuiltInExercises(String raw) {
  final createdAt = DateTime.fromMillisecondsSinceEpoch(0);
  final definitions = <ExerciseDefinition>[];
  final seenIds = <String>{};
  var currentPart = '';

  for (final rawLine in raw.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    if (line.startsWith('@')) {
      final header = line.substring(1);
      final parts = header.split('>');
      currentPart = parts.length > 1 ? parts[1].trim() : header.trim();
      continue;
    }

    final cols = line.split('|');
    if (cols.length < 5) continue;

    final name = cols[0].trim();
    final equipCode = cols[1].trim().toLowerCase();
    final aliases = cols[2].trim();
    final isTimed = cols[3].trim().toLowerCase() == 't';
    final muscles = canonicalizeMuscles(cols[4].split(','));
    final equipment = equipmentByCode[equipCode];
    if (name.isEmpty || equipment == null) continue;

    var id = builtInExerciseIdForName(name);
    var suffix = 2;
    while (!seenIds.add(id)) {
      id = '${builtInExerciseIdForName(name)}_$suffix';
      suffix++;
    }

    final isCardio = muscles.contains('Cardio');
    final def = isCardio
        ? CardioExerciseDefinition(
            id: id,
            name: name,
            muscles: muscles,
            equipment: equipment,
            isBuiltin: true,
            createdAt: createdAt,
            isTimed: isTimed,
            searchAliases: aliases,
            part: currentPart,
          )
        : StrengthExerciseDefinition(
            id: id,
            name: name,
            muscles: muscles,
            equipment: equipment,
            isBuiltin: true,
            createdAt: createdAt,
            isTimed: isTimed,
            searchAliases: aliases,
            part: currentPart,
          );
    definitions.add(def);
  }

  return definitions;
}

List<ExerciseDefinition>? _cachedBuiltInCatalog;

Future<List<ExerciseDefinition>> loadBuiltInExerciseDefinitions({
  String? rawCatalog,
}) async {
  if (rawCatalog != null) {
    return parseBuiltInExercises(rawCatalog);
  }
  if (_cachedBuiltInCatalog != null) {
    return _cachedBuiltInCatalog!;
  }
  final raw = await rootBundle.loadString(exerciseCatalogAssetPath);
  _cachedBuiltInCatalog = parseBuiltInExercises(raw);
  return _cachedBuiltInCatalog!;
}

Box<ExerciseDefinition> exerciseDefinitionsBox() {
  return Hive.box<ExerciseDefinition>(exerciseDefinitionsBoxName);
}

ExerciseDefinition? findExerciseByName(String name) {
  final normalized = normalizeExerciseName(name);
  if (normalized.isEmpty) return null;

  for (final exercise in exerciseDefinitionsBox().values) {
    if (normalizeExerciseName(exercise.name) == normalized) {
      return exercise;
    }
  }

  return null;
}

Future<ExerciseDefinition> ensureExerciseDefinition(
  String name, {
  List<String>? muscles,
  String muscleGroup = '',
  String equipment = '',
  String gym = '',
  String notes = '',
  String? photoPath,
  bool isTimed = false,
  String? kinId,
  ExerciseTrackingType? trackingType,
}) async {
  final trimmedName = name.trim();
  final existing = findExerciseByName(trimmedName);
  if (existing != null) return existing;

  final box = exerciseDefinitionsBox();
  var id = customExerciseId(trimmedName);
  var suffix = 2;

  while (box.containsKey(id)) {
    id = '${customExerciseId(trimmedName)}_$suffix';
    suffix++;
  }

  final resolvedMuscles = muscles != null
      ? canonicalizeMuscles(muscles)
      : musclesFromLegacyGroup(muscleGroup);
  final legacyMuscle = muscles != null
      ? ''
      : resolvedMuscles.isEmpty
      ? muscleGroup.trim()
      : '';
  final resolvedType =
      trackingType ??
      (resolvedMuscles.contains('Cardio')
          ? ExerciseTrackingType.cardio
          : ExerciseTrackingType.strength);

  final exercise = switch (resolvedType) {
    ExerciseTrackingType.strength => StrengthExerciseDefinition(
      id: id,
      name: trimmedName,
      muscles: resolvedMuscles,
      legacyMuscleGroup: legacyMuscle,
      equipment: equipment.trim(),
      isBuiltin: false,
      createdAt: DateTime.now(),
      gym: gym.trim(),
      notes: notes.trim(),
      photoPath: photoPath,
      isTimed: isTimed,
      kinId: kinId,
    ),
    ExerciseTrackingType.cardio => CardioExerciseDefinition(
      id: id,
      name: trimmedName,
      muscles: resolvedMuscles,
      legacyMuscleGroup: legacyMuscle,
      equipment: equipment.trim(),
      isBuiltin: false,
      createdAt: DateTime.now(),
      gym: gym.trim(),
      notes: notes.trim(),
      photoPath: photoPath,
      isTimed: isTimed,
      kinId: kinId,
    ),
  };

  await box.put(exercise.id, exercise);
  return exercise;
}

/// Propagates an exercise rename into stored templates, history, and stats.
Future<void> renameExerciseInHistory(
  String oldName,
  String newName, {
  String exerciseId = '',
}) async {
  final normalizedOld = normalizeExerciseName(oldName);
  final trimmedNew = newName.trim();
  if (normalizedOld.isEmpty ||
      trimmedNew.isEmpty ||
      normalizeExerciseName(trimmedNew) == normalizedOld) {
    return;
  }

  bool matches(String id, String name) {
    return (exerciseId.isNotEmpty && id == exerciseId) ||
        normalizeExerciseName(name) == normalizedOld;
  }

  ExerciseSet renamed(ExerciseSet set) => set.copyWith(exercise: trimmedNew);

  if (Hive.isBoxOpen('workouts')) {
    for (final workout in Hive.box<Workout>('workouts').values) {
      var changed = false;
      final updatedNames = List<String>.of(workout.exercises);
      for (var i = 0; i < updatedNames.length; i++) {
        final id = i < workout.exerciseIds.length ? workout.exerciseIds[i] : '';
        if (matches(id, updatedNames[i])) {
          updatedNames[i] = trimmedNew;
          changed = true;
        }
      }
      if (changed) {
        workout.exercises = updatedNames;
        await workout.save();
      }
    }
  }

  if (Hive.isBoxOpen('workout_results')) {
    for (final result in Hive.box<WorkoutResult>('workout_results').values) {
      var changed = false;
      final updated = <WorkoutObject>[];
      for (final obj in result.workout) {
        if (obj is ExerciseSet && matches(obj.exerciseId, obj.exercise)) {
          updated.add(renamed(obj));
          changed = true;
        } else {
          updated.add(obj);
        }
      }
      if (changed) {
        result.workout = updated;
        await result.save();
      }
    }
  }

  if (Hive.isBoxOpen(exerciseLogsBoxName)) {
    for (final log in Hive.box<ExerciseLog>(exerciseLogsBoxName).values) {
      var changed = false;
      if (matches(log.exerciseId, log.exerciseNameSnapshot)) {
        log.exerciseNameSnapshot = trimmedNew;
        changed = true;
      }

      if (log is StrengthExerciseLog) {
        final updated = <WorkoutObject>[];
        for (final obj in log.sets) {
          if (obj is ExerciseSet && matches(obj.exerciseId, obj.exercise)) {
            updated.add(renamed(obj));
            changed = true;
          } else {
            updated.add(obj);
          }
        }
        if (changed) {
          log.sets = updated;
        }
      }

      if (changed) {
        await log.save();
      }
    }
  }

  if (Hive.isBoxOpen(exerciseStatsBoxName)) {
    for (final stats in Hive.box<ExerciseStats>(exerciseStatsBoxName).values) {
      if (matches(stats.exerciseId, stats.exerciseNameSnapshot)) {
        stats.exerciseNameSnapshot = trimmedNew;
        await stats.save();
      }
    }
  }
}

/// Seeds the 495 built-in exercises in O(n) using indexed lookups.
/// Never duplicates existing exercises and never overwrites user-edited ones.
Future<void> seedExerciseCatalog({String? rawCatalog}) async {
  final box = exerciseDefinitionsBox();
  final builtIns = await loadBuiltInExerciseDefinitions(rawCatalog: rawCatalog);

  final byId = <String, ExerciseDefinition>{};
  final byName = <String, ExerciseDefinition>{};
  for (final existing in box.values) {
    byId[existing.id] = existing;
    final normName = normalizeExerciseName(existing.name);
    if (normName.isNotEmpty) {
      byName.putIfAbsent(normName, () => existing);
    }
  }

  final toPut = <String, ExerciseDefinition>{};

  for (final builtIn in builtIns) {
    final existingById = byId[builtIn.id];
    if (existingById != null) {
      if (!existingById.userEdited) {
        final needsUpdate =
            existingById.name != builtIn.name ||
            !_sameStringList(existingById.muscles, builtIn.muscles) ||
            existingById.equipment != builtIn.equipment ||
            existingById.isTimed != builtIn.isTimed ||
            existingById.searchAliases != builtIn.searchAliases ||
            existingById.part != builtIn.part ||
            existingById.trackingType != builtIn.trackingType;
        if (needsUpdate) {
          existingById.name = builtIn.name;
          existingById.muscles = List<String>.of(builtIn.muscles);
          existingById.legacyMuscleGroup = '';
          existingById.equipment = builtIn.equipment;
          existingById.isTimed = builtIn.isTimed;
          existingById.searchAliases = builtIn.searchAliases;
          existingById.part = builtIn.part;
          existingById.trackingType = builtIn.trackingType;
          toPut[existingById.id] = existingById;
        }
      }
      continue;
    }

    final normName = normalizeExerciseName(builtIn.name);
    if (byName.containsKey(normName)) {
      continue;
    }

    toPut[builtIn.id] = builtIn;
    byId[builtIn.id] = builtIn;
    byName[normName] = builtIn;
  }

  if (toPut.isNotEmpty) {
    await box.putAll(toPut);
  }

  await migrateWorkoutExercisesToCatalog();
}

Future<void> migrateWorkoutExercisesToCatalog() async {
  if (!Hive.isBoxOpen('workouts')) return;

  final workoutsBox = Hive.box<Workout>('workouts');
  final definitionsBox = exerciseDefinitionsBox();
  final byName = <String, ExerciseDefinition>{};
  for (final ex in definitionsBox.values) {
    final norm = normalizeExerciseName(ex.name);
    if (norm.isNotEmpty) byName.putIfAbsent(norm, () => ex);
  }

  for (final workout in workoutsBox.values) {
    final exerciseIds = <String>[];

    for (var i = 0; i < workout.exercises.length; i++) {
      final exerciseName = workout.exercises[i];
      final existingId = i < workout.exerciseIds.length
          ? workout.exerciseIds[i]
          : null;

      if (existingId != null && definitionsBox.containsKey(existingId)) {
        exerciseIds.add(existingId);
        continue;
      }

      final matched = byName[normalizeExerciseName(exerciseName)];
      if (matched != null) {
        exerciseIds.add(matched.id);
        continue;
      }

      final created = await ensureExerciseDefinition(exerciseName);
      byName[normalizeExerciseName(created.name)] = created;
      exerciseIds.add(created.id);
    }

    if (!_sameStringList(workout.exerciseIds, exerciseIds)) {
      workout.exerciseIds = exerciseIds;
      await workout.save();
    }
  }
}

bool _sameStringList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
