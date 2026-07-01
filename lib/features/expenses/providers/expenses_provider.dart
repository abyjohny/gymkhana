import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';

// Wrapper to represent an Expense along with its Category configuration
class ExpenseWithCategory {
  final Expense expense;
  final ExpenseCategory category;

  ExpenseWithCategory({required this.expense, required this.category});
}

class ExpensesNotifier extends StateNotifier<AsyncValue<List<ExpenseWithCategory>>> {
  final AppDatabase _db;
  final Ref _ref;

  ExpensesNotifier(this._db, this._ref) : super(const AsyncValue.loading()) {
    fetchExpenses();
  }

  Future<void> fetchExpenses() async {
    state = const AsyncValue.loading();
    try {
      final query = _db.select(_db.expenses)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]);

      final expensesList = await query.get();
      final List<ExpenseWithCategory> results = [];

      for (final exp in expensesList) {
        final category = await (_db.select(_db.expenseCategories)..where((t) => t.id.equals(exp.categoryId))).getSingle();
        results.add(ExpenseWithCategory(expense: exp, category: category));
      }

      state = AsyncValue.data(results);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  // Create an operating expense entry
  Future<int> addExpense({
    required int categoryId,
    required int amountCents,
    required DateTime date,
    String? description,
  }) async {
    final companion = ExpensesCompanion.insert(
      categoryId: categoryId,
      amount: amountCents,
      date: date,
      description: Value(description),
    );

    final id = await _db.into(_db.expenses).insert(companion);

    // Fetch details for logging
    final category = await (_db.select(_db.expenseCategories)..where((t) => t.id.equals(categoryId))).getSingle();

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Add Expense',
        details: Value('Logged expense: $amountCents under category "${category.name}"'),
        entityType: const Value('Expense'),
        entityId: Value(id),
      ),
    );

    _ref.invalidate(dashboardProvider);
    fetchExpenses();

    return id;
  }

  // Create a new custom expense category
  Future<int> addExpenseCategory({
    required String name,
    required String icon,
    required String colorHex,
  }) async {
    final companion = ExpenseCategoriesCompanion.insert(
      name: name,
      icon: icon,
      color: colorHex,
    );

    final id = await _db.into(_db.expenseCategories).insert(companion);

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Add Expense Category',
        details: Value('Created custom expense category "$name"'),
        entityType: const Value('ExpenseCategory'),
        entityId: Value(id),
      ),
    );

    _ref.invalidate(expenseCategoriesProvider);
    return id;
  }

  // Soft delete an expense entry
  Future<void> softDeleteExpense(int expenseId) async {
    final exp = await (_db.select(_db.expenses)..where((t) => t.id.equals(expenseId))).getSingle();
    final category = await (_db.select(_db.expenseCategories)..where((t) => t.id.equals(exp.categoryId))).getSingle();

    await (_db.update(_db.expenses)..where((t) => t.id.equals(expenseId))).write(
      ExpensesCompanion(
        deletedAt: Value(DateTime.now()),
      ),
    );

    // Log Activity
    await _db.into(_db.activityLogs).insert(
      ActivityLogsCompanion.insert(
        action: 'Delete Expense',
        details: Value('Moved expense of ${exp.amount} (Category: "${category.name}") to Recycle Bin'),
        entityType: const Value('Expense'),
        entityId: Value(expenseId),
      ),
    );

    _ref.invalidate(dashboardProvider);
    fetchExpenses();
  }
}

// Global expenses provider
final expensesProvider = StateNotifierProvider<ExpensesNotifier, AsyncValue<List<ExpenseWithCategory>>>((ref) {
  final db = ref.watch(databaseProvider);
  return ExpensesNotifier(db, ref);
});

// Separate provider to list active expense categories
final expenseCategoriesProvider = FutureProvider<List<ExpenseCategory>>((ref) async {
  final db = ref.watch(databaseProvider);
  return (db.select(db.expenseCategories)..where((t) => t.deletedAt.isNull())).get();
});
