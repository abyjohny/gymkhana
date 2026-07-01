import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String? _selectedTag;
  List<String> _availableTags = [];

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  // Load tags dynamically from DB to populate filter chips
  Future<void> _loadTags() async {
    final db = ref.read(databaseProvider);
    final tags = await (db.select(db.tags)).get();
    setState(() {
      _availableTags = tags.map((t) => t.name).toList();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    ref.read(membersProvider.notifier).fetchMembers(
          query: value,
          tagFilter: _selectedTag,
        );
  }

  void _onTagSelected(String? tag) {
    setState(() {
      _selectedTag = tag;
    });
    ref.read(membersProvider.notifier).fetchMembers(
          query: _searchController.text,
          tagFilter: tag,
        );
  }

  @override
  Widget build(BuildContext context) {
    final membersState = ref.watch(membersProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Members Ledger'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/members/add'),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // 1. Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 12.0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search by name, phone, membership ID...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
          ),

          // 2. Tag Filters Chips Row
          if (_availableTags.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                itemCount: _availableTags.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final isSelected = _selectedTag == null;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: const Text('All Members'),
                        selected: isSelected,
                        onSelected: (_) => _onTagSelected(null),
                      ),
                    );
                  }

                  final tag = _availableTags[index - 1];
                  final isSelected = _selectedTag == tag;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text(tag),
                      selected: isSelected,
                      onSelected: (selected) {
                        _onTagSelected(selected ? tag : null);
                      },
                    ),
                  );
                },
              ),
            ),

          // 3. List display
          Expanded(
            child: membersState.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
              data: (membersList) {
                if (membersList.isEmpty) {
                  return PremiumEmptyState(
                    icon: Icons.people_outline,
                    title: _searchController.text.isNotEmpty || _selectedTag != null
                        ? 'No Results Found'
                        : 'No Members Registered',
                    description: _searchController.text.isNotEmpty || _selectedTag != null
                        ? 'Try modifying your search text or removing the active filters.'
                        : 'Tap the button below or the "+" button in the corner to add your first member.',
                    actionLabel: _searchController.text.isNotEmpty || _selectedTag != null
                        ? 'Clear Filters'
                        : 'Register Member',
                    onActionPressed: _searchController.text.isNotEmpty || _selectedTag != null
                        ? () {
                            _searchController.clear();
                            _onTagSelected(null);
                          }
                        : () => context.push('/members/add'),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80.0),
                  itemCount: membersList.length,
                  itemBuilder: (context, index) {
                    final wrapper = membersList[index];
                    final member = wrapper.member;
                    final tags = wrapper.tags;

                    // Swipe-to-delete Dismissible wrap
                    return Dismissible(
                      key: Key('member_${member.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red.shade600,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: const Icon(Icons.delete, color: Colors.white, size: 28),
                      ),
                      confirmDismiss: (direction) async {
                        return await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Move to Recycle Bin?'),
                            content: Text(
                              'Are you sure you want to delete ${member.fullName}? You can restore them from settings later.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Delete', style: TextStyle(color: Colors.red)),
                              ),
                            ],
                          ),
                        );
                      },
                      onDismissed: (direction) {
                        ref.read(membersProvider.notifier).softDeleteMember(member.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('${member.fullName} moved to Recycle Bin.'),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () {
                                ref.read(recycleBinServiceProvider).restoreEntity('Member', member.id);
                              },
                            ),
                          ),
                        );
                      },
                      child: Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
                          leading: _buildProfilePhoto(member),
                          title: Text(
                            member.fullName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(
                                '${member.membershipId} • ${member.phone}',
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              ),
                              if (tags.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: tags.map((t) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        t.name,
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                          onTap: () => context.push('/members/${member.id}'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfilePhoto(Member member) {
    if (member.photoName == null || member.photoName!.isEmpty) {
      return CircleAvatar(
        radius: 26,
        backgroundColor: Colors.grey.shade200,
        child: Icon(Icons.person, color: Colors.grey.shade400, size: 28),
      );
    }

    final photoPath = FolderManager.instance.getPhotoPath(member.photoName!);
    final file = File(photoPath);

    if (file.existsSync()) {
      return CircleAvatar(
        radius: 26,
        backgroundImage: FileImage(file),
      );
    }

    return CircleAvatar(
      radius: 26,
      backgroundColor: Colors.grey.shade200,
      child: Icon(Icons.person, color: Colors.grey.shade400, size: 28),
    );
  }
}
