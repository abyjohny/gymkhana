import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FolderManager {
  static final FolderManager instance = FolderManager._internal();
  FolderManager._internal();

  late final Directory appDocsDir;
  late final Directory photosDir;
  late final Directory backupsDir;
  late final Directory exportsDir;
  late final Directory reportsDir;

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    if (kIsWeb) {
      appDocsDir = Directory('');
      photosDir = Directory('');
      backupsDir = Directory('');
      exportsDir = Directory('');
      reportsDir = Directory('');
      _initialized = true;
      return;
    }

    appDocsDir = await getApplicationDocumentsDirectory();

    photosDir = Directory(p.join(appDocsDir.path, 'storage', 'photos'));
    backupsDir = Directory(p.join(appDocsDir.path, 'storage', 'backups'));
    exportsDir = Directory(p.join(appDocsDir.path, 'storage', 'exports'));
    reportsDir = Directory(p.join(appDocsDir.path, 'storage', 'reports'));

    // Create directories if they do not exist
    await photosDir.create(recursive: true);
    await backupsDir.create(recursive: true);
    await exportsDir.create(recursive: true);
    await reportsDir.create(recursive: true);

    _initialized = true;
  }

  // Get full path of a member photo from its relative name
  String getPhotoPath(String fileName) {
    return p.join(photosDir.path, fileName);
  }

  // Save an image to the photos folder and return its relative name
  Future<String> saveMemberPhoto(String sourcePath, String memberId) async {
    await init();
    final extension = p.extension(sourcePath);
    final fileName = 'member_$memberId$extension';
    final targetPath = getPhotoPath(fileName);

    // Delete existing if it exists
    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    // Copy to target location
    await File(sourcePath).copy(targetPath);
    return fileName;
  }

  // Delete a photo file if it exists (garbage collection)
  Future<void> deletePhoto(String? fileName) async {
    if (fileName == null || fileName.isEmpty) return;
    await init();
    final path = getPhotoPath(fileName);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
