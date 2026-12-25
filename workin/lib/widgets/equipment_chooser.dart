import 'package:flutter/material.dart';

import '../appconstants.dart';
import '../models/exercise_taxonomy.dart';
import 'exercise_avatar.dart';

/// Controller exposing global-coordinate hit-testing for [EquipmentChooserGrid]
/// so press-and-hold drag-to-pick overlays can resolve the tile under a finger.
class EquipmentChooserController {
  String? Function(Offset globalPosition)? _hitTest;

  String? hitTestGlobalPosition(Offset globalPosition) =>
      _hitTest?.call(globalPosition);
}

/// 9 picture tiles for equipment selection, shared by the exercise form
/// (single-select) and exercise/picker filters (multi-select).
class EquipmentChooserGrid extends StatefulWidget {
  const EquipmentChooserGrid({
    super.key,
    required this.selectedEquipment,
    required this.onTapEquipment,
    this.highlightedEquipment,
    this.controller,
  });

  final Set<String> selectedEquipment;
  final ValueChanged<String> onTapEquipment;
  final String? highlightedEquipment;
  final EquipmentChooserController? controller;

  @override
  State<EquipmentChooserGrid> createState() => _EquipmentChooserGridState();
}

class _EquipmentChooserGridState extends State<EquipmentChooserGrid> {
  final Map<String, GlobalKey> _tileKeys = {
    for (final equip in allEquipment) equip: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    widget.controller?._hitTest = _hitTestGlobal;
  }

  @override
  void didUpdateWidget(covariant EquipmentChooserGrid oldWidget) {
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
    for (final entry in _tileKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final local = box.globalToLocal(globalPos);
      if (local.dx >= 0 &&
          local.dy >= 0 &&
          local.dx <= box.size.width &&
          local.dy <= box.size.height) {
        return entry.key;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.96,
      children: [
        for (final equip in allEquipment)
          KeyedSubtree(
            key: _tileKeys[equip],
            child: _EquipmentTile(
              label: equip,
              selected:
                  widget.selectedEquipment.contains(equip) ||
                  widget.highlightedEquipment == equip,
              onTap: () => widget.onTapEquipment(equip),
            ),
          ),
      ],
    );
  }
}

class _EquipmentTile extends StatelessWidget {
  const _EquipmentTile({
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
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.darkSurfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              EquipmentIcon(equipment: label, size: 42),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  height: 1.15,
                  color: selected ? AppColors.accent : AppColors.darkInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the 9-tile equipment chooser in a bottom sheet.
/// - In single-select mode (`multiSelect: false`, exercise form), tapping a
///   tile returns immediately with `[choice]`.
/// - In multi-select mode (`multiSelect: true`, filters), users toggle multiple
///   tiles and tap Done (or Clear).
Future<List<String>?> showEquipmentChooserSheet(
  BuildContext context, {
  required List<String> initialEquipment,
  bool multiSelect = false,
}) async {
  var current = List<String>.of(initialEquipment);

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
          void onTap(String equip) {
            if (!multiSelect) {
              Navigator.of(sheetContext).pop([equip]);
              return;
            }
            setSheetState(() {
              if (current.contains(equip)) {
                current.remove(equip);
              } else {
                current.add(equip);
              }
            });
          }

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
                          'Equipment',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(sheetContext).pop(
                          multiSelect ? current : null,
                        ),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  EquipmentChooserGrid(
                    selectedEquipment: current.toSet(),
                    onTapEquipment: onTap,
                  ),
                  if (multiSelect) ...[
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
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
