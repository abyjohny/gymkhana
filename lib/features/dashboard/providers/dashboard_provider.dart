import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';

class DashboardState {
  final int activeMembersCount;
  final double activeMembersTrend; // % change compared to last month
  final int todayRevenueCents;
  final double todayRevenueTrend; // % change compared to yesterday
  final int monthlyRevenueCents;
  final double todayAttendanceCount;
  final int expiringMembershipsCount;
  final int pendingPaymentsCents;
  final int newMembersThisMonthCount;

  DashboardState({
    this.activeMembersCount = 0,
    this.activeMembersTrend = 0.0,
    this.todayRevenueCents = 0,
    this.todayRevenueTrend = 0.0,
    this.monthlyRevenueCents = 0,
    this.todayAttendanceCount = 0,
    this.expiringMembershipsCount = 0,
    this.pendingPaymentsCents = 0,
    this.newMembersThisMonthCount = 0,
  });
}

class DashboardNotifier extends StateNotifier<AsyncValue<DashboardState>> {
  final AppDatabase _db;

  DashboardNotifier(this._db) : super(const AsyncValue.loading()) {
    loadDashboardMetrics();
  }

  Future<void> loadDashboardMetrics() async {
    state = const AsyncValue.loading();
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      
      final currentMonthStart = DateTime(now.year, now.month, 1);
      final prevMonthStart = DateTime(now.year, now.month - 1, 1);
      final prevMonthEnd = currentMonthStart.subtract(const Duration(seconds: 1));

      final activeMembershipsQuery = _db.select(_db.memberships)
        ..where((t) => t.deletedAt.isNull() & t.startDate.isSmallerOrEqualValue(today) & t.endDate.isBiggerOrEqualValue(today));
      final activeMemberships = await activeMembershipsQuery.get();
      
      // Filter out currently frozen memberships
      int activeCount = 0;
      for (final ms in activeMemberships) {
        final freezeQuery = _db.select(_db.membershipFreezes)
          ..where((t) => t.membershipId.equals(ms.id) & t.freezeEndDate.isNull());
        final ongoingFreeze = await freezeQuery.getSingleOrNull();
        if (ongoingFreeze == null) {
          activeCount++;
        }
      }

      // Historical Active Memberships for comparison (last month)
      final prevActiveQuery = _db.select(_db.memberships)
        ..where((t) => t.deletedAt.isNull() & t.startDate.isSmallerOrEqualValue(prevMonthEnd) & t.endDate.isBiggerOrEqualValue(prevMonthStart));
      final prevActive = await prevActiveQuery.get();
      final double activeTrend = prevActive.isEmpty 
          ? 0.0 
          : (((activeCount - prevActive.length) / prevActive.length) * 100);

      // 2. Revenue calculations
      final paymentsQuery = _db.select(_db.transactions)
        ..where((t) => t.deletedAt.isNull() & t.transactionType.equalsValue(TransactionType.payment));
      final allPayments = await paymentsQuery.get();

      int todayRevenue = 0;
      int yesterdayRevenue = 0;
      int monthlyRevenue = 0;

      for (final pay in allPayments) {
        final txDate = pay.transactionDate;
        final txDay = DateTime(txDate.year, txDate.month, txDate.day);
        
        if (txDay.isAtSameMomentAs(today)) {
          todayRevenue += pay.amount;
        } else if (txDay.isAtSameMomentAs(yesterday)) {
          yesterdayRevenue += pay.amount;
        }

        if (txDate.isAfter(currentMonthStart) || txDate.isAtSameMomentAs(currentMonthStart)) {
          monthlyRevenue += pay.amount;
        }
      }

      final double todayRevenueTrend = yesterdayRevenue == 0 
          ? 0.0 
          : (((todayRevenue - yesterdayRevenue) / yesterdayRevenue) * 100);

      // 3. Today's Attendance
      final todayStr = DateFormatter.toCalendarDay(today);
      final attendanceQuery = _db.select(_db.attendance)
        ..where((t) => t.attendanceDate.equals(todayStr));
      final todayAttendance = await attendanceQuery.get();

      // 4. Expiring Memberships in next 7 days
      final sevenDaysLater = today.add(const Duration(days: 7));
      final expiringQuery = _db.select(_db.memberships)
        ..where((t) => t.deletedAt.isNull() & t.endDate.isBetweenValues(today, sevenDaysLater));
      final expiringCount = (await expiringQuery.get()).length;

      // 5. Total Pending Payments on active memberships
      int totalPending = 0;
      for (final ms in activeMemberships) {
        final msTransactionsQuery = _db.select(_db.transactions)
          ..where((t) => t.membershipId.equals(ms.id) & t.deletedAt.isNull());
        final msTransactions = await msTransactionsQuery.get();
        
        int paid = 0;
        for (final tx in msTransactions) {
          if (tx.transactionType == TransactionType.payment) {
            paid += tx.amount;
          } else if (tx.transactionType == TransactionType.refund) {
            paid -= tx.amount; // refunds reduce net payment amount
          }
        }
        final balance = ms.price - paid;
        if (balance > 0) {
          totalPending += balance;
        }
      }

      // 6. New Members Registered This Month
      final newMembersQuery = _db.select(_db.members)
        ..where((t) => t.deletedAt.isNull() & t.joiningDate.isBiggerOrEqualValue(currentMonthStart));
      final newMembers = await newMembersQuery.get();

      state = AsyncValue.data(DashboardState(
        activeMembersCount: activeCount,
        activeMembersTrend: activeTrend,
        todayRevenueCents: todayRevenue,
        todayRevenueTrend: todayRevenueTrend,
        monthlyRevenueCents: monthlyRevenue,
        todayAttendanceCount: todayAttendance.length.toDouble(),
        expiringMembershipsCount: expiringCount,
        pendingPaymentsCents: totalPending,
        newMembersThisMonthCount: newMembers.length,
      ));
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }
}

// Global Provider for the dashboard state
final dashboardProvider = StateNotifierProvider<DashboardNotifier, AsyncValue<DashboardState>>((ref) {
  final db = ref.watch(databaseProvider);
  return DashboardNotifier(db);
});
