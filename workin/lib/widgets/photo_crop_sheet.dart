import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../appconstants.dart';

/// Pure-Flutter square photo cropper matching the prototype ("Fit the machine",
/// drag to pan + zoom slider 1x–4x, outputs a 480×480 square PNG).
Future<Uint8List?> showSquarePhotoCropSheet(
  BuildContext context, {
  required Uint8List imageBytes,
}) async {
  ui.Image decoded;
  try {
    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    decoded = frame.image;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'That photo could not be opened. Try a JPEG or PNG.',
          ),
        ),
      );
    }
    return null;
  }

  if (!context.mounted) {
    decoded.dispose();
    return null;
  }

  final result = await showModalBottomSheet<Uint8List>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _PhotoCropSheetBody(image: decoded),
  );

  decoded.dispose();
  return result;
}

class _PhotoCropSheetBody extends StatefulWidget {
  const _PhotoCropSheetBody({required this.image});

  final ui.Image image;

  @override
  State<_PhotoCropSheetBody> createState() => _PhotoCropSheetBodyState();
}

class _PhotoCropSheetBodyState extends State<_PhotoCropSheetBody> {
  double _zoom = 1.0;
  Offset _offset = Offset.zero;
  double _boxSize = 300;
  bool _initialized = false;
  bool _rendering = false;

  double get _baseScale {
    final minDim = math.min(
      widget.image.width.toDouble(),
      widget.image.height.toDouble(),
    );
    return minDim <= 0 ? 1.0 : _boxSize / minDim;
  }

  double get _scale => _baseScale * _zoom;

  Offset _clampOffset(Offset raw, double scale) {
    final imgW = widget.image.width * scale;
    final imgH = widget.image.height * scale;
    final minX = math.min(0.0, _boxSize - imgW);
    final minY = math.min(0.0, _boxSize - imgH);
    return Offset(
      raw.dx.clamp(minX, 0.0),
      raw.dy.clamp(minY, 0.0),
    );
  }

  void _ensureInitialized(double size) {
    if (_initialized && (_boxSize - size).abs() < 0.5) return;
    _boxSize = size;
    final k = _scale;
    _offset = _clampOffset(
      Offset(
        (_boxSize - widget.image.width * k) / 2,
        (_boxSize - widget.image.height * k) / 2,
      ),
      k,
    );
    _initialized = true;
  }

  void _setZoom(double newZoom) {
    final oldScale = _scale;
    final center = _boxSize / 2;
    final px = (center - _offset.dx) / oldScale;
    final py = (center - _offset.dy) / oldScale;
    setState(() {
      _zoom = newZoom;
      final newScale = _scale;
      _offset = _clampOffset(
        Offset(center - px * newScale, center - py * newScale),
        newScale,
      );
    });
  }

  Future<void> _exportCropped() async {
    if (_rendering) return;
    setState(() => _rendering = true);

    try {
      const outSize = 480;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, 480, 480),
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 480, 480),
        Paint()..color = AppColors.darkSurfaceAlt,
      );

      final k = _scale;
      final src = Rect.fromLTWH(
        -_offset.dx / k,
        -_offset.dy / k,
        _boxSize / k,
        _boxSize / k,
      );
      const dst = Rect.fromLTWH(0, 0, 480, 480);
      canvas.drawImageRect(
        widget.image,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final outImage = await picture.toImage(outSize, outSize);
      final byteData = await outImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      outImage.dispose();
      picture.dispose();

      if (!mounted) return;
      Navigator.of(context).pop(byteData?.buffer.asUint8List());
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                    'Fit the machine',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = math.min(320.0, constraints.maxWidth);
                  _ensureInitialized(size);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      width: size,
                      height: size,
                      color: Colors.black,
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            _offset = _clampOffset(
                              _offset + details.delta,
                              _scale,
                            );
                          });
                        },
                        child: CustomPaint(
                          size: Size(size, size),
                          painter: _CropPreviewPainter(
                            image: widget.image,
                            offset: _offset,
                            scale: _scale,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Zoom (drag the photo to move it)',
              style: TextStyle(
                color: AppColors.darkMuted,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            Slider(
              value: _zoom,
              min: 1.0,
              max: 4.0,
              activeColor: AppColors.accent,
              onChanged: _setZoom,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _rendering ? null : _exportCropped,
              child: Text(_rendering ? 'Cropping...' : 'Use photo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropPreviewPainter extends CustomPainter {
  const _CropPreviewPainter({
    required this.image,
    required this.offset,
    required this.scale,
  });

  final ui.Image image;
  final Offset offset;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale, scale);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CropPreviewPainter oldDelegate) =>
      oldDelegate.offset != offset ||
      oldDelegate.scale != scale ||
      oldDelegate.image != image;
}
