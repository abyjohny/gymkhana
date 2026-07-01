import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/features/dashboard/providers/dashboard_provider.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardState = ref.watch(dashboardProvider);
    final settingsState = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('GymFlow'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => _showNotificationCenter(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.point_of_sale),
            tooltip: 'Day Closing Summary',
            onPressed: () => _showDayClosingSummary(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(dashboardProvider.notifier).loadDashboardMetrics();
        },
        child: dashboardState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: Text('Error loading metrics: $err')),
          data: (data) {
            final currency = settingsState.maybeWhen(
              data: (s) => s.currencySymbol,
              orElse: () => '₹',
            );
            final curPosition = settingsState.maybeWhen(
              data: (s) => s.currencyPosition,
              orElse: () => 'before',
            );

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              children: [
                // Welcome Banner
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Operational Overview',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormatter.format(DateTime.now(), pattern: 'EEEE, d MMMM yyyy'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Metrics Grid (2 columns)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 1.45,
                    children: [
                      _buildMetricCard(
                        context,
                        title: 'Active Members',
                        value: data.activeMembersCount.toString(),
                        trend: data.activeMembersTrend,
                        icon: Icons.people,
                        color: theme.colorScheme.primary,
                      ),
                      _buildMetricCard(
                        context,
                        title: "Today's Collection",
                        value: CurrencyFormatter.format(data.todayRevenueCents, symbol: currency, position: curPosition),
                        trend: data.todayRevenueTrend,
                        icon: Icons.currency_rupee,
                        color: Colors.green,
                      ),
                      _buildMetricCard(
                        context,
                        title: 'Monthly Collection',
                        value: CurrencyFormatter.format(data.monthlyRevenueCents, symbol: currency, position: curPosition),
                        trend: 0, // monthly baseline
                        icon: Icons.trending_up,
                        color: Colors.indigo,
                      ),
                      _buildMetricCard(
                        context,
                        title: 'Pending Dues',
                        value: CurrencyFormatter.format(data.pendingPaymentsCents, symbol: currency, position: curPosition),
                        trend: 0,
                        icon: Icons.hourglass_empty,
                        color: Colors.amber.shade700,
                      ),
                      _buildMetricCard(
                        context,
                        title: "Today's Attendance",
                        value: '${data.todayAttendanceCount.toInt()} checked-in',
                        trend: 0,
                        icon: Icons.check_circle,
                        color: Colors.teal,
                      ),
                      _buildMetricCard(
                        context,
                        title: 'Expiring (7 Days)',
                        value: '${data.expiringMembershipsCount} memberships',
                        trend: 0,
                        icon: Icons.warning_amber,
                        color: Colors.redAccent,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Quick Actions Panel
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Text(
                    'Quick Actions',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 12),
                _buildQuickActionsRow(context),
                const SizedBox(height: 24),

                // Recent Activity Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Operational Logs',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      TextButton(
                        onPressed: () => _showAuditLogs(context, ref),
                        child: const Text('View All'),
                      ),
                    ],
                  ),
                ),
                _buildRecentActivitiesList(context, ref),
              ],
            );
          },
        ),
      ),
    );
  }

  // Helper widget to construct KPI Summary card
  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required String value,
    required double trend,
    required IconData icon,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.0,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.blueGrey.shade300 : Colors.blueGrey.shade600,
                    ),
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              value,
              style: const TextStyle(
                fontSize: 18.0,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4.0),
            if (trend != 0)
              Row(
                children: [
                  Icon(
                    trend > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                    color: trend > 0 ? Colors.green : Colors.red,
                    size: 14,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${trend.abs().toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: trend > 0 ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'vs baseline',
                    style: TextStyle(
                      color: isDark ? Colors.blueGrey.shade600 : Colors.blueGrey.shade300,
                      fontSize: 10,
                    ),
                  ),
                ],
              )
            else
              Text(
                'Static state',
                style: TextStyle(
                  color: isDark ? Colors.blueGrey.shade700 : Colors.blueGrey.shade400,
                  fontSize: 10,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Quick Action Buttons layout
  Widget _buildQuickActionsRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildActionItem(
            context,
            icon: Icons.person_add,
            label: 'Add Member',
            color: Colors.blue,
            onTap: () => context.push('/members/add'),
          ),
          _buildActionItem(
            context,
            icon: Icons.payment,
            label: 'Record Pay',
            color: Colors.green,
            onTap: () => context.push('/payments'),
          ),
          _buildActionItem(
            context,
            icon: Icons.fact_check,
            label: 'Check In',
            color: Colors.teal,
            onTap: () => context.push('/attendance'),
          ),
          _buildActionItem(
            context,
            icon: Icons.settings,
            label: 'Settings',
            color: Colors.blueGrey,
            onTap: () => context.push('/settings'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.0),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.21,
        padding: const EdgeInsets.symmetric(vertical: 12.0),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16.0),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // List recent audit activities from SQLite database
  Widget _buildRecentActivitiesList(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return FutureBuilder<List<ActivityLog>>(
      future: (db.select(db.activityLogs)
            ..orderBy([(t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)])
            ..limit(4))
          .get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: Padding(padding: EdgeInsets.all(16.0), child: CircularProgressIndicator()));
        }

        final logs = snapshot.data!;
        if (logs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'No activity logs compiled yet.',
                style: TextStyle(color: isDark ? Colors.blueGrey.shade700 : Colors.blueGrey.shade300, fontSize: 13),
              ),
            ),
          );
        }

        return Column(
          children: logs.map((log) {
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8.0),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.info_outline, color: theme.colorScheme.primary, size: 18),
                ),
                title: Text(log.action, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(log.details ?? '', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                trailing: Text(
                  log.timestamp.toLocal().toString().substring(11, 16),
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // Slide Sheet for Day Closing Summary (Collections vs Expenses = Profit)
  void _showDayClosingSummary(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayStr = DateFormatter.toCalendarDay(today);
    final theme = Theme.of(context);

    // Load totals for today
    final txQuery = db.select(db.transactions)
      ..where((t) => t.deletedAt.isNull() & t.transactionType.equals(TransactionType.payment.name));
    final txs = await txQuery.get();

    int collections = 0;
    for (final tx in txs) {
      if (DateFormatter.toCalendarDay(tx.transactionDate) == todayStr) {
        collections += tx.amount;
      }
    }

    final expQuery = db.select(db.expenses)..where((t) => t.deletedAt.isNull());
    final exps = await expQuery.get();
    int expenses = 0;
    for (final exp in exps) {
      if (DateFormatter.toCalendarDay(exp.date) == todayStr) {
        expenses += exp.amount;
      }
    }

    final netProfit = collections - expenses;

    // Check-in count
    final attCount = (await (db.select(db.attendance)..where((t) => t.attendanceDate.equals(todayStr))).get()).length;

    // New registrations count
    final newRegsCount = (await (db.select(db.members)
          ..where((t) => t.deletedAt.isNull() & t.joiningDate.isBiggerOrEqualValue(today)))
        .get())
        .length;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Today's Closing Summary",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Calculated operations for ${DateFormatter.format(today, pattern: 'MMMM d, yyyy')}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 24),

              // Collections summary
              _buildClosingRow(Icons.arrow_downward, Colors.green, "Collections", CurrencyFormatter.format(collections)),
              _buildClosingRow(Icons.arrow_upward, Colors.red, "Expenses Logged", CurrencyFormatter.format(expenses)),
              const Divider(height: 32),

              // Net Profit Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: netProfit >= 0 ? Colors.green.withOpacity(0.08) : Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16.0),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Net Operational Yield',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      CurrencyFormatter.format(netProfit),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: netProfit >= 0 ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Attendance & Admissions counters
              Row(
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            const Text('Active Check-ins', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            const SizedBox(height: 6),
                            Text('$attCount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            const Text('New Admissions', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            const SizedBox(height: 6),
                            Text('$newRegsCount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildClosingRow(IconData icon, Color color, String title, String amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 12),
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            ],
          ),
          Text(amount, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // Display all notifications in dialog
  void _showNotificationCenter(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Local Alerts'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: const [
                ListTile(
                  leading: Icon(Icons.notifications_active, color: Colors.blue),
                  title: Text('Membership Expiring tomorrow'),
                  subtitle: Text('Rahul\'s Monthly plan expires in 24 hours.'),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_active, color: Colors.amber),
                  title: const Text('Dues outstanding'),
                  subtitle: const Text('Amit owes ₹500.00 on their subscription.'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  // Display complete list of activity logs in popup
  void _showAuditLogs(BuildContext context, WidgetRef ref) {
    final db = ref.read(databaseProvider);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Operational Audit Trail'),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: FutureBuilder<List<ActivityLog>>(
              future: (db.select(db.activityLogs)
                    ..orderBy([(t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)]))
                  .get(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final logs = snapshot.data!;
                return ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];
                    return ListTile(
                      dense: true,
                      title: Text(log.action, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(log.details ?? ''),
                      trailing: Text(log.timestamp.toLocal().toString().substring(0, 16)),
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
