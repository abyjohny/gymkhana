import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/attendance/providers/attendance_provider.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isQrScannerMode = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendanceState = ref.watch(attendanceProvider);
    final membersState = ref.watch(membersProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Logs'),
        actions: [
          IconButton(
            icon: Icon(_isQrScannerMode ? Icons.list : Icons.qr_code_scanner),
            tooltip: _isQrScannerMode ? 'List View' : 'QR Scanner Mode',
            onPressed: () => setState(() => _isQrScannerMode = !_isQrScannerMode),
          ),
        ],
      ),
      body: _isQrScannerMode
          ? _buildQrScannerView(context)
          : Column(
              children: [
                // Search Bar to lookup members for check-in/out
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: const InputDecoration(
                      hintText: 'Search members to check-in/out...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),

                // If user is searching, show the member search check-in list
                if (_searchQuery.isNotEmpty)
                  Expanded(
                    child: _buildSearchAndCheckInList(context, ref, membersState, attendanceState),
                  )
                else
                  // Else, show today's checked-in members list
                  Expanded(
                    child: _buildCheckedInList(context, attendanceState),
                  ),
              ],
            ),
    );
  }

  // View: Daily check-ins logs
  Widget _buildCheckedInList(
    BuildContext context,
    AsyncValue<List<AttendanceWithMember>> attendanceState,
  ) {
    final theme = Theme.of(context);

    return attendanceState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(child: Text('Error loading logs: $err')),
      data: (list) {
        if (list.isEmpty) {
          return const PremiumEmptyState(
            icon: Icons.check_circle_outline,
            title: 'No Check-ins Today',
            description: 'Search a member to manually check them in, or tap the QR icon above to scan.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Text(
                "Today's Workouts (${list.length})",
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final item = list[index];
                  final att = item.attendance;
                  final member = item.member;

                  return Card(
                    child: ListTile(
                      title: Text(member.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        'In: ${DateFormatter.formatTime(att.checkInTime)} via ${att.source.label}',
                      ),
                      trailing: att.checkOutTime != null
                          ? Text(
                              '${att.durationInMinutes}m duration',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
                            )
                          : OutlinedButton(
                              onPressed: () => ref.read(attendanceProvider.notifier).checkOutMember(att.id),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              ),
                              child: const Text('Checkout', style: TextStyle(fontSize: 11)),
                            ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // View: Live search results for check-in toggles
  Widget _buildSearchAndCheckInList(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<MemberWithTags>> membersState,
    AsyncValue<List<AttendanceWithMember>> attendanceState,
  ) {
    return membersState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Text('Error: $err'),
      data: (membersList) {
        // Filter members by query
        final filteredMembers = membersList.where((m) {
          final name = m.member.fullName.toLowerCase();
          final id = m.member.membershipId.toLowerCase();
          final q = _searchQuery.toLowerCase();
          return name.contains(q) || id.contains(q);
        }).toList();

        if (filteredMembers.isEmpty) {
          return const PremiumEmptyState(
            icon: Icons.search_off,
            title: 'Member Not Found',
            description: 'No active members registered match your lookup query.',
          );
        }

        final todayStr = DateFormatter.toCalendarDay(DateTime.now());

        return attendanceState.maybeWhen(
          data: (todayAttendance) {
            return ListView.builder(
              itemCount: filteredMembers.length,
              itemBuilder: (context, index) {
                final member = filteredMembers[index].member;
                
                // Check if this member is checked in today
                final checkedInItem = todayAttendance.firstWhere(
                  (att) => att.attendance.memberId == member.id && att.attendance.attendanceDate == todayStr,
                  orElse: () => AttendanceWithMember(
                    attendance: AttendanceData(
                      id: 0,
                      memberId: 0,
                      attendanceDate: '',
                      checkInTime: DateTime.now(),
                      source: AttendanceSource.manual,
                    ),
                    member: member,
                  ),
                );

                final isCheckedIn = checkedInItem.attendance.id != 0;
                final isCheckedOut = checkedInItem.attendance.checkOutTime != null;

                return Card(
                  child: ListTile(
                    title: Text(member.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${member.membershipId} • ${member.phone}'),
                    trailing: isCheckedIn
                        ? (isCheckedOut
                            ? const Text(
                                'Done (Checked-out)',
                                style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold),
                              )
                            : OutlinedButton.icon(
                                onPressed: () => ref.read(attendanceProvider.notifier).checkOutMember(checkedInItem.attendance.id),
                                icon: const Icon(Icons.logout, size: 14),
                                label: const Text('Checkout', style: TextStyle(fontSize: 11)),
                              ))
                        : ElevatedButton.icon(
                            onPressed: () async {
                              final ok = await ref.read(attendanceProvider.notifier).checkInMember(
                                    member.id,
                                    AttendanceSource.manual,
                                  );
                              if (ok) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('${member.fullName} checked-in.')),
                                );
                              }
                            },
                            icon: const Icon(Icons.login, size: 14),
                            label: const Text('Check In', style: TextStyle(fontSize: 11)),
                          ),
                  ),
                );
              },
            );
          },
          orElse: () => const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }

  // Placeholder QR scanner preview view
  Widget _buildQrScannerView(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            height: 280,
            width: 280,
            decoration: BoxDecoration(
              color: Colors.blueGrey.shade100,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.colorScheme.primary, width: 2),
            ),
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.qr_code_scanner, size: 64, color: Colors.indigo),
                  SizedBox(height: 12),
                  Text(
                    'QR Camera Scanner Preview',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
                  ),
                  SizedBox(height: 4),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0),
                    child: Text(
                      'Ready to compile with mobile_scanner',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Camera check-in auto-registers sessions instantly as members present their code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => setState(() => _isQrScannerMode = false),
            icon: const Icon(Icons.list),
            label: const Text('Return to List View'),
          ),
        ],
      ),
    );
  }
}
