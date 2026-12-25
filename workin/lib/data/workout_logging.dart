import '../models/active_workout.dart';
import '../models/exercise_definition.dart';
import '../models/workout.dart';
import '../models/workout_result.dart';
import 'exercise_catalog.dart';
import 'exercise_store.dart';

/// The rules for logging sets in the open workout. Everything here changes the
/// given [ActiveWorkout] in memory; callers save it with `saveActiveWorkout`.

List<ExerciseSet> setsLoggedFor(ActiveWorkout active, String exerciseId) =>
    active.entries
        .whereType<ExerciseSet>()
        .where((set) => set.exerciseId == exerciseId)
        .toList();

/// The step of the workout holding [exerciseId]: itself, plus its partner.
List<String> _pageOf(ActiveWorkout active, String exerciseId) =>
    active.pages.firstWhere(
      (page) => page.contains(exerciseId),
      orElse: () => [exerciseId],
    );

/// Finished sessions of an exercise, newest first.
List<ExerciseHistorySession> pastSessionsFor(ExerciseDefinition exercise) =>
    historySessionsForExercise(
      exercise,
    ).where((session) => !session.isOpenActive).toList();

// --- What the next set starts from -------------------------------------------

/// The values on the wheels for one exercise.
class SetDraft {
  SetDraft._({
    required this.timed,
    required this.weight,
    required this.reps,
    required this.seconds,
  });

  factory SetDraft.forExercise(
    ExerciseDefinition exercise, {
    int targetReps = 0,
  }) {
    final isTimed = exercise.isTimed || exercise.isCardio;
    return SetDraft._(
      timed: isTimed,
      weight: exercise.filterEquipment == 'Bodyweight' ? 0 : 20,
      reps: !isTimed && targetReps > 0 ? targetReps : 8,
      seconds: isTimed && targetReps > 0
          ? targetReps
          : (exercise.isCardio ? 20 * 60 : 30),
    );
  }

  bool timed;
  double weight;
  int reps;
  int seconds;

  /// Effort and distance describe one set only, so they are never carried over.
  double rpe = 0;
  double distance = 0;

  /// How many sets were logged when these values were filled in; `null` when
  /// they must be filled in again.
  int? filledAt;

  /// Goes up whenever the values are replaced from outside the wheels.
  int revision = 0;

  void fillFrom(ExerciseSet set, {required int loggedCount}) {
    if (set is TimedExerciseSet) {
      timed = true;
      seconds = set.duration.inSeconds;
    } else if (set is StrengthExerciseSet) {
      timed = false;
      weight = set.weight;
      reps = set.reps.round();
    }
    filledAt = loggedCount;
    revision++;
  }

  ExerciseSet toSet(ExerciseDefinition exercise) => timed
      ? TimedExerciseSet(
          duration: Duration(seconds: seconds),
          distance: distance,
          exercise: exercise.name,
          exerciseId: exercise.id,
          rpe: rpe,
        )
      : StrengthExerciseSet(
          reps: reps.toDouble(),
          weight: weight,
          exercise: exercise.name,
          exerciseId: exercise.id,
          rpe: rpe,
        );
}

bool _sameWork(ExerciseSet a, ExerciseSet b) => switch ((a, b)) {
  (StrengthExerciseSet a, StrengthExerciseSet b) =>
    a.weight == b.weight && a.reps == b.reps,
  (TimedExerciseSet a, TimedExerciseSet b) => a.duration == b.duration,
  _ => false,
};

/// Set 1 starts from last time's set 1, set 2 from last time's set 2, and so
/// on. Once today differs from last time, the next set starts from the one just
/// logged. `null` when the exercise has never been done.
ExerciseSet? startingSet({
  required List<ExerciseSet> today,
  required List<ExerciseSet> lastTime,
}) {
  final n = today.length;
  if (n == 0) return lastTime.firstOrNull;
  final asLastTime =
      n <= lastTime.length && _sameWork(today.last, lastTime[n - 1]);
  return asLastTime && n < lastTime.length ? lastTime[n] : today.last;
}

/// Refills [draft] when a set was logged, changed or removed since it was last
/// filled. A choice between reps and time made by hand is kept.
void refreshDraft(
  SetDraft draft, {
  required List<ExerciseSet> today,
  required List<ExerciseSet> lastTime,
}) {
  if (draft.filledAt == today.length) return;
  final firstFill = draft.revision == 0;
  final source = startingSet(today: today, lastTime: lastTime);
  if (source != null &&
      (firstFill || (source is TimedExerciseSet) == draft.timed)) {
    draft.fillFrom(source, loggedCount: today.length);
  } else {
    draft.filledAt = today.length;
    draft.revision++;
  }
}

/// Whether [set] is heavier than every earlier set of its exercise. False on
/// the first session, when there is nothing to beat.
bool isNewBest(
  ExerciseSet set, {
  required Iterable<ExerciseSet> earlierToday,
  required List<ExerciseHistorySession> past,
}) {
  if (past.isEmpty || set.bestWeightMetric <= 0) return false;
  return past
      .expand((session) => session.sets)
      .followedBy(earlierToday)
      .every((other) => other.bestWeightMetric < set.bestWeightMetric);
}

/// Whether an exercise has reached its programmed target sets, or as many sets
/// as last time (3 when new and untargeted).
bool isExerciseDone({
  required List<ExerciseSet> today,
  required List<ExerciseSet> lastTime,
  int targetSets = 0,
}) => today.length >=
    (targetSets > 0 ? targetSets : (lastTime.isEmpty ? 3 : lastTime.length));

// --- Rest between sets --------------------------------------------------------

/// Rest between sets for [exerciseId]: chosen today, or else carried over from
/// last time. A superset rests as one, so both exercises share the answer.
Duration restBetweenSets(ActiveWorkout active, String exerciseId) {
  final page = _pageOf(active, exerciseId);
  for (final id in page) {
    final chosen = active.restSeconds[id];
    if (chosen != null) return Duration(seconds: chosen);
  }
  for (final id in page) {
    final rest = _lastRest(id);
    if (rest > Duration.zero) return rest;
  }
  return Duration.zero;
}

Duration _lastRest(String exerciseId) {
  final exercise = exerciseDefinitionsBox().get(exerciseId);
  if (exercise == null) return Duration.zero;
  // A session of one set had no "between sets", so it says nothing about rest.
  final session = pastSessionsFor(
    exercise,
  ).where((session) => session.sets.length > 1).firstOrNull;
  return session?.entries.whereType<Rest>().lastOrNull?.duration ??
      Duration.zero;
}

void setRestBetweenSets(
  ActiveWorkout active,
  String exerciseId,
  Duration rest,
) {
  active.restSeconds = {
    ...active.restSeconds,
    for (final id in _pageOf(active, exerciseId)) id: rest.inSeconds,
  };
}

// --- Logging, fixing and undoing ----------------------------------------------

/// Adds [set], with the rest taken before it when it follows an earlier set. In
/// a superset the rest comes once per round, after both exercises.
void logSet(ActiveWorkout active, ExerciseSet set) {
  int count(String id) => setsLoggedFor(active, id).length;
  final done = count(set.exerciseId);
  final startsRound =
      done > 0 &&
      _pageOf(active, set.exerciseId).every((id) => count(id) <= done);
  final rest = startsRound
      ? restBetweenSets(active, set.exerciseId)
      : Duration.zero;
  active.entries = [
    ...active.entries,
    if (rest > Duration.zero && active.entries.last is! Rest)
      TimedRest(duration: rest),
    set,
  ];
}

/// The latest set of an exercise that is still part of the workout, or -1. Sets
/// left behind by a substitution are out of sight, so undo never touches them.
int _lastSetIndex(ActiveWorkout active) => active.entries.lastIndexWhere(
  (entry) =>
      entry is ExerciseSet && active.exerciseIds.contains(entry.exerciseId),
);

bool canUndoSet(ActiveWorkout active) => _lastSetIndex(active) >= 0;

/// Takes back the last logged set and returns it, or `null` if there is none.
ExerciseSet? undoLastSet(ActiveWorkout active) {
  final index = _lastSetIndex(active);
  if (index < 0) return null;
  final set = active.entries[index] as ExerciseSet;
  removeEntry(active, index);
  return set;
}

void replaceEntry(ActiveWorkout active, int index, WorkoutObject entry) {
  active.entries = List.of(active.entries)..[index] = entry;
}

void removeEntry(ActiveWorkout active, int index) {
  active.entries = _withoutStrayRests(
    active,
    List.of(active.entries)..removeAt(index),
  );
}

/// A rest only makes sense between two sets, so removing a set also removes a
/// rest it leaves dangling.
List<WorkoutObject> _withoutStrayRests(
  ActiveWorkout active,
  List<WorkoutObject> entries,
) {
  final kept = <WorkoutObject>[];
  final started = <String>{};
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    if (entry is Rest) {
      final next = i + 1 < entries.length ? entries[i + 1] : null;
      if (next is! ExerciseSet) continue;
      if (!_pageOf(active, next.exerciseId).any(started.contains)) continue;
    } else if (entry is ExerciseSet) {
      started.add(entry.exerciseId);
    }
    kept.add(entry);
  }
  return kept;
}

// --- Exercises and supersets --------------------------------------------------

void addExercise(ActiveWorkout active, String exerciseId) {
  final groups = active.normalizedSupersetGroups();
  active.exerciseIds = [...active.exerciseIds, exerciseId];
  active.supersetGroups = [...groups, 0];
}

/// Puts [replacementId] in [exerciseId]'s place. Sets already logged stay with
/// the exercise they were done on.
void substituteExercise(
  ActiveWorkout active,
  String exerciseId,
  String replacementId,
) {
  active.exerciseIds = [
    for (final id in active.exerciseIds) id == exerciseId ? replacementId : id,
  ];
  active.restSeconds = {...active.restSeconds}..remove(exerciseId);
}

/// Pairs [exerciseId] with [partnerId], breaking up any pair it was in and
/// bringing the partner next to it.
void pairSuperset(ActiveWorkout active, String exerciseId, String partnerId) {
  breakSuperset(active, exerciseId);
  final ids = List.of(active.exerciseIds);
  final groups = List.of(active.normalizedSupersetGroups());
  final from = ids.indexOf(partnerId);
  if (from >= 0) {
    ids.removeAt(from);
    groups.removeAt(from);
  }
  final at = ids.indexOf(exerciseId);
  if (at < 0) return;
  final group = groups.fold(0, (max, g) => g > max ? g : max) + 1;
  groups[at] = group;
  ids.insert(at + 1, partnerId);
  groups.insert(at + 1, group);
  active.exerciseIds = ids;
  active.supersetGroups = normalizeSupersetGroups(groups, ids.length);
}

void breakSuperset(ActiveWorkout active, String exerciseId) {
  final page = _pageOf(active, exerciseId);
  final groups = active.normalizedSupersetGroups();
  active.supersetGroups = [
    for (var i = 0; i < groups.length; i++)
      page.contains(active.exerciseIds[i]) ? 0 : groups[i],
  ];
}

/// Who [exerciseId] was last supersetted with, unless that exercise is archived
/// or already paired with something else in this workout.
String? lastSupersetPartner(ActiveWorkout active, ExerciseDefinition exercise) {
  for (final session in pastSessionsFor(exercise)) {
    final partnerId = session.partnerId;
    if (partnerId == null) continue;
    final partner = exerciseDefinitionsBox().get(partnerId);
    if (partner == null || partner.archived) continue;
    if (_pageOf(active, partnerId).length > 1) continue;
    return partnerId;
  }
  return null;
}

/// The exercises that have at least one logged set, in workout order, with the
/// superset pairs that survive.
({List<String> ids, List<int> groups}) loggedExercises(ActiveWorkout active) {
  final logged = {
    for (final set in active.entries.whereType<ExerciseSet>()) set.exerciseId,
  };
  final all = active.normalizedSupersetGroups();
  final ids = <String>[];
  final groups = <int>[];
  for (var i = 0; i < active.exerciseIds.length; i++) {
    if (!logged.contains(active.exerciseIds[i])) continue;
    ids.add(active.exerciseIds[i]);
    groups.add(all[i]);
  }
  return (ids: ids, groups: normalizeSupersetGroups(groups, ids.length));
}
