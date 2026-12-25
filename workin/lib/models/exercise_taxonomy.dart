// Canonical muscles, body areas, equipment choices, and legacy conversion
// helpers shared across models, stores, search, and UI choosers.

const Map<String, List<String>> exerciseAreas = {
  'Chest': ['Chest'],
  'Back': ['Lats', 'Upper back', 'Traps', 'Lower back', 'Neck'],
  'Shoulders': [
    'Front shoulders',
    'Side shoulders',
    'Rear shoulders',
    'Rotator cuff',
  ],
  'Arms': ['Biceps', 'Triceps', 'Forearms'],
  'Legs': [
    'Quads',
    'Hamstrings',
    'Glutes',
    'Inner thighs',
    'Outer thighs',
    'Calves',
    'Shins',
  ],
  'Core': ['Abs', 'Obliques', 'Hip flexors'],
  'Full body': ['Full body'],
  'Cardio': ['Cardio'],
};

final List<String> allMuscles = [
  for (final muscles in exerciseAreas.values) ...muscles,
];

final Map<String, String> areaOfMuscle = {
  for (final entry in exerciseAreas.entries)
    for (final muscle in entry.value) muscle: entry.key,
};

final Map<String, String> _muscleByLower = {
  for (final muscle in allMuscles) muscle.toLowerCase(): muscle,
};

/// Broad legacy muscle-group names (matching `WIDE` in the prototype).
const Map<String, List<String>> wideMuscleGroups = {
  'chest': ['Chest'],
  'back': ['Lats', 'Upper back'],
  'shoulders': ['Front shoulders', 'Side shoulders'],
  'arms': ['Biceps', 'Triceps'],
  'legs': ['Quads', 'Glutes', 'Hamstrings'],
  'core': ['Abs'],
  'full body': ['Full body'],
  'cardio': ['Cardio'],
};

const List<String> allEquipment = [
  'Machine',
  'Cable',
  'Barbell',
  'Dumbbells',
  'Smith machine',
  'Kettlebell',
  'Bodyweight',
  'Band',
  'Other',
];

const Map<String, String> equipmentByCode = {
  'm': 'Machine',
  'c': 'Cable',
  'b': 'Barbell',
  'd': 'Dumbbells',
  's': 'Smith machine',
  'k': 'Kettlebell',
  'w': 'Bodyweight',
  'r': 'Band',
  'o': 'Other',
};

final Map<String, String> _equipmentByLower = {
  for (final item in allEquipment) item.toLowerCase(): item,
  'dumbbell': 'Dumbbells',
  'body weight': 'Bodyweight',
  'resistance band': 'Band',
  'bands': 'Band',
};

/// Converts a legacy single `muscleGroup` text into canonical muscles.
/// Returns an empty list for unmapped free text rather than inventing muscles.
List<String> musclesFromLegacyGroup(String legacyGroup) {
  final normalized = legacyGroup
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return const [];

  final exact = _muscleByLower[normalized];
  if (exact != null) return [exact];

  final wide = wideMuscleGroups[normalized];
  if (wide != null) return List<String>.of(wide);

  return const [];
}

/// Returns the canonical equipment value if [raw] matches one of the 9 choices
/// (case-insensitive), or `null` if it is unmapped free text (e.g. `"Bike"`).
String? matchCanonicalEquipment(String raw) {
  final normalized = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return null;
  return _equipmentByLower[normalized];
}

/// Returns the canonical equipment category for filtering/icons: maps any
/// unmapped legacy free-text value to `'Other'` without mutating stored data.
String filterEquipmentFor(String raw) {
  return matchCanonicalEquipment(raw) ?? 'Other';
}

/// Returns the primary body area for an ordered muscle list.
String areaForMuscles(List<String> muscles) {
  if (muscles.isEmpty) return '';
  return areaOfMuscle[muscles.first] ?? '';
}

/// Normalizes a muscle list against the canonical 25 muscles, preserving order
/// and dropping duplicates.
List<String> canonicalizeMuscles(Iterable<String> raw) {
  final result = <String>[];
  final seen = <String>{};
  for (final item in raw) {
    final canonical = _muscleByLower[item.trim().toLowerCase()];
    if (canonical != null && seen.add(canonical)) {
      result.add(canonical);
    }
  }
  return result;
}
