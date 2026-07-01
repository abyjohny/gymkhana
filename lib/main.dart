import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/core/services/router.dart';
import 'package:gymkhana/core/theme/app_theme.dart';

void main() async {
  // Ensure Flutter binding is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize directory folder structure locally
  await FolderManager.instance.init();

  // Run the application wrapped in ProviderScope for Riverpod state management
  runApp(
    const ProviderScope(
      child: GymFlowApp(),
    ),
  );
}

class GymFlowApp extends ConsumerWidget {
  const GymFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // In V1 settings we will read themeMode dynamically.
    // For the initial bootstrap, we default to the system settings theme.
    return MaterialApp.router(
      title: 'GymFlow',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      routerConfig: appRouter,
    );
  }
}
