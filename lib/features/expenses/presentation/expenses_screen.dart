import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/expenses/providers/expenses_provider.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  @override
  Widget build(BuildContext context) {
    final expensesState = ref.watch(expensesProvider);
    final settingsState = ref.watch(settingsProvider);
    final theme = Theme.of(context);

    final currency = settingsState.maybeWhen(
      data: (s) => s.currencySymbol,
      orElse: () => '₹',
    );
    final curPos = settingsState.maybeWhen(
      data: (s) => s.currencyPosition,
      orElse: () => 'before',
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Operating Expenses'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseDialog(context),
        label: const Text('Log Expense'),
        icon: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // 1. Balance Summary Card (Net Profit calculations)
          _buildProfitSummaryCard(context, currency, curPos),

          // 2. Expenses Logs Ledger list
          Expanded(
            child: expensesState.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
              data: (list) {
                if (list.isEmpty) {
                  return const PremiumEmptyState(
                    icon: Icons.account_balance_wallet,
                    title: 'No Expenses Logged',
                    description: 'No business operational expenses have been logged for this period yet.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80.0),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final item = list[index];
                    final expense = item.expense;
                    final cat = item.category;

                    // Resolve color hex string to Color object
                    Color catColor = theme.colorScheme.primary;
                    try {
                      catColor = Color(int.parse(cat.color.replaceAll('#', '0xFF')));
                    } catch (_) {}

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: catColor.withOpacity(0.1),
                          child: Icon(_getCategoryIcon(cat.icon), color: catColor, size: 20),
                        ),
                        title: Text(expense.description ?? cat.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${cat.name} • ${DateFormatter.format(expense.date)}'),
                        trailing: Text(
                          CurrencyFormatter.format(expense.amount, symbol: currency, position: curPos),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.red),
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

  // Calculate Net Profit: Total Revenue minus Total Expenses
  Widget _buildProfitSummaryCard(BuildContext context, String currency, String curPos) {
    final db = ref.read(databaseProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return FutureBuilder<Map<String, int>>(
      future: _calculateProfitTotals(db),
      builder: (context, snapshot) {
        final totals = snapshot.data ?? {'revenue': 0, 'expenses': 0};
        final revenue = totals['revenue']!;
        final expenses = totals['expenses']!;
        final profit = revenue - expenses;

        final profitColor = profit >= 0 ? Colors.green : Colors.red;

        return Card(
          margin: const EdgeInsets.all(16.0),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'NET PROFIT LEDGER',
                  style: TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      CurrencyFormatter.format(profit, symbol: currency, position: curPos),
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: profitColor),
                    ),
                    Icon(
                      profit >= 0 ? Icons.trending_up : Icons.trending_down,
                      color: profitColor,
                      size: 28,
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildBalanceSubItem('Total Income', CurrencyFormatter.format(revenue, symbol: currency, position: curPos), Colors.green),
                    _buildBalanceSubItem('Total Expenses', CurrencyFormatter.format(expenses, symbol: currency, position: curPos), Colors.red),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBalanceSubItem(String label, String val, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Future<Map<String, int>> _calculateProfitTotals(AppDatabase db) async {
    // 1. Calculate all payment collections
    final txs = await (db.select(db.transactions)
          ..where((t) => t.deletedAt.isNull() & t.transactionType.equals(TransactionType.payment.name)))
        .get();
    int totalRev = 0;
    for (final tx in txs) {
      totalRev += tx.amount;
    }

    // 2. Calculate all logged expenses
    final exps = await (db.select(db.expenses)..where((t) => t.deletedAt.isNull())).get();
    int totalExp = 0;
    for (final exp in exps) {
      totalExp += exp.amount;
    }

    return {'revenue': totalRev, 'expenses': totalExp};
  }

  // Dialog to post a new expense
  void _showAddExpenseDialog(BuildContext context) {
    final categoriesAsync = ref.read(expenseCategoriesProvider);
    ExpenseCategory? selectedCategory;
    final amountController = TextEditingController();
    final descriptionController = TextEditingController();
    DateTime expenseDate = DateTime.now();
    final dateDisplayController = TextEditingController(text: DateFormatter.format(DateTime.now()));

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Log Operating Expense'),
              content: categoriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Text('Error loading categories: $err'),
                data: (catList) {
                  if (catList.isEmpty) {
                    return const Text('Please create expense categories in Settings first.');
                  }
                  return SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<ExpenseCategory>(
                          value: selectedCategory,
                          decoration: const InputDecoration(labelText: 'Category *'),
                          items: catList.map((cat) {
                            return DropdownMenuItem(value: cat, child: Text(cat.name));
                          }).toList(),
                          onChanged: (val) => setState(() => selectedCategory = val),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: amountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Amount (INR) *', prefixIcon: Icon(Icons.monetization_on)),
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: expenseDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now().add(const Duration(days: 30)),
                            );
                            if (picked != null) {
                              setState(() {
                                expenseDate = picked;
                                dateDisplayController.text = DateFormatter.format(picked);
                              });
                            }
                          },
                          child: TextFormField(
                            controller: dateDisplayController,
                            enabled: false,
                            decoration: const InputDecoration(labelText: 'Expense Date', prefixIcon: Icon(Icons.date_range)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: descriptionController,
                          decoration: const InputDecoration(labelText: 'Description / Reference', prefixIcon: Icon(Icons.description)),
                        ),
                      ],
                    ),
                  );
                },
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: selectedCategory == null
                      ? null
                      : () async {
                          final amountCents = CurrencyFormatter.toCents(amountController.text);
                          await ref.read(expensesProvider.notifier).addExpense(
                                categoryId: selectedCategory!.id,
                                amountCents: amountCents,
                                date: expenseDate,
                                description: descriptionController.text,
                              );
                          Navigator.pop(context);
                          // Trigger reload of profit card
                          this.setState(() {});
                        },
                  child: const Text('Save Expense'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Maps icon names to Material IconData objects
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
