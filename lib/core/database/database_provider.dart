import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymkhana/core/database/app_database.dart';

// Provider that manages the single instance of our local SQLite database
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  
  // Ensure the database is closed when the provider is disposed
  ref.onDispose(() {
    db.close();
  });
  
  return db;
});
