import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';

class PlansNotifier extends StateNotifier<AsyncValue<List<Plan>>> {
  final AppDatabase _db;

  PlansNotifier(this._db) : super(const AsyncValue.loading()) {
    fetchPlans();
  }

  Future<void> fetchPlans() async {
    state = const AsyncValue.loading();
    try {
      final query = _db.select(_db.plans)..where((t) => t.deletedAt.isNull());
      final plansList = await query.get();
      state = AsyncValue.data(plansList);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  Future<void> addPlan({
    required String name,
    required int durationInMonths,
    required int priceCents,
    required int joiningFeeCents,
    String? description,
  }) async {
    final companion = PlansCompanion.insert(
      name: name,
      durationInMonths: durationInMonths,
      price: priceCents,
      joiningFee: Value(joiningFeeCents),
      description: Value(description),
    );

    final id = await _db.into(_db.plans).insert(companion);

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Add Plan',
        details: Value('Created plan "$name" ($durationInMonths months)'),
        entityType: const Value('Plan'),
        entityId: Value(id),
      ),
    );

    fetchPlans();
  }

  Future<void> updatePlan({
    required int planId,
    required String name,
    required int durationInMonths,
    required int priceCents,
    required int joiningFeeCents,
    String? description,
  }) async {
    final companion = PlansCompanion(
      name: Value(name),
      durationInMonths: Value(durationInMonths),
      price: Value(priceCents),
      joiningFee: Value(joiningFeeCents),
      description: Value(description),
      updatedAt: Value(DateTime.now()),
    );

    await (_db.update(_db.plans)..where((t) => t.id.equals(planId))).write(companion);

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Update Plan',
        details: Value('Updated details for plan "$name"'),
        entityType: const Value('Plan'),
        entityId: Value(planId),
      ),
    );

    fetchPlans();
  }

  Future<void> softDeletePlan(int planId) async {
    final plan = await (_db.select(_db.plans)..where((t) => t.id.equals(planId))).getSingle();

    await (_db.update(_db.plans)..where((t) => t.id.equals(planId))).write(
      PlansCompanion(
        deletedAt: Value(DateTime.now()),
      ),
    );

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Delete Plan',
        details: Value('Moved plan "${plan.name}" to Recycle Bin'),
        entityType: const Value('Plan'),
        entityId: Value(planId),
      ),
    );

    fetchPlans();
  }
}

// Global plans provider
final plansProvider = StateNotifierProvider<PlansNotifier, AsyncValue<List<Plan>>>((ref) {
  final db = ref.watch(databaseProvider);
  return PlansNotifier(db);
});
