import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';

// Helper wrapper to combine Membership, Plan, and Member details for the ledger
class MembershipWithDetails {
  final Membership membership;
  final Plan plan;
  final Member member;
  final int totalPaidCents;
  final int balanceCents;

  MembershipWithDetails({
    required this.membership,
    required this.plan,
    required this.member,
    required this.totalPaidCents,
    required this.balanceCents,
  });
}

class MembershipsListNotifier extends StateNotifier<AsyncValue<List<MembershipWithDetails>>> {
  final AppDatabase _db;
  final Ref _ref;

  MembershipsListNotifier(this._db, this._ref) : super(const AsyncValue.loading()) {
    fetchActiveMemberships();
  }

  Future<void> fetchActiveMemberships() async {
    state = const AsyncValue.loading();
    try {
      final list = await (_db.select(_db.memberships)..where((t) => t.deletedAt.isNull())).get();
      final List<MembershipWithDetails> results = [];

      for (final ms in list) {
        final member = await (_db.select(_db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();
        final plan = await (_db.select(_db.plans)..where((t) => t.id.equals(ms.planId))).getSingle();

        // Calculate paid amount
        final txQuery = _db.select(_db.transactions)
          ..where((t) => t.membershipId.equals(ms.id) & t.deletedAt.isNull());
        final transactions = await txQuery.get();

        int paid = 0;
        for (final tx in transactions) {
          if (tx.transactionType == TransactionType.payment) {
            paid += tx.amount;
          } else if (tx.transactionType == TransactionType.refund) {
            paid -= tx.amount;
          }
        }

        final balance = ms.price - paid;

        results.add(MembershipWithDetails(
          membership: ms,
          plan: plan,
          member: member,
          totalPaidCents: paid,
          balanceCents: balance,
        ));
      }

      state = AsyncValue.data(results);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  // Register a new Membership (Subscribe member to a Plan)
  Future<int> registerMembership({
    required int memberId,
    required int planId,
    required DateTime startDate,
    required int priceCents,
    int? initialPaymentCents,
    required PaymentMethod paymentMethod,
    String? paymentNotes,
  }) async {
    // 1. Calculate base end date from plan duration
    final plan = await (_db.select(_db.plans)..where((t) => t.id.equals(planId))).getSingle();
    final endDate = DateTime(startDate.year, startDate.month + plan.durationInMonths, startDate.day);

    final membershipCompanion = MembershipsCompanion.insert(
      memberId: memberId,
      planId: planId,
      startDate: startDate,
      endDate: endDate,
      price: priceCents,
    );

    final membershipId = await _db.into(_db.memberships).insert(membershipCompanion);

    // 2. Record initial payment if present
    if (initialPaymentCents != null && initialPaymentCents > 0) {
      await _db.into(_db.transactions).insert(
        TransactionsCompanion.insert(
          membershipId: membershipId,
          transactionType: TransactionType.payment,
          amount: initialPaymentCents,
          transactionDate: startDate,
          paymentMethod: paymentMethod,
          notes: Value(paymentNotes ?? 'Initial registration payment'),
        ),
      );
    }

    // Log administrative action
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(memberId))).getSingle();
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Subscribe Member',
        details: Value('Subscribed ${member.fullName} to plan "${plan.name}"'),
        entityType: const Value('Membership'),
        entityId: Value(membershipId),
      ),
    );

    // Refresh dependencies
    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(memberId));
    fetchActiveMemberships();

    return membershipId;
  }

  // Log a transaction (Payment / Refund / Discount / Adjustment) against a membership
  Future<int> recordTransaction({
    required int membershipId,
    required TransactionType type,
    required int amountCents,
    required PaymentMethod method,
    required DateTime date,
    String? notes,
  }) async {
    final companion = TransactionsCompanion.insert(
      membershipId: membershipId,
      transactionType: type,
      amount: amountCents,
      transactionDate: date,
      paymentMethod: method,
      notes: Value(notes),
    );

    final txId = await _db.into(_db.transactions).insert(companion);

    // Fetch details for logging
    final ms = await (_db.select(_db.memberships)..where((t) => t.id.equals(membershipId))).getSingle();
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();

    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Record Transaction',
        details: Value('Recorded ${type.label} of $amountCents for ${member.fullName}'),
        entityType: const Value('Transaction'),
        entityId: Value(txId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(ms.memberId));
    fetchActiveMemberships();

    return txId;
  }

  // Freeze/Pause an active membership
  Future<void> freezeMembership({
    required int membershipId,
    required DateTime freezeStartDate,
    String? reason,
  }) async {
    final freezeCompanion = MembershipFreezesCompanion.insert(
      membershipId: membershipId,
      freezeStartDate: freezeStartDate,
      reason: Value(reason),
    );

    await _db.into(_db.membershipFreezes).insert(freezeCompanion);

    // Log Activity
    final ms = await (_db.select(_db.memberships)..where((t) => t.id.equals(membershipId))).getSingle();
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();
    
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Freeze Membership',
        details: Value('Suspended membership of ${member.fullName} starting ${freezeStartDate.toString().substring(0, 10)}'),
        entityType: const Value('Membership'),
        entityId: Value(membershipId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(ms.memberId));
    fetchActiveMemberships();
  }

  // Resume/Unfreeze a membership (extends the end date by total frozen days)
  Future<void> resumeMembership({
    required int membershipId,
    required DateTime resumeDate,
  }) async {
    // Find active freeze (where freezeEndDate is null)
    final freezeQuery = _db.select(_db.membershipFreezes)
      ..where((t) => t.membershipId.equals(membershipId) & t.freezeEndDate.isNull());
    final activeFreeze = await freezeQuery.getSingleOrNull();

    if (activeFreeze == null) return;

    final freezeDays = resumeDate.difference(activeFreeze.freezeStartDate).inDays;

    // 1. Update freeze record
    await (_db.update(_db.membershipFreezes)..where((t) => t.id.equals(activeFreeze.id))).write(
      MembershipFreezesCompanion(
        freezeEndDate: Value(resumeDate),
        updatedAt: Value(DateTime.now()),
      ),
    );

    // 2. Extend membership endDate by the freeze duration
    final ms = await (_db.select(_db.memberships)..where((t) => t.id.equals(membershipId))).getSingle();
    final newEndDate = ms.endDate.add(Duration(days: freezeDays));

    await (_db.update(_db.memberships)..where((t) => t.id.equals(membershipId))).write(
      MembershipsCompanion(
        endDate: Value(newEndDate),
        updatedAt: Value(DateTime.now()),
      ),
    );

    // Log Activity
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Resume Membership',
        details: Value('Resumed membership of ${member.fullName}. Expiry extended by $freezeDays days to ${newEndDate.toString().substring(0, 10)}.'),
        entityType: const Value('Membership'),
        entityId: Value(membershipId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(ms.memberId));
    fetchActiveMemberships();
  }

  // Soft Delete a Membership
  Future<void> softDeleteMembership(int membershipId) async {
    final ms = await (_db.select(_db.memberships)..where((t) => t.id.equals(membershipId))).getSingle();
    final member = await (_db.select(_db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();

    await (_db.update(_db.memberships)..where((t) => t.id.equals(membershipId))).write(
      MembershipsCompanion(
        deletedAt: Value(DateTime.now()),
      ),
    );

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Delete Membership',
        details: Value('Moved membership of ${member.fullName} to Recycle Bin'),
        entityType: const Value('Membership'),
        entityId: Value(membershipId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(memberDetailsProvider(ms.memberId));
    fetchActiveMemberships();
  }
}

// Global memberships provider
final membershipsListProvider = StateNotifierProvider<MembershipsListNotifier, AsyncValue<List<MembershipWithDetails>>>((ref) {
  final db = ref.watch(databaseProvider);
  return MembershipsListNotifier(db, ref);
});
