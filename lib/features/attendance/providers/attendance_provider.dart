import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';

// Wrapper linking attendance details with Member metadata
class AttendanceWithMember {
  final AttendanceData attendance;
  final Member member;

  AttendanceWithMember({required this.attendance, required this.member});
}

class AttendanceNotifier extends StateNotifier<AsyncValue<List<AttendanceWithMember>>> {
  final AppDatabase _db;
  final Ref _ref;

  AttendanceNotifier(this._db, this._ref) : super(const AsyncValue.loading()) {
    fetchAttendanceForDate(DateTime.now());
  }

  Future<void> fetchAttendanceForDate(DateTime date) async {
    state = const AsyncValue.loading();
    try {
      final dateStr = DateFormatter.toCalendarDay(date);
      final query = _db.select(_db.attendance)
        ..where((t) => t.attendanceDate.equals(dateStr))
        ..orderBy([(t) => OrderingTerm(expression: t.checkInTime, mode: OrderingMode.desc)]);

      final attendanceList = await query.get();
      final List<AttendanceWithMember> results = [];

      for (final att in attendanceList) {
        final member = await (_db.select(_db.members)..where((t) => t.id.equals(att.memberId))).getSingle();
        results.add(AttendanceWithMember(attendance: att, member: member));
      }

      state = AsyncValue.data(results);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  // Check-in a member (double check-in is prevented by SQLite unique key)
  Future<bool> checkInMember(int memberId, AttendanceSource source) async {
    final now = DateTime.now();
    final dateStr = DateFormatter.toCalendarDay(now);

    // Enforce check in uniqueness before executing insert
    final checkQuery = _db.select(_db.attendance)
      ..where((t) => t.memberId.equals(memberId) & t.attendanceDate.equals(dateStr));
    final existing = await checkQuery.getSingleOrNull();

    if (existing != null) {
      // Member already checked in today
      return false;
    }

    final companion = AttendanceCompanion.insert(
      memberId: memberId,
      attendanceDate: dateStr,
      checkInTime: now,
      source: source,
    );

    final id = await _db.into(_db.attendance).insert(companion);

    // Log Activity
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(memberId))).getSingle();
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Attendance Check-in',
        details: Value('Checked in ${member.fullName} via ${source.label}'),
        entityType: const Value('Attendance'),
        entityId: Value(id),
      ),
    );

    // Refresh dependencies
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(memberId));
    fetchAttendanceForDate(now);

    return true;
  }

  // Check-out a checked-in member
  Future<void> checkOutMember(int attendanceId) async {
    final now = DateTime.now();
    
    // Fetch check-in record
    final attQuery = _db.select(_db.attendance)..where((t) => t.id.equals(attendanceId));
    final record = await attQuery.getSingle();

    final duration = now.difference(record.checkInTime).inMinutes;

    await (_db.update(_db.attendance)..where((t) => t.id.equals(attendanceId))).write(
      AttendanceCompanion(
        checkOutTime: Value(now),
        durationInMinutes: Value(duration),
      ),
    );

    // Log Activity
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(record.memberId))).getSingle();
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Attendance Check-out',
        details: Value('Checked out ${member.fullName}. Duration: $duration minutes.'),
        entityType: const Value('Attendance'),
        entityId: Value(attendanceId),
      ),
    );

    // Refresh
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(record.memberId));
    fetchAttendanceForDate(record.checkInTime);
  }
}

// Global attendance provider
final attendanceProvider = StateNotifierProvider<AttendanceNotifier, AsyncValue<List<AttendanceWithMember>>>((ref) {
  final db = ref.watch(databaseProvider);
  return AttendanceNotifier(db, ref);
});
