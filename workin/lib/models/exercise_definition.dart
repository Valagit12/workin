import 'package:hive/hive.dart';

import 'exercise_taxonomy.dart';

enum ExerciseTrackingType { strength, cardio }

extension ExerciseTrackingTypeLabel on ExerciseTrackingType {
  String get storageValue {
    return switch (this) {
      ExerciseTrackingType.strength => 'strength',
      ExerciseTrackingType.cardio => 'cardio',
    };
  }

  String get label {
    return switch (this) {
      ExerciseTrackingType.strength => 'Strength',
      ExerciseTrackingType.cardio => 'Cardio',
    };
  }
}

ExerciseTrackingType exerciseTrackingTypeFromStorage(Object? value) {
  return switch (value) {
    'cardio' => ExerciseTrackingType.cardio,
    _ => ExerciseTrackingType.strength,
  };
}

abstract class ExerciseDefinition extends HiveObject {
  ExerciseDefinition({
    required this.id,
    required this.name,
    List<String>? muscles,
    String muscleGroup = '',
    required this.equipment,
    required this.isBuiltin,
    required this.createdAt,
    required this.trackingType,
    this.isFavorite = false,
    this.photoPath,
    this.gym = '',
    this.notes = '',
    this.archived = false,
    this.isTimed = false,
    this.searchAliases = '',
    this.part = '',
    this.kinId,
    this.userEdited = false,
    String? legacyMuscleGroup,
  }) : muscles = muscles != null
           ? canonicalizeMuscles(muscles)
           : musclesFromLegacyGroup(muscleGroup),
       legacyMuscleGroup = legacyMuscleGroup ??
           (muscles != null
               ? ''
               : musclesFromLegacyGroup(muscleGroup).isEmpty
               ? muscleGroup.trim()
               : '');

  String id;
  String name;

  /// Ordered canonical muscles (main muscle first). Empty only if a legacy
  /// free-text group couldn't be mapped.
  List<String> muscles;

  /// Preserves unmappable legacy free-text `muscleGroup` without inventing
  /// canonical muscles.
  String legacyMuscleGroup;

  /// Canonical equipment choice (from [allEquipment]) or preserved legacy
  /// free-text value (e.g. `"Bike"`, `"Pool"`).
  String equipment;

  bool isBuiltin;
  DateTime createdAt;
  ExerciseTrackingType trackingType;
  bool isFavorite;

  /// Relative filename under app documents `exercise_photos/`, or null.
  String? photoPath;
  String gym;
  String notes;
  bool archived;

  /// True for holds/carries logged in seconds by default (`t` in exercises.txt).
  bool isTimed;

  /// Extra search terms/nicknames from `exercises.txt`.
  String searchAliases;

  /// Sub-section name from `@Area > Part` in `exercises.txt`.
  String part;

  /// Parent exercise id when created via "Save as new" / "Add similar".
  String? kinId;

  /// True once the user edits a built-in exercise so reseeding never overwrites it.
  bool userEdited;

  /// Primary muscle display label (or preserved legacy muscle text).
  String get muscleGroup =>
      muscles.isNotEmpty ? muscles.first : legacyMuscleGroup;

  set muscleGroup(String value) {
    final mapped = musclesFromLegacyGroup(value);
    if (mapped.isNotEmpty) {
      muscles = mapped;
      legacyMuscleGroup = '';
    } else {
      muscles = [];
      legacyMuscleGroup = value.trim();
    }
  }

  /// Primary body area (Chest, Back, Shoulders, Arms, Legs, Core, Full body, Cardio).
  String get primaryArea => areaForMuscles(muscles);

  /// Canonical equipment bucket for filtering (maps unmapped legacy text to 'Other').
  String get filterEquipment => filterEquipmentFor(equipment);

  bool get isCardio =>
      trackingType == ExerciseTrackingType.cardio || muscles.contains('Cardio');

  String get typeLabel => isCardio ? 'Cardio' : trackingType.label;

  String get summaryLabel;
}

String _joinTagParts(List<String> parts) {
  return parts.map((p) => p.trim()).where((p) => p.isNotEmpty).join(' • ');
}

class StrengthExerciseDefinition extends ExerciseDefinition {
  StrengthExerciseDefinition({
    required super.id,
    required super.name,
    super.muscles,
    super.muscleGroup = '',
    required super.equipment,
    required super.isBuiltin,
    required super.createdAt,
    super.isFavorite,
    super.photoPath,
    super.gym,
    super.notes,
    super.archived,
    super.isTimed,
    super.searchAliases,
    super.part,
    super.kinId,
    super.userEdited,
    super.legacyMuscleGroup,
  }) : super(trackingType: ExerciseTrackingType.strength);

  @override
  String get summaryLabel => _joinTagParts([muscleGroup, equipment]);
}

class CardioExerciseDefinition extends ExerciseDefinition {
  CardioExerciseDefinition({
    required super.id,
    required super.name,
    super.muscles,
    super.muscleGroup = '',
    required super.equipment,
    required super.isBuiltin,
    required super.createdAt,
    super.isFavorite,
    super.photoPath,
    super.gym,
    super.notes,
    super.archived,
    super.isTimed,
    super.searchAliases,
    super.part,
    super.kinId,
    super.userEdited,
    super.legacyMuscleGroup,
  }) : super(trackingType: ExerciseTrackingType.cardio);

  @override
  String get summaryLabel => _joinTagParts([muscleGroup, equipment]);
}

class ExerciseDefinitionAdapter extends TypeAdapter<ExerciseDefinition> {
  @override
  final int typeId = 5;

  @override
  ExerciseDefinition read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    final createdAtRaw = fields[5];
    final createdAt = createdAtRaw is DateTime
        ? createdAtRaw
        : DateTime.fromMillisecondsSinceEpoch(createdAtRaw as int? ?? 0);

    final rawLegacyMuscle = fields[2] as String? ?? '';
    final List<String> muscles;
    final String legacyMuscleGroup;

    if (fields.containsKey(8) && fields[8] is List) {
      muscles = canonicalizeMuscles((fields[8] as List).cast<String>());
      legacyMuscleGroup = muscles.isEmpty ? rawLegacyMuscle : '';
    } else {
      // Legacy record written with single `muscleGroup` string.
      final converted = musclesFromLegacyGroup(rawLegacyMuscle);
      muscles = converted;
      legacyMuscleGroup = converted.isEmpty ? rawLegacyMuscle : '';
    }

    final rawEquipment = fields[3] as String? ?? '';
    final storedTracking = exerciseTrackingTypeFromStorage(fields[6]);
    final trackingType = muscles.contains('Cardio')
        ? ExerciseTrackingType.cardio
        : storedTracking;

    final photoPath = fields[9] as String?;
    final gym = fields[10] as String? ?? '';
    final notes = fields[11] as String? ?? '';
    final archived = fields[12] as bool? ?? false;
    final isTimed = fields[13] as bool? ?? false;
    final searchAliases = fields[14] as String? ?? '';
    final part = fields[15] as String? ?? '';
    final kinId = fields[16] as String?;
    final userEdited = fields[17] as bool? ?? false;

    return switch (trackingType) {
      ExerciseTrackingType.strength => StrengthExerciseDefinition(
        id: fields[0] as String,
        name: fields[1] as String,
        muscles: muscles,
        legacyMuscleGroup: legacyMuscleGroup,
        equipment: rawEquipment,
        isBuiltin: fields[4] as bool? ?? false,
        createdAt: createdAt,
        isFavorite: fields[7] as bool? ?? false,
        photoPath: photoPath,
        gym: gym,
        notes: notes,
        archived: archived,
        isTimed: isTimed,
        searchAliases: searchAliases,
        part: part,
        kinId: kinId,
        userEdited: userEdited,
      ),
      ExerciseTrackingType.cardio => CardioExerciseDefinition(
        id: fields[0] as String,
        name: fields[1] as String,
        muscles: muscles,
        legacyMuscleGroup: legacyMuscleGroup,
        equipment: rawEquipment,
        isBuiltin: fields[4] as bool? ?? false,
        createdAt: createdAt,
        isFavorite: fields[7] as bool? ?? false,
        photoPath: photoPath,
        gym: gym,
        notes: notes,
        archived: archived,
        isTimed: isTimed,
        searchAliases: searchAliases,
        part: part,
        kinId: kinId,
        userEdited: userEdited,
      ),
    };
  }

  @override
  void write(BinaryWriter writer, ExerciseDefinition obj) {
    writer
      ..writeByte(18)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.legacyMuscleGroup)
      ..writeByte(3)
      ..write(obj.equipment)
      ..writeByte(4)
      ..write(obj.isBuiltin)
      ..writeByte(5)
      ..write(obj.createdAt.millisecondsSinceEpoch)
      ..writeByte(6)
      ..write(obj.trackingType.storageValue)
      ..writeByte(7)
      ..write(obj.isFavorite)
      ..writeByte(8)
      ..write(obj.muscles)
      ..writeByte(9)
      ..write(obj.photoPath)
      ..writeByte(10)
      ..write(obj.gym)
      ..writeByte(11)
      ..write(obj.notes)
      ..writeByte(12)
      ..write(obj.archived)
      ..writeByte(13)
      ..write(obj.isTimed)
      ..writeByte(14)
      ..write(obj.searchAliases)
      ..writeByte(15)
      ..write(obj.part)
      ..writeByte(16)
      ..write(obj.kinId)
      ..writeByte(17)
      ..write(obj.userEdited);
  }
}
