import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../appconstants.dart';
import '../data/exercise_photo_store.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import '../models/exercise_taxonomy.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/equipment_chooser.dart';
import '../widgets/exercise_avatar.dart';
import '../widgets/muscle_body_chooser.dart';
import '../widgets/photo_crop_sheet.dart';

/// Full-screen form for creating or editing an exercise (matching the prototype).
/// Returns the created/updated [ExerciseDefinition] on save, or `null` if cancelled/archived.
class ExerciseFormScreen extends StatefulWidget {
  const ExerciseFormScreen({
    super.key,
    this.existing,
    this.initialName = '',
    this.initialMuscles = const [],
    this.initialEquipment = 'Machine',
    this.initialGym = '',
    this.initialKinId,
    this.createAndUse = false,
  });

  final ExerciseDefinition? existing;
  final String initialName;
  final List<String> initialMuscles;
  final String initialEquipment;
  final String initialGym;
  final String? initialKinId;
  final bool createAndUse;

  @override
  State<ExerciseFormScreen> createState() => _ExerciseFormScreenState();
}

class _ExerciseFormScreenState extends State<ExerciseFormScreen> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _nameController;
  late final TextEditingController _gymController;
  late final TextEditingController _notesController;

  late List<String> _muscles;
  late String _equipment;
  String? _photoPath;
  bool _showMore = false;
  String? _nameError;
  bool _allowPop = false;

  late final String _initialSnapshot;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? widget.initialName);
    _gymController = TextEditingController(text: e?.gym ?? widget.initialGym);
    _notesController = TextEditingController(text: e?.notes ?? '');
    _muscles = List<String>.of(e?.muscles ?? widget.initialMuscles);
    _equipment = (e != null && e.equipment.trim().isNotEmpty)
        ? e.equipment
        : (widget.initialEquipment.isEmpty ? 'Machine' : widget.initialEquipment);
    _photoPath = e?.photoPath;
    _showMore =
        _gymController.text.trim().isNotEmpty ||
        _notesController.text.trim().isNotEmpty;
    _initialSnapshot = _snapshot();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gymController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _snapshot() => [
    _nameController.text,
    _muscles.join(','),
    _equipment,
    _gymController.text,
    _notesController.text,
    _photoPath ?? '',
  ].join('|');

  bool get _isDirty => _snapshot() != _initialSnapshot;

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null || !mounted) return;
      final rawBytes = await picked.readAsBytes();
      if (!mounted) return;

      final croppedBytes = await showSquarePhotoCropSheet(
        context,
        imageBytes: rawBytes,
      );
      if (croppedBytes == null || !mounted) return;

      final filename = await ExercisePhotoStore.savePhotoBytes(croppedBytes);
      if (!mounted) return;
      setState(() => _photoPath = filename);
    } on PlatformException catch (e) {
      if (!mounted) return;
      final isCamera = source == ImageSource.camera;
      final denied =
          e.code.contains('denied') || e.code.contains('permission');
      final message = denied
          ? (isCamera
                ? 'Camera permission was denied. Enable it in Settings to take a photo.'
                : 'Photo library permission was denied. Enable it in Settings to choose a photo.')
          : 'Could not open ${isCamera ? 'camera' : 'photos'}.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That photo could not be opened. Try a JPEG or PNG.'),
        ),
      );
    }
  }

  Future<void> _chooseMuscles() async {
    FocusScope.of(context).unfocus();
    final updated = await showMuscleChooserSheet(
      context,
      initialMuscles: _muscles,
      showClear: false,
    );
    if (updated != null && mounted) {
      setState(() => _muscles = updated);
    }
  }

  Future<void> _chooseEquipment() async {
    FocusScope.of(context).unfocus();
    final currentEquip = matchCanonicalEquipment(_equipment) ?? 'Other';
    final updated = await showEquipmentChooserSheet(
      context,
      initialEquipment: [currentEquip],
      multiSelect: false,
    );
    if (updated != null && updated.isNotEmpty && mounted) {
      setState(() => _equipment = updated.first);
    }
  }

  Future<void> _save({required bool asNew}) async {
    FocusScope.of(context).unfocus();

    final ExerciseSaveResult result;
    if (asNew && widget.existing != null) {
      result = await saveExerciseAsNew(
        original: widget.existing!,
        name: _nameController.text,
        muscles: _muscles,
        equipment: _equipment,
        gym: _gymController.text,
        notes: _notesController.text,
        photoPath: _photoPath,
      );
    } else {
      result = await saveExerciseForm(
        existingId: widget.existing?.id,
        name: _nameController.text,
        muscles: _muscles,
        equipment: _equipment,
        gym: _gymController.text,
        notes: _notesController.text,
        photoPath: _photoPath,
        kinId: widget.existing?.kinId ?? widget.initialKinId,
      );
    }

    if (!mounted) return;
    if (!result.ok) {
      setState(() => _nameError = result.error);
      return;
    }

    setState(() => _allowPop = true);
    Navigator.of(context).pop(result.exercise);
  }

  Future<void> _archive() async {
    final existing = widget.existing;
    if (existing == null) return;

    final error = await tryArchiveExercise(existing);
    if (!mounted) return;

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    setState(() => _allowPop = true);
    Navigator.of(context).pop(null);
  }

  Future<void> _confirmDiscard() async {
    final discard = await showConfirmDialog(
      context,
      title: 'Discard your changes?',
      message: 'Your edits will not be saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      isDestructive: true,
    );
    if (!discard || !mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(null);
  }

  @override
  Widget build(BuildContext context) {
    final gyms = allGymNames();

    return PopScope(
      canPop: _allowPop || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEdit ? 'Edit exercise' : 'New exercise'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    Row(
                      children: [
                        ExerciseAvatar(
                          name: _nameController.text.isEmpty
                              ? 'Exercise'
                              : _nameController.text,
                          muscles: _muscles,
                          equipment: _equipment,
                          part: widget.existing?.part ?? '',
                          photoPath: _photoPath,
                          size: 112,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _pickPhoto(ImageSource.camera),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: Text(
                                  _photoPath != null ? 'Retake' : 'Take photo',
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextButton(
                                onPressed: () =>
                                    _pickPhoto(ImageSource.gallery),
                                child: const Text('Choose photo'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const _FieldLabel('Name'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _nameController,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() => _nameError = null),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Blue plate press',
                        errorText: _nameError,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _FieldLabel('Muscles'),
                    const SizedBox(height: 6),
                    _PickerCard(
                      onTap: _chooseMuscles,
                      leading: MuscleBodyPreview(
                        selectedMuscles: _muscles,
                        height: 70,
                      ),
                      text: _muscles.isEmpty
                          ? 'Tap to choose'
                          : _muscles.join(', '),
                      muted: _muscles.isEmpty,
                    ),
                    const SizedBox(height: 18),
                    const _FieldLabel('Equipment'),
                    const SizedBox(height: 6),
                    _PickerCard(
                      onTap: _chooseEquipment,
                      leading: SizedBox(
                        width: 68,
                        child: Center(
                          child: EquipmentIcon(
                            equipment: _equipment,
                            size: 40,
                          ),
                        ),
                      ),
                      text: _equipment,
                    ),
                    const SizedBox(height: 18),
                    if (_showMore) ...[
                      const _FieldLabel('Gym'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _gymController,
                        maxLength: 40,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          counterText: '',
                          hintText: 'Main gym',
                        ),
                      ),
                      if (gyms.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final g in gyms)
                              ActionChip(
                                label: Text(g),
                                onPressed: () => setState(() {
                                  _gymController.text = g;
                                }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      const _FieldLabel('Setup notes'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _notesController,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          counterText: '',
                          hintText: 'Seat 4, handles wide',
                        ),
                      ),
                    ] else
                      Center(
                        child: TextButton(
                          onPressed: () => setState(() => _showMore = true),
                          child: const Text('Add gym or setup notes'),
                        ),
                      ),
                    if (_photoPath != null ||
                        (_isEdit && !widget.existing!.archived)) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        children: [
                          if (_photoPath != null)
                            TextButton(
                              onPressed: () => setState(() => _photoPath = null),
                              child: const Text('Remove photo'),
                            ),
                          if (_isEdit && !widget.existing!.archived)
                            TextButton(
                              onPressed: _archive,
                              child: const Text('Archive exercise'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                color: AppColors.darkBackground,
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _save(asNew: false),
                        child: Text(
                          _isEdit
                              ? 'Save changes'
                              : widget.createAndUse
                              ? 'Create and use now'
                              : 'Create exercise',
                        ),
                      ),
                    ),
                    if (_isEdit) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _save(asNew: true),
                          child: const Text('Save as new'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.darkMuted,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PickerCard extends StatelessWidget {
  const _PickerCard({
    required this.onTap,
    required this.leading,
    required this.text,
    this.muted = false,
  });

  final VoidCallback onTap;
  final Widget leading;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.darkSurface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: muted ? AppColors.darkMuted : AppColors.darkInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
