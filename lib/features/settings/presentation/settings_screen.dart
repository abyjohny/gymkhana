import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/backup_restore_service.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:path/path.dart' as p;
import 'package:gymkhana/features/expenses/providers/expenses_provider.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _profileFormKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _currencyController = TextEditingController();

  AppThemeMode _themeMode = AppThemeMode.system;
  String _timeZone = 'Asia/Kolkata';
  String _dateFormat = 'dd-MM-yyyy';
  String _currencyPosition = 'before';

  String? _tempLogoPath;
  List<File> _backupFiles = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadProfileSettings();
    _refreshBackupsList();
  }

  // Load configuration from database
  Future<void> _loadProfileSettings() async {
    final db = ref.read(databaseProvider);
    final config = await (db.select(db.organizationProfile)).getSingle();

    setState(() {
      _nameController.text = config.name;
      _phoneController.text = config.phone ?? '';
      _addressController.text = config.address ?? '';
      _currencyController.text = config.currencySymbol;
      _themeMode = config.themeMode;
      _timeZone = config.timeZone;
      _dateFormat = config.dateFormat;
      _currencyPosition = config.currencyPosition;
      _tempLogoPath = config.logoName;
    });
  }

  // Scan local backups folder to display available ZIPs
  Future<void> _refreshBackupsList() async {
    final folderMgr = FolderManager.instance;
    await folderMgr.init();

    if (await folderMgr.backupsDir.exists()) {
      final List<File> files = [];
      await for (final entity in folderMgr.backupsDir.list()) {
        if (entity is File && entity.path.endsWith('.zip')) {
          files.add(entity);
        }
      }
      // Sort newest first
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      setState(() {
        _backupFiles = files;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _currencyController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;

    setState(() {
      _tempLogoPath = image.path;
    });
  }

  Future<void> _saveProfileSettings() async {
    if (!_profileFormKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      String? finalLogoName = _tempLogoPath;
      if (_tempLogoPath != null && _tempLogoPath!.contains(Platform.pathSeparator)) {
        // Copy new logo file
        finalLogoName = await FolderManager.instance.saveMemberPhoto(_tempPhotoPathShim(_tempLogoPath!), 'org_logo');
      }

      await ref.read(settingsProvider.notifier).updateProfile(
            name: _nameController.text,
            logoName: finalLogoName,
            phone: _phoneController.text,
            address: _addressController.text,
            currencySymbol: _currencyController.text,
            themeMode: _themeMode,
            timeZone: _timeZone,
            dateFormat: _dateFormat,
            currencyPosition: _currencyPosition,
          );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Organization profile settings saved.')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String _tempPhotoPathShim(String path) => path;

  // Trigger manual backup
  Future<void> _createBackupAction() async {
    setState(() => _isLoading = true);
    try {
      final db = ref.read(databaseProvider);
      final backupService = BackupRestoreService(db);

      final path = await backupService.createBackup(_nameController.text);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup ZIP package created: ${path.substring(path.lastIndexOf(Platform.pathSeparator) + 1)}')),
      );

      _refreshBackupsList();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Restore database from selected ZIP
  Future<void> _restoreFromZip(File zipFile) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore Database?'),
        content: const Text(
          'WARNING: This will overwrite your current active database and profile photos. The app needs to reload after completion. Proceed?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore Overwrite', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);
    try {
      final db = ref.read(databaseProvider);
      final backupService = BackupRestoreService(db);

      final success = await backupService.restoreFromBackup(zipFile.path);
      if (success) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Restore Complete'),
            content: const Text('Database restored successfully. Please restart/hot-restart the app now.'),
            actions: [
              TextButton(
                onPressed: () => exit(0), // Exit to force reload in native setups
                child: const Text('Exit App'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurations'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Section 1: Business profile
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _profileFormKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Business Profile Details', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const Divider(height: 24),
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(labelText: 'Studio/Gym Name *', prefixIcon: Icon(Icons.business)),
                      validator: (v) => v == null || v.isEmpty ? 'Organization name required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(labelText: 'Contact Phone', prefixIcon: Icon(Icons.phone)),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressController,
                      decoration: const InputDecoration(labelText: 'Studio Address', prefixIcon: Icon(Icons.location_on)),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _currencyController,
                            decoration: const InputDecoration(labelText: 'Currency Symbol *', prefixIcon: Icon(Icons.attach_money)),
                            validator: (v) => v == null || v.isEmpty ? 'Symbol required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _currencyPosition,
                            decoration: const InputDecoration(labelText: 'Position'),
                            items: const [
                              DropdownMenuItem(value: 'before', child: Text('Before amount')),
                              DropdownMenuItem(value: 'after', child: Text('After amount')),
                            ],
                            onChanged: (val) => setState(() => _currencyPosition = val!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<AppThemeMode>(
                            value: _themeMode,
                            decoration: const InputDecoration(labelText: 'Default Theme'),
                            items: AppThemeMode.values.map((t) {
                              return DropdownMenuItem(value: t, child: Text(t.label));
                            }).toList(),
                            onChanged: (val) => setState(() => _themeMode = val!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _dateFormat,
                            decoration: const InputDecoration(labelText: 'Date Format'),
                            items: const [
                              DropdownMenuItem(value: 'dd-MM-yyyy', child: Text('DD-MM-YYYY')),
                              DropdownMenuItem(value: 'yyyy-MM-dd', child: Text('YYYY-MM-DD')),
                              DropdownMenuItem(value: 'MM/dd/yyyy', child: Text('MM/DD/YYYY')),
                            ],
                            onChanged: (val) => setState(() => _dateFormat = val!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _saveProfileSettings,
                        child: const Text('Save Settings'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Section 2: Backup Dashboard
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Database Backups', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : _createBackupAction,
                        icon: const Icon(Icons.backup, size: 16),
                        label: const Text('Backup Now', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  if (_backupFiles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16.0),
                      child: Center(
                        child: Text(
                          'No local backups found on device.',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _backupFiles.length,
                      itemBuilder: (context, index) {
                        final file = _backupFiles[index];
                        final filename = p.basename(file.path);
                        final sizeKb = file.lengthSync() / 1024.0;
                        final modDate = file.lastModifiedSync();

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.archive_outlined, color: Colors.amber),
                          title: Text(filename, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          subtitle: Text('Size: ${sizeKb.toStringAsFixed(1)} KB • ${modDate.toString().substring(0, 16)}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.restore, color: Colors.blue),
                            tooltip: 'Restore Backup',
                            onPressed: () => _restoreFromZip(file),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Section 3: Expense Categories config
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Expense Categories', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, color: Colors.indigo),
                        onPressed: () => _showAddCategoryDialog(context),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  FutureBuilder<List<ExpenseCategory>>(
                    future: ref.read(expenseCategoriesProvider.future),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                      final cats = snapshot.data!;

                      return Wrap(
                        spacing: 8.0,
                        runSpacing: 8.0,
                        children: cats.map((cat) {
                          Color color = Colors.grey;
                          try {
                            color = Color(int.parse(cat.color.replaceAll('#', '0xFF')));
                          } catch (_) {}

                          return Chip(
                            avatar: Icon(_getCategoryIcon(cat.icon), color: color, size: 16),
                            label: Text(cat.name),
                            backgroundColor: color.withOpacity(0.08),
                            side: BorderSide(color: color.withOpacity(0.2)),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // Dialog to append a new custom expense category
  void _showAddCategoryDialog(BuildContext context) {
    final nameController = TextEditingController();
    String iconName = 'more_horiz';
    String colorHex = '#E57373';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Add Custom Category'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'Category Name *'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: iconName,
                    decoration: const InputDecoration(labelText: 'Icon'),
                    items: const [
                      DropdownMenuItem(value: 'home', child: Text('Home/Rent')),
                      DropdownMenuItem(value: 'bolt', child: Text('Bolt/Power')),
                      DropdownMenuItem(value: 'people', child: Text('People/Staff')),
                      DropdownMenuItem(value: 'build', child: Text('Build/Repair')),
                      DropdownMenuItem(value: 'campaign', child: Text('Campaign/Ads')),
                      DropdownMenuItem(value: 'shopping_basket', child: Text('Basket/Products')),
                      DropdownMenuItem(value: 'more_horiz', child: Text('Horizontal More')),
                    ],
                    onChanged: (val) => setState(() => iconName = val!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: colorHex,
                    decoration: const InputDecoration(labelText: 'Color Hex Tag'),
                    items: const [
                      DropdownMenuItem(value: '#E57373', child: Text('Crimson Light')),
                      DropdownMenuItem(value: '#FFD54F', child: Text('Amber Light')),
                      DropdownMenuItem(value: '#64B5F6', child: Text('Sky Blue Light')),
                      DropdownMenuItem(value: '#81C784', child: Text('Emerald Light')),
                      DropdownMenuItem(value: '#BA68C8', child: Text('Purple Light')),
                      DropdownMenuItem(value: '#4DB6AC', child: Text('Teal Light')),
                    ],
                    onChanged: (val) => setState(() => colorHex = val!),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: () async {
                    if (nameController.text.trim().isEmpty) return;
                    await ref.read(expensesProvider.notifier).addExpenseCategory(
                          name: nameController.text.trim(),
                          icon: iconName,
                          colorHex: colorHex,
                        );
                    Navigator.pop(context);
                    _loadProfileSettings(); // reload chip list
                  },
                  child: const Text('Create'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  IconData _getCategoryIcon(String name) {
    switch (name) {
      case 'home':
        return Icons.home;
      case 'bolt':
        return Icons.bolt;
      case 'people':
        return Icons.people;
      case 'build':
        return Icons.build;
      case 'campaign':
        return Icons.campaign;
      case 'shopping_basket':
        return Icons.shopping_basket;
      default:
        return Icons.more_horiz;
    }
  }
}
