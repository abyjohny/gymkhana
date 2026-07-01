import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';
import 'package:gymkhana/features/payments/providers/payments_provider.dart';
import 'package:gymkhana/features/expenses/providers/expenses_provider.dart';
import 'package:gymkhana/features/plans/providers/plans_provider.dart';

class SettingsNotifier extends StateNotifier<AsyncValue<OrganizationProfileData>> {
  final AppDatabase _db;
  final Ref _ref;

  SettingsNotifier(this._db, this._ref) : super(const AsyncValue.loading()) {
    loadSettings();
  }

  Future<void> loadSettings() async {
    state = const AsyncValue.loading();
    try {
      final config = await _db.select(_db.organizationProfile).getSingle();
      state = AsyncValue.data(config);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  // Update profile configurations
  Future<void> updateProfile({
    required String name,
    String? logoName,
    String? phone,
    String? address,
    required String currencySymbol,
    required AppThemeMode themeMode,
    required String timeZone,
    required String dateFormat,
    required String currencyPosition,
  }) async {
    final companion = OrganizationProfileCompanion(
      name: Value(name),
      logoName: Value(logoName),
      phone: Value(phone),
      address: Value(address),
      currencySymbol: Value(currencySymbol),
      themeMode: Value(themeMode),
      timeZone: Value(timeZone),
      dateFormat: Value(dateFormat),
      currencyPosition: Value(currencyPosition),
    );

    // OrganizationProfile table uses id = 1 as its single primary row
    await (_db.update(_db.organizationProfile)..where((t) => t.id.equals(1))).write(companion);

    // Log administrative action
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Update Settings',
        details: const Value('Updated organization settings profile configurations'),
      ),
    );

    loadSettings();
  }
}

// Global settings provider
final settingsProvider = StateNotifierProvider<SettingsNotifier, AsyncValue<OrganizationProfileData>>((ref) {
  final db = ref.watch(databaseProvider);
  return SettingsNotifier(db, ref);
});

// Helper model to aggregate items currently sitting in the Recycle Bin
class RecycleBinContents {
  final List<Member> members;
  final List<Plan> plans;
  final List<Membership> memberships;
  final List<Transaction> transactions;
  final List<Expense> expenses;

  RecycleBinContents({
    required this.members,
    required this.plans,
    required this.memberships,
    required this.transactions,
    required this.expenses,
  });

  bool get isEmpty =>
      members.isEmpty && plans.isEmpty && memberships.isEmpty && transactions.isEmpty && expenses.isEmpty;
}

// Future provider that lists soft-deleted objects from database
final recycleBinProvider = FutureProvider<RecycleBinContents>((ref) async {
  final db = ref.watch(databaseProvider);

  final members = await (db.select(db.members)..where((t) => t.deletedAt.isNotNull())).get();
  final plans = await (db.select(db.plans)..where((t) => t.deletedAt.isNotNull())).get();
  final memberships = await (db.select(db.memberships)..where((t) => t.deletedAt.isNotNull())).get();
  final transactions = await (db.select(db.transactions)..where((t) => t.deletedAt.isNotNull())).get();
  final expenses = await (db.select(db.expenses)..where((t) => t.deletedAt.isNotNull())).get();

  return RecycleBinContents(
    members: members,
    plans: plans,
    memberships: memberships,
    transactions: transactions,
    expenses: expenses,
  );
});

// Class providing restoration or permanent purge actions
class RecycleBinService {
  final AppDatabase _db;
  final Ref _ref;

  RecycleBinService(this._db, this._ref);

  // Restore a soft-deleted record
  Future<void> restoreEntity(String type, int id) async {
    final now = DateTime.now();

    if (type == 'Member') {
      await (_db.update(_db.members)..where((t) => t.id.equals(id))).write(const MembersCompanion(deletedAt: Value(null)));
      _ref.invalidate(membersProvider);
    } else if (type == 'Plan') {
      await (_db.update(_db.plans)..where((t) => t.id.equals(id))).write(const PlansCompanion(deletedAt: Value(null)));
      _ref.invalidate(plansProvider);
    } else if (type == 'Membership') {
      await (_db.update(_db.memberships)..where((t) => t.id.equals(id))).write(const MembershipsCompanion(deletedAt: Value(null)));
      _ref.invalidate(membershipsListProvider);
    } else if (type == 'Transaction') {
      await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(const TransactionsCompanion(deletedAt: Value(null)));
      _ref.invalidate(membershipsListProvider);
    } else if (type == 'Expense') {
      await (_db.update(_db.expenses)..where((t) => t.id.equals(id))).write(const ExpensesCompanion(deletedAt: Value(null)));
      _ref.invalidate(expensesProvider);
    }

    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Restore Record',
        details: Value('Restored deleted $type (ID: $id) from Recycle Bin'),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(recycleBinProvider);
  }

  // Permanently delete a record (cascade triggers where needed)
  Future<void> permanentlyDeleteEntity(String type, int id) async {
    if (type == 'Member') {
      // Fetch member to garbage collect their profile photo
      final member = await (_db.select(_db.members)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (member != null && member.photoName != null) {
        await FolderManager.instance.deletePhoto(member.photoName);
      }

      // Hard delete from database
      await (_db.delete(_db.members)..where((t) => t.id.equals(id))).go();
      _ref.invalidate(membersProvider);
    } else if (type == 'Plan') {
      await (_db.delete(_db.plans)..where((t) => t.id.equals(id))).go();
      _ref.invalidate(plansProvider);
    } else if (type == 'Membership') {
      await (_db.delete(_db.memberships)..where((t) => t.id.equals(id))).go();
      _ref.invalidate(membershipsListProvider);
    } else if (type == 'Transaction') {
      await (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
      _ref.invalidate(membershipsListProvider);
    } else if (type == 'Expense') {
      await (_db.delete(_db.expenses)..where((t) => t.id.equals(id))).go();
      _ref.invalidate(expensesProvider);
    }

    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Hard Delete Record',
        details: Value('Permanently deleted $type (ID: $id) from disk'),
      ),
    );

    _ref.invalidate(dashboardProvider);
    _ref.invalidate(recycleBinProvider);
  }
}

// Global recycle bin service provider
final recycleBinServiceProvider = Provider<RecycleBinService>((ref) {
  final db = ref.watch(databaseProvider);
  return RecycleBinService(db, ref);
});
