import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/services/folder_manager.dart';

class BackupRestoreService {
  final AppDatabase _db;
  final String _appVersion = '1.0.0';
  final String _minSupportedVersion = '1.0.0';

  BackupRestoreService(this._db);

  // Locate the SQLite database file on the device
  Future<File> _getDatabaseFile() async {
    if (kIsWeb) {
      throw UnsupportedError('Database file access is not supported on Web.');
    }
    final supportDir = await getApplicationSupportDirectory();
    final docDir = await getApplicationDocumentsDirectory();

    // Check support directory (Drift Flutter default on many platforms)
    var dbFile = File(p.join(supportDir.path, 'gymflow_db.sqlite'));
    if (await dbFile.exists()) return dbFile;

    // Check documents directory fallback
    dbFile = File(p.join(docDir.path, 'gymflow_db.sqlite'));
    if (await dbFile.exists()) return dbFile;

    // Default target path
    return dbFile;
  }

  // Create a ZIP backup of database and profile photos
  Future<String> createBackup(String organizationName) async {
    final folderMgr = FolderManager.instance;
    await folderMgr.init();

    final dbFile = await _getDatabaseFile();
    if (!await dbFile.exists()) {
      throw Exception('Database file not found. Input data first to initialize database.');
    }

    // Create a temporary backup directory
    final tempDir = Directory(p.join(Directory.systemTemp.path, 'gymflow_backup_temp'));
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    await tempDir.create();

    // 1. Copy database file to temp
    final tempDbFile = File(p.join(tempDir.path, 'gymflow_db.sqlite'));
    await dbFile.copy(tempDbFile.path);

    // 2. Copy photos to temp/photos
    final tempPhotosDir = Directory(p.join(tempDir.path, 'photos'));
    await tempPhotosDir.create();
    if (await folderMgr.photosDir.exists()) {
      await for (final entity in folderMgr.photosDir.list()) {
        if (entity is File) {
          final target = p.join(tempPhotosDir.path, p.basename(entity.path));
          await entity.copy(target);
        }
      }
    }

    // 3. Create manifest.json
    final manifest = {
      'manifestVersion': 1,
      'databaseVersion': _db.schemaVersion,
      'backupDate': DateTime.now().toIso8601String(),
      'organizationName': organizationName,
      'appVersion': _appVersion,
      'minimumSupportedVersion': _minSupportedVersion,
    };
    final manifestFile = File(p.join(tempDir.path, 'manifest.json'));
    await manifestFile.writeAsString(jsonEncode(manifest));

    // 4. Compress to ZIP
    final zipEncoder = ZipFileEncoder();
    final backupFileName = 'backup_${DateTime.now().millisecondsSinceEpoch}.zip';
    final backupPath = p.join(folderMgr.backupsDir.path, backupFileName);

    zipEncoder.create(backupPath);
    await zipEncoder.addDirectory(tempDir);
    zipEncoder.close();

    // Clean up temp files
    await tempDir.delete(recursive: true);

    return backupPath;
  }

  // Restore the database and profile photos from a backup ZIP
  Future<bool> restoreFromBackup(String zipPath) async {
    final folderMgr = FolderManager.instance;
    await folderMgr.init();

    final zipFile = File(zipPath);
    if (!await zipFile.exists()) {
      throw Exception('Backup file does not exist at path: $zipPath');
    }

    // Create a temporary extraction directory
    final tempDir = Directory(p.join(Directory.systemTemp.path, 'gymflow_restore_temp'));
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    await tempDir.create();

    // 1. Extract ZIP contents
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final file in archive) {
      final filename = file.name;
      if (file.isFile) {
        final data = file.content as List<int>;
        final outFile = File(p.join(tempDir.path, filename));
        await outFile.create(recursive: true);
        await outFile.writeAsBytes(data);
      }
    }

    // 2. Validate manifest.json
    final manifestFile = File(p.join(tempDir.path, 'gymflow_backup_temp', 'manifest.json'));
    if (!await manifestFile.exists()) {
      await tempDir.delete(recursive: true);
      throw Exception('Invalid backup format: manifest.json is missing.');
    }

    final manifestContent = await manifestFile.readAsString();
    final manifest = jsonDecode(manifestContent) as Map<String, dynamic>;

    final minVerStr = manifest['minimumSupportedVersion'] as String? ?? '1.0.0';
    // Validate compatibility (Simple check for MVP, can be expanded)
    if (minVerStr != _minSupportedVersion) {
      await tempDir.delete(recursive: true);
      throw Exception('Backup version incompatibility. Minimum supported version required is $minVerStr.');
    }

    // 3. Close database connection before replacing files
    await _db.close();

    // 4. Overwrite SQLite database file
    final extractedDbFile = File(p.join(tempDir.path, 'gymflow_backup_temp', 'gymflow_db.sqlite'));
    if (await extractedDbFile.exists()) {
      final targetDbFile = await _getDatabaseFile();
      
      // Ensure target directory exists
      await targetDbFile.parent.create(recursive: true);
      
      // Copy over
      await extractedDbFile.copy(targetDbFile.path);
    }

    // 5. Restore photos (Copy files to photosDir)
    final extractedPhotosDir = Directory(p.join(tempDir.path, 'gymflow_backup_temp', 'photos'));
    if (await extractedPhotosDir.exists()) {
      // Clear existing photos folder first
      if (await folderMgr.photosDir.exists()) {
        await folderMgr.photosDir.delete(recursive: true);
      }
      await folderMgr.photosDir.create(recursive: true);

      await for (final entity in extractedPhotosDir.list()) {
        if (entity is File) {
          final target = p.join(folderMgr.photosDir.path, p.basename(entity.path));
          await entity.copy(target);
        }
      }
    }

    // Clean up temporary files
    await tempDir.delete(recursive: true);

    // Note: The caller must restart/reload the application or reinitialize the database connection provider.
    return true;
  }
}
