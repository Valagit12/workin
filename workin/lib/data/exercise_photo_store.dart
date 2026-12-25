import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Stores exercise photos as files on disk so Hive only holds a relative
/// filename reference.
class ExercisePhotoStore {
  ExercisePhotoStore._();

  static const _folderName = 'exercise_photos';
  static Directory? _overrideBaseDir;

  /// Allows tests to direct photo storage to a temporary directory.
  static void setBaseDirectoryForTesting(Directory? dir) {
    _overrideBaseDir = dir;
  }

  static Future<Directory> _photosDir() async {
    final base = _overrideBaseDir ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/$_folderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Writes [bytes] to a unique file and returns the relative filename to store
  /// on `ExerciseDefinition.photoPath`.
  static Future<String> savePhotoBytes(
    Uint8List bytes, {
    String extension = 'png',
  }) async {
    final dir = await _photosDir();
    final cleanExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ext = cleanExt.isEmpty ? 'png' : cleanExt.toLowerCase();
    final filename = 'ex_${DateTime.now().microsecondsSinceEpoch}.$ext';
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    return filename;
  }

  /// Resolves a stored [photoRef] (filename or absolute path) to a [File], or
  /// `null` if [photoRef] is empty.
  static Future<File?> resolvePhotoFile(String? photoRef) async {
    final trimmed = photoRef?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains('\\')) {
      return File(trimmed);
    }
    final dir = await _photosDir();
    return File('${dir.path}/$trimmed');
  }

  /// Deletes the file referenced by [photoRef] if it exists.
  static Future<void> deletePhoto(String? photoRef) async {
    final file = await resolvePhotoFile(photoRef);
    if (file != null && await file.exists()) {
      await file.delete();
    }
  }
}
