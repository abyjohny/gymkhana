import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class RecycleBinScreen extends ConsumerWidget {
  const RecycleBinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recycleBinState = ref.watch(recycleBinProvider);
    final service = ref.read(recycleBinServiceProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recycle Bin'),
      ),
      body: recycleBinState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (contents) {
          if (contents.isEmpty) {
            return const PremiumEmptyState(
              icon: Icons.delete_sweep_outlined,
              title: 'Recycle Bin is Empty',
              description: 'Soft-deleted members, plans, payments, and expenses will appear here, ready to be recovered or permanently purged.',
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              if (contents.members.isNotEmpty) ...[
                _buildSectionHeader(theme, 'Members'),
                ...contents.members.map((member) => _buildBinRow(
                      context,
                      title: member.fullName,
                      subtitle: 'ID: ${member.membershipId} • Phone: ${member.phone}',
                      type: 'Member',
                      id: member.id,
                      service: service,
                    )),
                const SizedBox(height: 16),
              ],
              if (contents.plans.isNotEmpty) ...[
                _buildSectionHeader(theme, 'Membership Plans'),
                ...contents.plans.map((plan) => _buildBinRow(
                      context,
                      title: plan.name,
                      subtitle: 'Duration: ${plan.durationInMonths} months • Cost: ${CurrencyFormatter.format(plan.price)}',
                      type: 'Plan',
                      id: plan.id,
                      service: service,
                    )),
                const SizedBox(height: 16),
              ],
              if (contents.memberships.isNotEmpty) ...[
                _buildSectionHeader(theme, 'Subscribed Memberships'),
                ...contents.memberships.map((ms) => _buildBinRow(
                      context,
                      title: 'Membership ID: ${ms.id}',
                      subtitle: 'Duration: ${DateFormatter.format(ms.startDate)} to ${DateFormatter.format(ms.endDate)}',
                      type: 'Membership',
                      id: ms.id,
                      service: service,
                    )),
                const SizedBox(height: 16),
              ],
              if (contents.transactions.isNotEmpty) ...[
                _buildSectionHeader(theme, ' Ledger Transactions'),
                ...contents.transactions.map((tx) => _buildBinRow(
                      context,
                      title: '${tx.transactionType.label} - ${tx.paymentMethod.label}',
                      subtitle: 'Amount: ${CurrencyFormatter.format(tx.amount)} • Date: ${DateFormatter.format(tx.transactionDate)}',
                      type: 'Transaction',
                      id: tx.id,
                      service: service,
                    )),
                const SizedBox(height: 16),
              ],
              if (contents.expenses.isNotEmpty) ...[
                _buildSectionHeader(theme, 'Operating Expenses'),
                ...contents.expenses.map((exp) => _buildBinRow(
                      context,
                      title: exp.description ?? 'Expense Log',
                      subtitle: 'Amount: ${CurrencyFormatter.format(exp.amount)} • Date: ${DateFormatter.format(exp.date)}',
                      type: 'Expense',
                      id: exp.id,
                      service: service,
                    )),
                const SizedBox(height: 16),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.primary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildBinRow(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String type,
    required int id,
    required RecycleBinService service,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4.0),
      child: ListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Restore button
            IconButton(
              icon: const Icon(Icons.restore, color: Colors.green),
              tooltip: 'Restore',
              onPressed: () => service.restoreEntity(type, id),
            ),
            // Permanent Purge button
            IconButton(
              icon: const Icon(Icons.delete_forever, color: Colors.red),
              tooltip: 'Purge Forever',
              onPressed: () => _confirmPermanentPurge(context, type, id, service),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmPermanentPurge(
    BuildContext context,
    String type,
    int id,
    RecycleBinService service,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Permanently?'),
        content: const Text(
          'WARNING: This operation is irreversible and will remove all record logs from disk permanently. Continue?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              service.permanentlyDeleteEntity(type, id);
              Navigator.pop(context);
            },
            child: const Text('Delete Forever', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
