import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appconstants.dart';
import '../data/exercise_store.dart';
import '../models/exercise_definition.dart';
import 'equipment_chooser.dart';
import 'exercise_avatar.dart';
import 'muscle_body_chooser.dart';

/// Shared Muscles / Equipment / Gym filter chips bar used by both the
/// Exercises tab and the in-workout exercise picker sheet.
///
/// Muscles and Equipment support both:
/// - **Hold + drag + release** to peek the visual body/equipment picker and
///   pick in one continuous gesture (or hold & release in place to open it),
/// - **Tap** to open the full multi-select sheet, and tap `×` on an active
///   chip to clear immediately.
class ExerciseFilterBar extends StatefulWidget {
  const ExerciseFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
  });

  final ExerciseFilter filter;
  final ValueChanged<ExerciseFilter> onChanged;

  @override
  State<ExerciseFilterBar> createState() => _ExerciseFilterBarState();
}

class _ExerciseFilterBarState extends State<ExerciseFilterBar> {
  OverlayEntry? _holdOverlay;
  final MuscleBodyChooserController _muscleController =
      MuscleBodyChooserController();
  final EquipmentChooserController _equipController =
      EquipmentChooserController();
  String? _hoveredItem;
  String? _activeHoldMode; // 'muscles' | 'equipment'

  @override
  void dispose() {
    _removeHoldOverlay();
    super.dispose();
  }

  void _removeHoldOverlay() {
    _holdOverlay?.remove();
    _holdOverlay = null;
    _hoveredItem = null;
    _activeHoldMode = null;
  }

  String _chipLabel(String fallback, List<String> selected) {
    if (selected.isEmpty) return fallback;
    if (selected.length == 1) return selected.first;
    return '${selected.first} +${selected.length - 1}';
  }

  void _startHoldOverlay(String mode) {
    FocusManager.instance.primaryFocus?.unfocus();
    _removeHoldOverlay();
    _activeHoldMode = mode;
    _hoveredItem = null;
    HapticFeedback.mediumImpact();

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _holdOverlay = OverlayEntry(
      builder: (overlayContext) {
        final isMuscles = mode == 'muscles';
        final hovered = _hoveredItem;
        return IgnorePointer(
          child: Material(
            color: Colors.black.withValues(alpha: 0.72),
            child: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: 420,
                      maxHeight:
                          MediaQuery.sizeOf(overlayContext).height * 0.80,
                    ),
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    decoration: BoxDecoration(
                      color: AppColors.darkSurface,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: AppColors.darkBorder),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                hovered ??
                                    (isMuscles
                                        ? 'Slide to a muscle'
                                        : 'Slide to equipment'),
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: hovered != null
                                      ? AppColors.accent
                                      : AppColors.darkInk,
                                ),
                              ),
                            ),
                            Text(
                              hovered != null ? 'Release to filter' : 'Release to tap',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.darkMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (isMuscles)
                          MuscleBodyChooser(
                            controller: _muscleController,
                            selectedMuscles: widget.filter.muscles,
                            highlightedMuscle: hovered,
                            onToggleMuscle: (_) {},
                          )
                        else
                          EquipmentChooserGrid(
                            controller: _equipController,
                            selectedEquipment: widget.filter.equipment.toSet(),
                            highlightedEquipment: hovered,
                            onTapEquipment: (_) {},
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_holdOverlay!);
  }

  void _updateHoldPosition(Offset globalPos) {
    if (_holdOverlay == null) return;
    final hit = _activeHoldMode == 'muscles'
        ? _muscleController.hitTestGlobalPosition(globalPos)
        : _equipController.hitTestGlobalPosition(globalPos);
    if (hit != _hoveredItem) {
      _hoveredItem = hit;
      if (hit != null) {
        HapticFeedback.selectionClick();
      }
      _holdOverlay?.markNeedsBuild();
    }
  }

  void _endHoldOverlay() {
    final mode = _activeHoldMode;
    final chosen = _hoveredItem;
    _removeHoldOverlay();

    if (mode == null) return;

    if (chosen != null) {
      HapticFeedback.lightImpact();
      if (mode == 'muscles') {
        final next = List<String>.of(widget.filter.muscles);
        if (next.contains(chosen)) {
          next.remove(chosen);
        } else {
          next.add(chosen);
        }
        widget.onChanged(widget.filter.copyWith(muscles: next));
      } else {
        final next = List<String>.of(widget.filter.equipment);
        if (next.contains(chosen)) {
          next.remove(chosen);
        } else {
          next.add(chosen);
        }
        widget.onChanged(widget.filter.copyWith(equipment: next));
      }
    } else {
      // Released without dragging onto a target: open interactive chooser sheet.
      if (mode == 'muscles') {
        _openMuscles(context);
      } else {
        _openEquipment(context);
      }
    }
  }

  Future<void> _openMuscles(BuildContext context) async {
    final result = await showMuscleChooserSheet(
      context,
      initialMuscles: widget.filter.muscles,
      showClear: true,
    );
    if (result != null) {
      widget.onChanged(widget.filter.copyWith(muscles: result));
    }
  }

  Future<void> _openEquipment(BuildContext context) async {
    final result = await showEquipmentChooserSheet(
      context,
      initialEquipment: widget.filter.equipment,
      multiSelect: true,
    );
    if (result != null) {
      widget.onChanged(widget.filter.copyWith(equipment: result));
    }
  }

  Future<void> _openGyms(BuildContext context, List<String> gyms) async {
    var current = List<String>.of(widget.filter.gyms);
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Gym',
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
                    for (var i = 0; i < gyms.length; i++)
                      InkWell(
                        onTap: () {
                          setSheetState(() {
                            if (current.contains(gyms[i])) {
                              current.remove(gyms[i]);
                            } else {
                              current.add(gyms[i]);
                            }
                          });
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 54),
                          decoration: i < gyms.length - 1
                              ? const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.darkBorder,
                                    ),
                                  ),
                                )
                              : null,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  gyms[i],
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: current.contains(gyms[i])
                                        ? AppColors.accent
                                        : AppColors.darkInk,
                                  ),
                                ),
                              ),
                              if (current.contains(gyms[i]))
                                const Icon(
                                  Icons.check_rounded,
                                  color: AppColors.accent,
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (current.isNotEmpty) ...[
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
            );
          },
        );
      },
    );
    if (result != null) {
      widget.onChanged(widget.filter.copyWith(gyms: result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final gyms = allGymNames();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _FacetChip(
          icon: Icons.accessibility_new_rounded,
          label: _chipLabel('Muscles', widget.filter.muscles),
          active: widget.filter.muscles.isNotEmpty,
          onTap: () => _openMuscles(context),
          onClear: widget.filter.muscles.isEmpty
              ? null
              : () => widget.onChanged(widget.filter.copyWith(muscles: [])),
          onHoldStart: () => _startHoldOverlay('muscles'),
          onHoldMove: _updateHoldPosition,
          onHoldEnd: _endHoldOverlay,
          onHoldCancel: _removeHoldOverlay,
        ),
        _FacetChip(
          icon: Icons.fitness_center_rounded,
          label: _chipLabel('Equipment', widget.filter.equipment),
          active: widget.filter.equipment.isNotEmpty,
          onTap: () => _openEquipment(context),
          onClear: widget.filter.equipment.isEmpty
              ? null
              : () => widget.onChanged(widget.filter.copyWith(equipment: [])),
          onHoldStart: () => _startHoldOverlay('equipment'),
          onHoldMove: _updateHoldPosition,
          onHoldEnd: _endHoldOverlay,
          onHoldCancel: _removeHoldOverlay,
        ),
        if (gyms.isNotEmpty)
          _FacetChip(
            icon: Icons.location_on_outlined,
            label: _chipLabel('Gym', widget.filter.gyms),
            active: widget.filter.gyms.isNotEmpty,
            onTap: () => _openGyms(context, gyms),
            onClear: widget.filter.gyms.isEmpty
                ? null
                : () => widget.onChanged(widget.filter.copyWith(gyms: [])),
          ),
      ],
    );
  }
}

class _FacetChip extends StatelessWidget {
  const _FacetChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.onClear,
    this.onHoldStart,
    this.onHoldMove,
    this.onHoldEnd,
    this.onHoldCancel,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final VoidCallback? onHoldStart;
  final ValueChanged<Offset>? onHoldMove;
  final VoidCallback? onHoldEnd;
  final VoidCallback? onHoldCancel;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.lightInk : AppColors.darkInk;
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: GestureDetector(
        onLongPressStart: onHoldStart == null ? null : (_) => onHoldStart!(),
        onLongPressMoveUpdate: onHoldMove == null
            ? null
            : (details) => onHoldMove!(details.globalPosition),
        onLongPressEnd: onHoldEnd == null ? null : (_) => onHoldEnd!(),
        onLongPressCancel: onHoldCancel,
        child: Material(
          color: active ? AppColors.accent : AppColors.darkSurfaceAlt,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: EdgeInsets.fromLTRB(12, 10, onClear != null ? 6 : 12, 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  if (onClear != null) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: onClear,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(Icons.close_rounded, size: 16, color: fg),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain exercise row matching the prototype: 56px avatar, full unwrapped name,
/// primary muscle · gym/equipment subtitle, and optional last logged set.
class ExerciseListRow extends StatelessWidget {
  const ExerciseListRow({
    super.key,
    required this.exercise,
    required this.onTap,
    this.lastSetLabel,
  });

  final ExerciseDefinition exercise;
  final VoidCallback onTap;
  final String? lastSetLabel;

  @override
  Widget build(BuildContext context) {
    final subtitle = exerciseMetaSubtitle(exercise);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ExerciseAvatar.fromDefinition(exercise, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exercise.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.darkMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (lastSetLabel != null && lastSetLabel!.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                lastSetLabel!,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.darkMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
