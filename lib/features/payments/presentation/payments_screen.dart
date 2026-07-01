import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/report_engine.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/payments/providers/payments_provider.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final membershipsState = ref.watch(membershipsListProvider);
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
        title: const Text('Payments Ledger'),
      ),
      body: Column(
        children: [
          // 1. Dues Summary Card
          membershipsState.maybeWhen(
            data: (list) {
              int totalDues = 0;
              for (final item in list) {
                if (item.balanceCents > 0) {
                  totalDues += item.balanceCents;
                }
              }
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.all(16.0),
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [theme.colorScheme.primary, theme.colorScheme.primary.withOpacity(0.8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL OUTSTANDING DUES',
                      style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      CurrencyFormatter.format(totalDues, symbol: currency, position: curPos),
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Outstanding collections across active subscriptions',
                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11),
                    ),
                  ],
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // 2. Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 12.0),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: const InputDecoration(
                hintText: 'Search by member name, ID...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),

          // 3. Subscriptions list
          Expanded(
            child: membershipsState.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
              data: (list) {
                // Apply search filter
                final filtered = list.where((item) {
                  final name = item.member.fullName.toLowerCase();
                  final memberId = item.member.membershipId.toLowerCase();
                  final q = _searchQuery.toLowerCase();
                  return name.contains(q) || memberId.contains(q);
                }).toList();

                if (filtered.isEmpty) {
                  return const PremiumEmptyState(
                    icon: Icons.receipt_long,
                    title: 'No Invoices Found',
                    description: 'No active subscriptions or payments match your search criteria.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24.0),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final hasBalance = item.balanceCents > 0;
                    final balanceColor = hasBalance ? Colors.orange.shade700 : Colors.green;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.member.fullName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${item.member.membershipId} • ${item.plan.name}',
                                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: balanceColor.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    hasBalance ? 'Pending Balance' : 'Fully Paid',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: balanceColor),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildBillItem('Total Cost', CurrencyFormatter.format(item.membership.price, symbol: currency, position: curPos)),
                                _buildBillItem('Paid', CurrencyFormatter.format(item.totalPaidCents, symbol: currency, position: curPos)),
                                _buildBillItem(
                                  'Balance',
                                  CurrencyFormatter.format(item.balanceCents, symbol: currency, position: curPos),
                                  highlightColor: hasBalance ? Colors.orange.shade700 : Colors.green,
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Expiry: ${DateFormatter.format(item.membership.endDate)}',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500),
                                ),
                                Row(
                                  children: [
                                    TextButton(
                                      onPressed: () => _showQuickRecordPayment(context, item),
                                      child: const Text('Collect Payment', style: TextStyle(fontSize: 12)),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(Icons.share, size: 20),
                                      tooltip: 'Share Receipt',
                                      onPressed: () => _printPdfInvoice(context, item, currency, curPos),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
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

  Widget _buildBillItem(String label, String val, {Color? highlightColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(
          val,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: highlightColor,
          ),
        ),
      ],
    );
  }

  // Dialog to record partial payments
  void _showQuickRecordPayment(BuildContext context, MembershipWithDetails item) {
    final amountController = TextEditingController(text: (item.balanceCents / 100.0).toStringAsFixed(2));
    PaymentMethod method = PaymentMethod.cash;
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Record Payment'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Outstanding Balance: ${CurrencyFormatter.format(item.balanceCents)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount Paid (INR)', prefixIcon: Icon(Icons.monetization_on)),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<PaymentMethod>(
                      value: method,
                      decoration: const InputDecoration(labelText: 'Payment Method'),
                      items: PaymentMethod.values.where((m) => m != PaymentMethod.none).map((m) {
                        return DropdownMenuItem(value: m, child: Text(m.label));
                      }).toList(),
                      onChanged: (val) => setState(() => method = val!),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: notesController,
                      decoration: const InputDecoration(labelText: 'Transaction Notes'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: () async {
                    final cents = CurrencyFormatter.toCents(amountController.text);
                    await ref.read(membershipsListProvider.notifier).recordTransaction(
                          membershipId: item.membership.id,
                          type: TransactionType.payment,
                          amountCents: cents,
                          method: method,
                          date: DateTime.now(),
                          notes: notesController.text,
                        );
                    Navigator.pop(context);
                  },
                  child: const Text('Post Payment'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Print/Share PDF Receipt using reporting PDF libraries
  void _printPdfInvoice(
    BuildContext context,
    MembershipWithDetails item,
    String currency,
    String curPos,
  ) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Compiling receipt layout...')),
    );

    // Fetch all transactions registered on this membership
    final db = ref.read(databaseProvider);
    final txs = await (db.select(db.transactions)
          ..where((t) => t.membershipId.equals(item.membership.id) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.transactionDate)]))
        .get();

    final List<List<String>> invoiceRows = txs.map((t) {
      return [
        DateFormatter.format(t.transactionDate),
        t.transactionType.label,
        t.paymentMethod.label,
        CurrencyFormatter.format(t.amount, symbol: currency, position: curPos),
      ];
    }).toList();

    // Prepare abstract ReportData
    final receiptData = ReportData(
      title: 'RECEIPT INVOICE',
      headers: ['Date', 'Type', 'Method', 'Amount'],
      rows: invoiceRows,
      summaryKpis: {
        'Member Name': item.member.fullName,
        'Member ID': item.member.membershipId,
        'Active Plan': item.plan.name,
        'Total Cost': CurrencyFormatter.format(item.membership.price, symbol: currency, position: curPos),
        'Total Paid': CurrencyFormatter.format(item.totalPaidCents, symbol: currency, position: curPos),
        'Remaining Balance': CurrencyFormatter.format(item.balanceCents, symbol: currency, position: curPos),
      },
    );

    await PdfReportExporter.printReport(receiptData);
  }
}
