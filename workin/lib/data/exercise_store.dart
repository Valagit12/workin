import 'package:hive/hive.dart';

import '../models/exercise_definition.dart';
import '../models/exercise_log.dart';
import '../models/exercise_taxonomy.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import 'active_workout_store.dart';
import 'exercise_catalog.dart';
import 'session_store.dart';

/// Filter state shared by the Exercises tab and the in-workout exercise picker.
class ExerciseFilter {
  const ExerciseFilter({
    this.muscles = const [],
    this.equipment = const [],
    this.gyms = const [],
  });

  final List<String> muscles;
  final List<String> equipment;
  final List<String> gyms;

  bool get isActive =>
      muscles.isNotEmpty || equipment.isNotEmpty || gyms.isNotEmpty;

  ExerciseFilter copyWith({
    List<String>? muscles,
    List<String>? equipment,
    List<String>? gyms,
  }) {
    return ExerciseFilter(
      muscles: muscles ?? this.muscles,
      equipment: equipment ?? this.equipment,
      gyms: gyms ?? this.gyms,
    );
  }

  static const empty = ExerciseFilter();
}

/// One titled section of exercises in the library or picker.
class ExerciseSection {
  const ExerciseSection({required this.title, required this.exercises});

  final String title;
  final List<ExerciseDefinition> exercises;
}

/// One historical session entry for an exercise (from a completed workout, an
/// open active workout, or a legacy standalone ExerciseLog).
class ExerciseHistorySession {
  const ExerciseHistorySession({
    required this.title,
    required this.performedAt,
    required this.entries,
    this.partnerId,
    this.isOpenActive = false,
    this.cardioDuration,
    this.cardioDistance = 0,
    this.notes = '',
  });

  final String title;
  final DateTime performedAt;

  /// This exercise's sets in order, with the rests taken between them.
  final List<WorkoutObject> entries;

  /// The exercise it was supersetted with, if any.
  final String? partnerId;
  final bool isOpenActive;
  final Duration? cardioDuration;
  final double cardioDistance;
  final String notes;

  List<ExerciseSet> get sets => entries.whereType<ExerciseSet>().toList();
}

const Map<String, String> _muscleNicknames = {
  'Front shoulders': 'delts deltoids',
  'Side shoulders': 'delts deltoids',
  'Rear shoulders': 'delts deltoids',
  'Abs': 'abdominals stomach',
  'Traps': 'trapezius',
  'Quads': 'quadriceps thighs',
  'Glutes': 'butt',
  'Lats': 'latissimus',
  'Biceps': 'arms',
  'Forearms': 'grip',
  'Shins': 'tibialis',
};

String _flattenForSearch(String text) {
  final n = normalizeExerciseName(text);
  return ' ${n.replaceAll('-', ' ')} ${n.replaceAll('-', '')}';
}

List<String> _searchWords(String query) {
  final normalized = normalizeExerciseName(query).replaceAll('-', ' ');
  if (normalized.isEmpty) return const [];
  return normalized.split(' ').where((w) => w.isNotEmpty).map((w) {
    if (RegExp(r'^fl(ies|ys|yes)$').hasMatch(w)) return 'fly';
    if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) {
      return w.substring(0, w.length - 1);
    }
    return w;
  }).toList();
}

bool _hasWord(String haystack, String word) => haystack.contains(' $word');

String _haystackFor(ExerciseDefinition e) {
  final parts = <String>[
    e.name,
    if (e.searchAliases.isNotEmpty) e.searchAliases,
    ...e.muscles,
    for (final m in e.muscles)
      if (_muscleNicknames.containsKey(m)) _muscleNicknames[m]!,
    if (e.legacyMuscleGroup.isNotEmpty) e.legacyMuscleGroup,
    if (e.primaryArea.isNotEmpty) e.primaryArea,
    if (e.part.isNotEmpty) e.part,
    e.equipment,
    if (e.filterEquipment != e.equipment) e.filterEquipment,
    if (e.gym.isNotEmpty) e.gym,
    if (e.notes.isNotEmpty) e.notes,
  ];
  return _flattenForSearch(parts.join(' '));
}

bool matchesExerciseSearch(ExerciseDefinition e, String query) {
  final words = _searchWords(query);
  if (words.isEmpty) return true;
  final haystack = _haystackFor(e);
  return words.every((w) => _hasWord(haystack, w));
}

int rankExerciseMatch(ExerciseDefinition e, String query) {
  final qWords = _searchWords(query);
  if (qWords.isEmpty) return 0;
  final flatName = _flattenForSearch(e.name);
  final nameWords = _searchWords(e.name);
  final joinedQ = qWords.join(' ');
  final mainList = <String>[
    if (e.muscles.isNotEmpty) e.muscles.first,
    if (e.primaryArea.isNotEmpty) e.primaryArea,
  ];

  if (nameWords.join('') == qWords.join('')) return -1;
  if (mainList.any((x) => _searchWords(x).join(' ') == joinedQ)) return 0;
  if (flatName.contains(' $joinedQ')) return 1;
  if (qWords.every((w) => _hasWord(flatName, w))) return 2;

  final primaryHay = _flattenForSearch(
    [
      e.name,
      ...mainList,
      if (e.muscles.isNotEmpty && _muscleNicknames.containsKey(e.muscles.first))
        _muscleNicknames[e.muscles.first]!,
      e.equipment,
    ].join(' '),
  );
  if (qWords.every((w) => _hasWord(primaryHay, w))) return 3;
  return 4;
}

bool passesExerciseFilter(ExerciseDefinition e, ExerciseFilter f) {
  if (f.muscles.isNotEmpty && !f.muscles.any(e.muscles.contains)) {
    return false;
  }
  if (f.equipment.isNotEmpty && !f.equipment.contains(e.filterEquipment)) {
    return false;
  }
  if (f.gyms.isNotEmpty && !f.gyms.contains(e.gym)) {
    return false;
  }
  return true;
}

/// Returns all unique non-empty gym names sorted alphabetically.
List<String> allGymNames() {
  final gyms = <String>{};
  for (final ex in exerciseDefinitionsBox().values) {
    final g = ex.gym.trim();
    if (g.isNotEmpty) gyms.add(g);
  }
  final sorted = gyms.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return sorted;
}

/// Returns the name of a saved workout or open active workout using [exerciseId],
/// or `null` if the exercise is not currently used in any workout.
String? workoutNameUsingExercise(String exerciseId) {
  if (Hive.isBoxOpen('workouts')) {
    for (final w in Hive.box<Workout>('workouts').values) {
      if (w.exerciseIds.contains(exerciseId)) {
        return w.name;
      }
    }
  }
  final active = currentActiveWorkout();
  if (active != null && active.exerciseIds.contains(exerciseId)) {
    return active.name;
  }
  return null;
}

/// Returns the IDs of exercises that have logged history or are used in any
/// saved or active workout, plus each exercise's latest logged timestamp.
({Set<String> inUseIds, Map<String, int> lastLoggedMs}) exerciseUsageIndex() {
  final inUseIds = <String>{};
  final lastLoggedMs = <String, int>{};

  void touch(String id, int ms) {
    if (id.isEmpty) return;
    final prev = lastLoggedMs[id] ?? 0;
    if (ms > prev) lastLoggedMs[id] = ms;
  }

  if (Hive.isBoxOpen('workouts')) {
    for (final w in Hive.box<Workout>('workouts').values) {
      inUseIds.addAll(w.exerciseIds);
    }
  }
  final active = currentActiveWorkout();
  if (active != null) {
    inUseIds.addAll(active.exerciseIds);
    final ms = active.startedAt.millisecondsSinceEpoch;
    for (final obj in active.entries) {
      if (obj is ExerciseSet && obj.exerciseId.isNotEmpty) {
        touch(obj.exerciseId, ms);
      }
    }
  }

  if (Hive.isBoxOpen(workoutResultsBoxName)) {
    for (final result in workoutResultsBox().values) {
      final ms = result.performedAt?.millisecondsSinceEpoch ?? 1;
      for (final obj in result.workout) {
        if (obj is ExerciseSet) {
          final id = obj.exerciseId.isNotEmpty
              ? obj.exerciseId
              : (findExerciseByName(obj.exercise)?.id ?? '');
          touch(id, ms);
        }
      }
    }
  }

  if (Hive.isBoxOpen(exerciseLogsBoxName)) {
    for (final log in Hive.box<ExerciseLog>(exerciseLogsBoxName).values) {
      final ms = log.performedAt.millisecondsSinceEpoch;
      final id = log.exerciseId.isNotEmpty
          ? log.exerciseId
          : (findExerciseByName(log.exerciseNameSnapshot)?.id ?? '');
      touch(id, ms);
    }
  }

  return (inUseIds: inUseIds, lastLoggedMs: lastLoggedMs);
}

bool isUserExercise(
  ExerciseDefinition e,
  Set<String> inUseIds,
  Map<String, int> lastLoggedMs,
) {
  return !e.isBuiltin ||
      e.userEdited ||
      (e.photoPath != null && e.photoPath!.trim().isNotEmpty) ||
      lastLoggedMs.containsKey(e.id) ||
      inUseIds.contains(e.id);
}

/// Builds the grouped sections for the Exercises tab or exercise picker.
List<ExerciseSection> buildExerciseSections({
  required Iterable<ExerciseDefinition> source,
  required String query,
  required ExerciseFilter filter,
  bool archived = false,
  Set<String> excludeIds = const {},
  String? preferGym,
  Set<String> prioritizeIds = const {},
  bool groupByPart = false,
  String? firstGroupName,
}) {
  final usage = exerciseUsageIndex();
  final filtered = source.where((e) {
    if (e.archived != archived) return false;
    if (excludeIds.contains(e.id)) return false;
    if (!passesExerciseFilter(e, filter)) return false;
    return matchesExerciseSearch(e, query);
  }).toList();

  if (filtered.isEmpty) return const [];

  int compareYours(ExerciseDefinition a, ExerciseDefinition b) {
    if (prioritizeIds.isNotEmpty) {
      final ap = prioritizeIds.contains(a.id) ? 1 : 0;
      final bp = prioritizeIds.contains(b.id) ? 1 : 0;
      if (ap != bp) return bp.compareTo(ap);
    }
    if (preferGym != null && preferGym.isNotEmpty) {
      final ag = a.gym == preferGym ? 1 : 0;
      final bg = b.gym == preferGym ? 1 : 0;
      if (ag != bg) return bg.compareTo(ag);
    }
    final at = usage.lastLoggedMs[a.id] ?? 0;
    final bt = usage.lastLoggedMs[b.id] ?? 0;
    if (at != bt) return bt.compareTo(at);
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  final yours = <ExerciseDefinition>[];
  final rest = <ExerciseDefinition>[];
  for (final e in filtered) {
    if (isUserExercise(e, usage.inUseIds, usage.lastLoggedMs)) {
      yours.add(e);
    } else {
      rest.add(e);
    }
  }
  yours.sort(compareYours);

  if (query.trim().isNotEmpty) {
    final combined = [...yours, ...rest];
    combined.sort((a, b) {
      final r = rankExerciseMatch(a, query).compareTo(
        rankExerciseMatch(b, query),
      );
      if (r != 0) return r;
      return compareYours(a, b);
    });
    return [ExerciseSection(title: '', exercises: combined)];
  }

  final areaOrder = exerciseAreas.keys.toList();
  rest.sort((a, b) {
    final ai = areaOrder.indexOf(a.primaryArea);
    final bi = areaOrder.indexOf(b.primaryArea);
    if (ai != bi) {
      if (ai < 0) return 1;
      if (bi < 0) return -1;
      return ai.compareTo(bi);
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  final groups = <String, List<ExerciseDefinition>>{};
  final muscles = filter.muscles;
  String? preferredFirst;

  if (muscles.length == 1) {
    final m = muscles.first;
    final lower = m.toLowerCase();
    preferredFirst = 'Mainly $lower';
    for (final e in rest) {
      final key = (e.muscles.isNotEmpty && e.muscles.first == m)
          ? 'Mainly $lower'
          : 'Also works $lower';
      groups.putIfAbsent(key, () => []).add(e);
    }
  } else if (muscles.length > 1) {
    preferredFirst = 'Works all of these';
    for (final e in rest) {
      final key = muscles.every(e.muscles.contains)
          ? 'Works all of these'
          : 'Works some of these';
      groups.putIfAbsent(key, () => []).add(e);
    }
  } else {
    preferredFirst = firstGroupName;
    for (final e in rest) {
      final key = groupByPart
          ? (e.part.isNotEmpty ? e.part : e.primaryArea)
          : (e.primaryArea.isNotEmpty ? e.primaryArea : 'Other');
      groups.putIfAbsent(key, () => []).add(e);
    }
  }

  final sortedEntries = groups.entries.toList()
    ..sort((a, b) {
      if (preferredFirst != null) {
        final af = a.key == preferredFirst ? 1 : 0;
        final bf = b.key == preferredFirst ? 1 : 0;
        if (af != bf) return bf.compareTo(af);
      }
      if (muscles.isEmpty && !groupByPart) {
        final ai = areaOrder.indexOf(a.key);
        final bi = areaOrder.indexOf(b.key);
        if (ai >= 0 && bi >= 0) return ai.compareTo(bi);
      }
      return 0;
    });

  final sections = <ExerciseSection>[];
  if (yours.isNotEmpty) {
    sections.add(
      ExerciseSection(
        title: sortedEntries.isNotEmpty ? 'Yours' : '',
        exercises: yours,
      ),
    );
  }
  for (final entry in sortedEntries) {
    sections.add(ExerciseSection(title: entry.key, exercises: entry.value));
  }
  return sections;
}

/// Formats a logged set concisely (`70 × 8`, `8 reps`, `45 sec`, `20 min · 5`).
String formatCompactSet(ExerciseSet set) {
  if (set is StrengthExerciseSet) {
    final repsText = formatWorkoutNumber(set.reps);
    if (set.weight > 0) {
      return '${formatWorkoutNumber(set.weight)} × $repsText';
    }
    return '$repsText ${set.reps == 1 ? 'rep' : 'reps'}';
  }
  if (set is TimedExerciseSet) {
    return set.headline;
  }
  return set.headline;
}

/// The shortest readable form, for set pills (`70×8`, `8`, `0:45`, `20:00 · 5`).
String formatSetShort(ExerciseSet set) {
  if (set is TimedExerciseSet) {
    final clock = formatClock(set.duration);
    return set.distance > 0
        ? '$clock · ${formatWorkoutNumber(set.distance)}'
        : clock;
  }
  if (set is StrengthExerciseSet) {
    final reps = formatWorkoutNumber(set.reps);
    return set.weight > 0 ? '${formatWorkoutNumber(set.weight)}×$reps' : reps;
  }
  return set.headline;
}

String formatClock(Duration duration) {
  final seconds = duration.inSeconds % 60;
  return '${duration.inMinutes}:${seconds.toString().padLeft(2, '0')}';
}

String formatDurationCompact(Duration duration) {
  final totalSeconds = duration.inSeconds;
  if (totalSeconds < 60) return '$totalSeconds sec';
  final mins = totalSeconds ~/ 60;
  final secs = totalSeconds % 60;
  return secs > 0 ? '$mins min $secs sec' : '$mins min';
}

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Calendar date label like `Dec 18` (or `Dec 18, 2025` for a different year).
String formatCalendarDate(DateTime date) {
  final now = DateTime.now();
  final base = '${_shortMonths[date.month - 1]} ${date.day}';
  return date.year == now.year ? base : '$base, ${date.year}';
}

/// Session date label: `Today`, `Yesterday`, or calendar date (`Dec 18`).
String formatSessionDate(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final days = today.difference(target).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return formatCalendarDate(date);
}

String formatRelativeDate(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(date.year, date.month, date.day);
  final days = today.difference(target).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 14) return '$days days ago';
  return '${date.day} ${_shortMonths[date.month - 1]}';
}

/// Subtitle metadata shown under an exercise's name (`Chest · Main gym`).
String exerciseMetaSubtitle(ExerciseDefinition e) {
  final primary = e.muscleGroup.trim();
  final place = e.gym.trim().isNotEmpty ? e.gym.trim() : e.equipment.trim();
  return [primary, place].where((s) => s.isNotEmpty).join(' · ');
}

/// Who [exerciseId] was paired with in [result]. Sessions saved before pairs
/// were recorded fall back to the pairs in the saved workout they came from.
String? _partnerInSession(WorkoutResult result, String exerciseId) {
  if (result.exerciseIds.isNotEmpty) {
    return supersetPartnerOf(
      exerciseId,
      result.exerciseIds,
      result.supersetGroups,
    );
  }
  final workoutId = result.workoutId;
  final template = workoutId != null && Hive.isBoxOpen('workouts')
      ? Hive.box<Workout>('workouts').get(workoutId)
      : null;
  if (template == null) return null;
  final partner = supersetPartnerOf(
    exerciseId,
    template.exerciseIds,
    template.supersetGroups,
  );
  final loggedBoth = result.workout.whereType<ExerciseSet>().any(
    (set) => set.exerciseId == partner,
  );
  return loggedBoth ? partner : null;
}

/// Returns all sessions for [exercise] (newest first), combining open active
/// workout, saved workout sessions, and legacy standalone ExerciseLogs.
List<ExerciseHistorySession> historySessionsForExercise(
  ExerciseDefinition exercise,
) {
  final normalized = normalizeExerciseName(exercise.name);
  final list = <ExerciseHistorySession>[];

  bool matchesSet(ExerciseSet set) {
    if (set.exerciseId.isNotEmpty) return set.exerciseId == exercise.id;
    return normalizeExerciseName(set.exercise) == normalized;
  }

  List<WorkoutObject> timelineOf(
    List<WorkoutObject> entries,
    String? partnerId,
  ) => exerciseTimeline(
    entries,
    isExercise: matchesSet,
    isPartner: (set) => partnerId != null && set.exerciseId == partnerId,
  );

  final active = currentActiveWorkout();
  if (active != null) {
    final partnerId = supersetPartnerOf(
      exercise.id,
      active.exerciseIds,
      active.supersetGroups,
    );
    final entries = timelineOf(active.entries, partnerId);
    if (entries.isNotEmpty) {
      list.add(
        ExerciseHistorySession(
          title: '${active.name} (still open)',
          performedAt: active.startedAt,
          entries: entries,
          partnerId: partnerId,
          isOpenActive: true,
        ),
      );
    }
  }

  if (Hive.isBoxOpen(workoutResultsBoxName)) {
    for (final result in workoutResultsBox().values) {
      if (!result.workout.whereType<ExerciseSet>().any(matchesSet)) continue;
      final partnerId = _partnerInSession(result, exercise.id);
      final entries = timelineOf(result.workout, partnerId);
      final performedAt =
          result.performedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final rawTitle = result.name.trim();
      final title = (rawTitle.isEmpty || rawTitle == 'Live workout')
          ? (result.performedAt != null
                ? formatCalendarDate(result.performedAt!)
                : 'Workout')
          : rawTitle;
      list.add(
        ExerciseHistorySession(
          title: title,
          performedAt: performedAt,
          entries: entries,
          partnerId: partnerId,
        ),
      );
    }
  }

  if (Hive.isBoxOpen(exerciseLogsBoxName)) {
    for (final log in Hive.box<ExerciseLog>(exerciseLogsBoxName).values) {
      final matches =
          log.exerciseId == exercise.id ||
          normalizeExerciseName(log.exerciseNameSnapshot) == normalized;
      if (!matches) continue;

      if (log is StrengthExerciseLog) {
        final entries = exerciseTimeline(log.sets, isExercise: (_) => true);
        if (entries.isEmpty) continue;
        list.add(
          ExerciseHistorySession(
            title: 'on its own',
            performedAt: log.performedAt,
            entries: entries,
            notes: log.notes,
          ),
        );
      } else if (log is CardioExerciseLog) {
        list.add(
          ExerciseHistorySession(
            title: 'on its own',
            performedAt: log.performedAt,
            entries: [
              TimedExerciseSet(
                duration: log.duration,
                distance: log.distance,
                exercise: exercise.name,
                exerciseId: exercise.id,
                rpe: 0,
              ),
            ],
            cardioDuration: log.duration,
            cardioDistance: log.distance,
            notes: log.notes,
          ),
        );
      }
    }
  }

  list.sort((a, b) => b.performedAt.compareTo(a.performedAt));
  return list;
}

/// Returns the best single set across [sessions], or `null` if none logged.
ExerciseSet? bestSetIn(Iterable<ExerciseHistorySession> sessions) {
  ExerciseSet? best;
  for (final set in sessions.expand((s) => s.sets)) {
    if (best == null || _isBetterSet(set, best)) best = set;
  }
  return best;
}

bool _isBetterSet(ExerciseSet a, ExerciseSet b) {
  final aw = a is StrengthExerciseSet ? a.weight : -1.0;
  final bw = b is StrengthExerciseSet ? b.weight : -1.0;
  if (aw != bw) return aw > bw;
  final ar = a is StrengthExerciseSet
      ? a.reps
      : a is TimedExerciseSet
      ? a.duration.inSeconds.toDouble()
      : 0.0;
  final br = b is StrengthExerciseSet
      ? b.reps
      : b is TimedExerciseSet
      ? b.duration.inSeconds.toDouble()
      : 0.0;
  return ar > br;
}

/// Returns the most recently logged set label for [exercise], or `null`.
String? lastSetLabelForExercise(ExerciseDefinition exercise) {
  final sessions = historySessionsForExercise(exercise);
  if (sessions.isEmpty || sessions.first.sets.isEmpty) return null;
  return formatCompactSet(sessions.first.sets.last);
}

/// Result of saving/creating/branching an exercise.
class ExerciseSaveResult {
  const ExerciseSaveResult({
    this.exercise,
    this.error,
    this.message = '',
  });

  final ExerciseDefinition? exercise;
  final String? error;
  final String message;

  bool get ok => error == null && exercise != null;
}

/// Validates and creates a new exercise or updates an existing one in place.
Future<ExerciseSaveResult> saveExerciseForm({
  String? existingId,
  required String name,
  required List<String> muscles,
  required String equipment,
  required String gym,
  required String notes,
  required String? photoPath,
  bool isTimed = false,
  String? kinId,
}) async {
  final cleanedName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (cleanedName.isEmpty) {
    return const ExerciseSaveResult(error: 'Give this exercise a name.');
  }

  final box = exerciseDefinitionsBox();
  final normalized = normalizeExerciseName(cleanedName);
  ExerciseDefinition? duplicate;
  for (final ex in box.values) {
    if (ex.id != existingId && normalizeExerciseName(ex.name) == normalized) {
      duplicate = ex;
      break;
    }
  }
  if (duplicate != null) {
    return ExerciseSaveResult(
      error:
          'You already have “${duplicate.name}”${duplicate.archived ? ' in the archive' : ''}. Add something that tells them apart, like a color or brand.',
    );
  }

  final cleanMuscles = canonicalizeMuscles(muscles);
  final cleanEquip = equipment.trim().isEmpty ? 'Other' : equipment.trim();
  final cleanGym = gym.trim();
  final cleanNotes = notes.trim();
  final isCardio = cleanMuscles.contains('Cardio');

  if (existingId != null) {
    final existing = box.get(existingId);
    if (existing != null) {
      final previousName = existing.name;
      existing.name = cleanedName;
      existing.muscles = cleanMuscles;
      if (cleanMuscles.isNotEmpty) existing.legacyMuscleGroup = '';
      existing.equipment = cleanEquip;
      existing.gym = cleanGym;
      existing.notes = cleanNotes;
      existing.photoPath = photoPath;
      existing.trackingType = isCardio
          ? ExerciseTrackingType.cardio
          : ExerciseTrackingType.strength;
      existing.userEdited = true;
      await existing.save();
      await renameExerciseInHistory(
        previousName,
        cleanedName,
        exerciseId: existing.id,
      );
      return ExerciseSaveResult(
        exercise: existing,
        message: 'Saved. History is unchanged',
      );
    }
  }

  // Creating a brand-new exercise.
  var id = customExerciseId(cleanedName);
  var suffix = 2;
  while (box.containsKey(id)) {
    id = '${customExerciseId(cleanedName)}_$suffix';
    suffix++;
  }

  // Carry over timed/part metadata if created from a parent exercise.
  var resolvedTimed = isTimed;
  var resolvedPart = '';
  if (kinId != null) {
    final parent = box.get(kinId);
    if (parent != null) {
      if (parent.muscles.isNotEmpty &&
          cleanMuscles.isNotEmpty &&
          parent.muscles.first == cleanMuscles.first) {
        resolvedTimed = parent.isTimed;
        resolvedPart = parent.part;
      }
    }
  }

  final created = isCardio
      ? CardioExerciseDefinition(
          id: id,
          name: cleanedName,
          muscles: cleanMuscles,
          equipment: cleanEquip,
          isBuiltin: false,
          createdAt: DateTime.now(),
          photoPath: photoPath,
          gym: cleanGym,
          notes: cleanNotes,
          isTimed: resolvedTimed,
          part: resolvedPart,
          kinId: kinId,
        )
      : StrengthExerciseDefinition(
          id: id,
          name: cleanedName,
          muscles: cleanMuscles,
          equipment: cleanEquip,
          isBuiltin: false,
          createdAt: DateTime.now(),
          photoPath: photoPath,
          gym: cleanGym,
          notes: cleanNotes,
          isTimed: resolvedTimed,
          part: resolvedPart,
          kinId: kinId,
        );

  await box.put(created.id, created);
  return ExerciseSaveResult(
    exercise: created,
    message: '$cleanedName created',
  );
}

/// "Save as new" while editing an exercise: creates a separate exercise with
/// empty history and leaves the original's name, photo, and history untouched.
/// If the name is already taken, appends 2, 3, ...
Future<ExerciseSaveResult> saveExerciseAsNew({
  required ExerciseDefinition original,
  required String name,
  required List<String> muscles,
  required String equipment,
  required String gym,
  required String notes,
  required String? photoPath,
}) async {
  final rawBase = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  final base = rawBase.isEmpty ? original.name : rawBase;
  final stem = base.replaceFirst(RegExp(r' \d+$'), '');

  final existingNames = exerciseDefinitionsBox().values
      .map((e) => normalizeExerciseName(e.name))
      .toSet();

  var candidate = base;
  var n = 2;
  while (existingNames.contains(normalizeExerciseName(candidate))) {
    candidate = '$stem $n';
    n++;
  }

  final result = await saveExerciseForm(
    existingId: null,
    name: candidate,
    muscles: muscles,
    equipment: equipment,
    gym: gym,
    notes: notes,
    photoPath: photoPath,
    isTimed: original.isTimed,
    kinId: original.kinId ?? original.id,
  );

  if (!result.ok) return result;
  return ExerciseSaveResult(
    exercise: result.exercise,
    message: 'Saved as ${result.exercise!.name}. ${original.name} hasn\'t changed',
  );
}

/// Archives [exercise] unless it is currently used in a saved or active workout.
/// Returns `null` on success, or an error message if blocked.
Future<String?> tryArchiveExercise(ExerciseDefinition exercise) async {
  final blockingWorkout = workoutNameUsingExercise(exercise.id);
  if (blockingWorkout != null) {
    return 'This is in $blockingWorkout. Substitute it there first.';
  }
  exercise.archived = true;
  await exercise.save();
  return null;
}

Future<void> restoreExercise(ExerciseDefinition exercise) async {
  exercise.archived = false;
  await exercise.save();
}
