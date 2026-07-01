import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/core/widgets/premium_empty_state.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';
import 'package:gymkhana/features/payments/providers/payments_provider.dart';
import 'package:gymkhana/features/plans/providers/plans_provider.dart';

class MemberDetailsScreen extends ConsumerStatefulWidget {
  final String memberId;
  const MemberDetailsScreen({super.key, required this.memberId});

  @override
  ConsumerState<MemberDetailsScreen> createState() => _MemberDetailsScreenState();
}

class _MemberDetailsScreenState extends ConsumerState<MemberDetailsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // Calculate membership status dynamically
  MembershipStatus _calculateStatus(Membership ms, List<MembershipFreeze> freezes) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (ms.deletedAt != null) return MembershipStatus.expired; // cancelled

    // Check ongoing freeze
    final isFrozen = freezes.any((f) => f.membershipId == ms.id && f.freezeEndDate == null);
    if (isFrozen) return MembershipStatus.frozen;

    if (today.isBefore(ms.startDate)) return MembershipStatus.pending;
    if (today.isAfter(ms.endDate)) return MembershipStatus.expired;

    return MembershipStatus.active;
  }

  @override
  Widget build(BuildContext context) {
    final memberIdInt = int.tryParse(widget.memberId) ?? 0;
    final detailsAsync = ref.watch(memberDetailsProvider(memberIdInt));
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Member Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            tooltip: 'Edit Profile',
            onPressed: () => context.push('/members/edit/${widget.memberId}').then((_) {
              ref.invalidate(memberDetailsProvider(memberIdInt));
              ref.read(membersProvider.notifier).fetchMembers();
            }),
          ),
        ],
      ),
      body: detailsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error loading member: $err')),
        data: (details) {
          final member = details.member;
          final memberships = details.memberships;

          return Column(
            children: [
              // 1. Profile Header Hero card
              _buildProfileHeaderCard(context, member, details.tags, memberships, details.measurements),

              // 2. Tab Bar Header
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabs: const [
                  Tab(text: 'Overview'),
                  Tab(text: 'Memberships'),
                  Tab(text: 'Payments Ledger'),
                  Tab(text: 'Attendance'),
                  Tab(text: 'Progress Logs'),
                ],
              ),

              // 3. Tab Bar Contents
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(context, details),
                    _buildMembershipsTab(context, details),
                    _buildTransactionsTab(context, details),
                    _buildAttendanceTab(context, details),
                    _buildMeasurementsTab(context, details),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // Profile Header Card Widget
  Widget _buildProfileHeaderCard(
    BuildContext context,
    Member member,
    List<Tag> tags,
    List<Membership> memberships,
    List<Measurement> measurements,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Resolve current status using the latest membership
    MembershipStatus status = MembershipStatus.expired;
    if (memberships.isNotEmpty) {
      final latest = memberships.first;
      // We will check ongoing freezes for it in Overview tab, or default
      status = latest.endDate.isAfter(DateTime.now()) ? MembershipStatus.active : MembershipStatus.expired;
    }

    final statusColor = status == MembershipStatus.active
        ? Colors.green
        : (status == MembershipStatus.frozen ? Colors.blue : Colors.red);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        color: isDark ? theme.cardColor : Colors.white,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          // Photo
          _buildProfilePhotoAvatar(member),
          const SizedBox(width: 20),

          // Details text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.fullName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  member.membershipId,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status.label,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (measurements.isNotEmpty) ...[
                      Text(
                        'Weight: ${measurements.first.weight?.toStringAsFixed(1)} kg',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfilePhotoAvatar(Member member) {
    if (member.photoName == null || member.photoName!.isEmpty) {
      return CircleAvatar(
        radius: 36,
        backgroundColor: Colors.grey.shade200,
        child: Icon(Icons.person, color: Colors.grey.shade400, size: 40),
      );
    }

    final photoPath = FolderManager.instance.getPhotoPath(member.photoName!);
    final file = File(photoPath);

    if (file.existsSync()) {
      return CircleAvatar(
        radius: 36,
        backgroundImage: FileImage(file),
      );
    }

    return CircleAvatar(
      radius: 36,
      backgroundColor: Colors.grey.shade200,
      child: Icon(Icons.person, color: Colors.grey.shade400, size: 40),
    );
  }

  // TAB 1: OVERVIEW METADATA
  Widget _buildOverviewTab(BuildContext context, MemberDetailModel details) {
    final member = details.member;
    final theme = Theme.of(context);
    final age = member.dateOfBirth != null ? DateFormatter.calculateAge(member.dateOfBirth!) : null;

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        _buildInfoTile('Phone Number', member.phone, Icons.phone),
        _buildInfoTile('Emergency Contact', member.emergencyContact, Icons.contact_phone),
        _buildInfoTile('Joining Date', DateFormatter.format(member.joiningDate), Icons.date_range),
        _buildInfoTile('Gender', member.gender.label, Icons.wc),
        if (age != null) _buildInfoTile('Age', '$age years old (${DateFormatter.format(member.dateOfBirth)})', Icons.cake),
        if (member.address != null && member.address!.isNotEmpty)
          _buildInfoTile('Home Address', member.address!, Icons.home),
        if (member.trainerName != null && member.trainerName!.isNotEmpty)
          _buildInfoTile('Assigned Trainer', member.trainerName!, Icons.sports),
        if (member.medicalNotes != null && member.medicalNotes!.isNotEmpty)
          _buildInfoTile('Medical / Injury Notes', member.medicalNotes!, Icons.medical_services, isWarning: true),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildInfoTile(String label, String value, IconData icon, {bool isWarning = false}) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4.0),
      child: ListTile(
        leading: Icon(icon, color: isWarning ? Colors.red : Colors.indigo),
        title: Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        subtitle: Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isWarning ? Colors.red : null,
          ),
        ),
      ),
    );
  }

  // TAB 2: MEMBERSHIPS HISTORY TIMELINE
  Widget _buildMembershipsTab(BuildContext context, MemberDetailModel details) {
    final memberships = details.memberships;
    final theme = Theme.of(context);
    final db = ref.read(databaseProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showRenewalDialog(context, details),
        label: const Text('Renew Subscription'),
        icon: const Icon(Icons.refresh),
      ),
      body: memberships.isEmpty
          ? const PremiumEmptyState(
              icon: Icons.card_membership,
              title: 'No Memberships Logged',
              description: 'This member has no active subscriptions yet. Renew or subscribe them below.',
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16.0),
              itemCount: memberships.length,
              itemBuilder: (context, index) {
                final ms = memberships[index];

                return FutureBuilder<List<MembershipFreeze>>(
                  future: (db.select(db.membershipFreezes)..where((t) => t.membershipId.equals(ms.id))).get(),
                  builder: (context, snapshot) {
                    final freezes = snapshot.data ?? [];
                    final status = _calculateStatus(ms, freezes);
                    final isCurrentActive = status == MembershipStatus.active;
                    final isCurrentFrozen = status == MembershipStatus.frozen;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                FutureBuilder<Plan>(
                                  future: (db.select(db.plans)..where((t) => t.id.equals(ms.planId))).getSingle(),
                                  builder: (context, planSnap) {
                                    return Text(
                                      planSnap.data?.name ?? 'Plan Subscription',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    );
                                  },
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isCurrentActive ? Colors.green.withOpacity(0.1) : (isCurrentFrozen ? Colors.blue.withOpacity(0.1) : Colors.red.withOpacity(0.1)),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    status.label,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isCurrentActive ? Colors.green : (isCurrentFrozen ? Colors.blue : Colors.red),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            Text('Duration: ${DateFormatter.format(ms.startDate)} to ${DateFormatter.format(ms.endDate)}'),
                            const SizedBox(height: 4),
                            Text('Rate Locked: ${CurrencyFormatter.format(ms.price)}'),
                            if (freezes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Freezes logged:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                              ...freezes.map((f) => Text(
                                    '• Pause: ${DateFormatter.format(f.freezeStartDate)} -> ${f.freezeEndDate == null ? 'Ongoing' : DateFormatter.format(f.freezeEndDate)} (${f.reason ?? "No reason"})',
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  )),
                            ],
                            if (isCurrentActive || isCurrentFrozen) ...[
                              const Divider(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (isCurrentActive)
                                    OutlinedButton.icon(
                                      onPressed: () => _freezeSubscription(context, ms.id),
                                      icon: const Icon(Icons.pause, size: 16),
                                      label: const Text('Freeze Plan', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      ),
                                    )
                                  else if (isCurrentFrozen)
                                    OutlinedButton.icon(
                                      onPressed: () => _resumeSubscription(context, ms.id),
                                      icon: const Icon(Icons.play_arrow, size: 16),
                                      label: const Text('Resume Plan', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  // TAB 3: TRANSACTION LEDGER & PAYMENTS
  Widget _buildTransactionsTab(BuildContext context, MemberDetailModel details) {
    final memberships = details.memberships;
    final db = ref.read(databaseProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: memberships.isEmpty ? null : () => _showRecordPaymentDialog(context, details),
        label: const Text('Record Transaction'),
        icon: const Icon(Icons.add),
      ),
      body: memberships.isEmpty
          ? const PremiumEmptyState(
              icon: Icons.receipt_long,
              title: 'No Subscriptions Active',
              description: 'You must enroll the member in a membership plan first to post transactions.',
            )
          : FutureBuilder<List<Transaction>>(
              future: _fetchMemberTransactions(memberships, db),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final txs = snapshot.data!;

                if (txs.isEmpty) {
                  return const PremiumEmptyState(
                    icon: Icons.receipt_long,
                    title: 'No Payments Logged',
                    description: 'No payments, adjustments, or refunds have been logged for this member.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16.0),
                  itemCount: txs.length,
                  itemBuilder: (context, index) {
                    final tx = txs[index];
                    final isPayment = tx.transactionType == TransactionType.payment;
                    final amtColor = isPayment ? Colors.green : Colors.red;

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: amtColor.withOpacity(0.1),
                          child: Icon(
                            isPayment ? Icons.arrow_downward : Icons.arrow_upward,
                            color: amtColor,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          '${tx.transactionType.label} - ${tx.paymentMethod.label}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(DateFormatter.format(tx.transactionDate)),
                            if (tx.notes != null && tx.notes!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(tx.notes!, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                            ],
                          ],
                        ),
                        trailing: Text(
                          CurrencyFormatter.format(tx.amount),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: amtColor,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  Future<List<Transaction>> _fetchMemberTransactions(List<Membership> memberships, AppDatabase db) async {
    final List<Transaction> allTxs = [];
    for (final ms in memberships) {
      final txs = await (db.select(db.transactions)
            ..where((t) => t.membershipId.equals(ms.id) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.transactionDate, mode: OrderingMode.desc)]))
          .get();
      allTxs.addAll(txs);
    }
    allTxs.sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
    return allTxs;
  }

  // TAB 4: ATTENDANCE HISTORY LOGS
  Widget _buildAttendanceTab(BuildContext context, MemberDetailModel details) {
    final attendance = details.attendance;

    return attendance.isEmpty
        ? const PremiumEmptyState(
            icon: Icons.check_circle_outline,
            title: 'No Check-ins Recorded',
            description: 'This member has not checked in for workouts yet.',
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: attendance.length,
            itemBuilder: (context, index) {
              final att = attendance[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.teal.withOpacity(0.1),
                    child: const Icon(Icons.check_circle, color: Colors.teal),
                  ),
                  title: Text(
                    DateFormatter.format(att.checkInTime, pattern: 'EEEE, d MMMM yyyy'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Checked in at ${DateFormatter.formatTime(att.checkInTime)} via ${att.source.label}',
                  ),
                  trailing: att.checkOutTime != null
                      ? Text(
                          '${att.durationInMinutes} mins',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.grey),
                        )
                      : const Text(
                          'Active Session',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.teal),
                        ),
                ),
              );
            },
          );
  }

  // TAB 5: BODY MEASUREMENTS PROGRESS LOGS
  Widget _buildMeasurementsTab(BuildContext context, MemberDetailModel details) {
    final measurements = details.measurements;
    final theme = Theme.of(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showLogMeasurementDialog(context, details),
        label: const Text('Log Weight/BMI'),
        icon: const Icon(Icons.scale),
      ),
      body: measurements.isEmpty
          ? const PremiumEmptyState(
              icon: Icons.scale,
              title: 'No Measurements Logged',
              description: 'Weight and physical dimensions can be tracked progressively over time.',
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16.0),
              itemCount: measurements.length,
              itemBuilder: (context, index) {
                final log = measurements[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormatter.format(log.date, pattern: 'MMMM d, yyyy'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (log.weight != null) _buildMeasureItem('Weight', '${log.weight!.toStringAsFixed(1)} kg'),
                            if (log.height != null) _buildMeasureItem('Height', '${log.height!.toStringAsFixed(0)} cm'),
                            if (log.bmi != null) _buildMeasureItem('BMI', log.bmi!.toStringAsFixed(1)),
                            if (log.bodyFatPercentage != null)
                              _buildMeasureItem('Body Fat %', '${log.bodyFatPercentage!.toStringAsFixed(1)}%'),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildMeasureItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      ],
    );
  }

  // Renewal Subscription dialogue builder
  void _showRenewalDialog(BuildContext context, MemberDetailModel details) {
    final plansState = ref.read(plansProvider);
    final theme = Theme.of(context);
    Plan? selectedPlan;
    final paymentController = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;
    final notesController = TextEditingController();
    final startController = TextEditingController(text: DateFormatter.format(DateTime.now()));
    DateTime startDate = DateTime.now();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Renew Membership'),
              content: plansState.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) => Text('Error: $err'),
                data: (plansList) {
                  if (plansList.isEmpty) {
                    return const Text('Please create membership packages in Settings first.');
                  }
                  return SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<Plan>(
                          value: selectedPlan,
                          decoration: const InputDecoration(labelText: 'Select Plan'),
                          items: plansList.map((p) {
                            return DropdownMenuItem(value: p, child: Text('${p.name} - ${CurrencyFormatter.format(p.price)}'));
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              selectedPlan = val;
                              if (val != null) {
                                paymentController.text = (val.price / 100.0).toStringAsFixed(2);
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: startDate,
                              firstDate: DateTime.now().subtract(const Duration(days: 30)),
                              lastDate: DateTime.now().add(const Duration(days: 90)),
                            );
                            if (picked != null) {
                              setState(() {
                                startDate = picked;
                                startController.text = DateFormatter.format(picked);
                              });
                            }
                          },
                          child: TextFormField(
                            controller: startController,
                            enabled: false,
                            decoration: const InputDecoration(labelText: 'Start Date', prefixIcon: Icon(Icons.date_range)),
                          ),
                        ),
                        if (selectedPlan != null) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: paymentController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Payment Received'),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<PaymentMethod>(
                            value: method,
                            decoration: const InputDecoration(labelText: 'Method'),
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
                      ],
                    ),
                  );
                },
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: selectedPlan == null
                      ? null
                      : () async {
                          final paidAmount = CurrencyFormatter.toCents(paymentController.text);
                          await ref.read(membershipsListProvider.notifier).registerMembership(
                                memberId: details.member.id,
                                planId: selectedPlan!.id,
                                startDate: startDate,
                                priceCents: selectedPlan!.price + selectedPlan!.joiningFee,
                                initialPaymentCents: paidAmount,
                                paymentMethod: method,
                                paymentNotes: notesController.text,
                              );
                          ref.invalidate(memberDetailsProvider(details.member.id));
                          Navigator.pop(context);
                        },
                  child: const Text('Confirm Renewal'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Freeze/Pause Dialog invocation
  void _freezeSubscription(BuildContext context, int membershipId) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (picked != null) {
      final reasonController = TextEditingController();
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pause Membership'),
          content: TextField(
            controller: reasonController,
            decoration: const InputDecoration(labelText: 'Reason (e.g. Travel, Injury)'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await ref.read(membershipsListProvider.notifier).freezeMembership(
                      membershipId: membershipId,
                      freezeStartDate: picked,
                      reason: reasonController.text,
                    );
                Navigator.pop(context);
              },
              child: const Text('Freeze'),
            ),
          ],
        ),
      );
    }
  }

  // Resume subscription handler
  void _resumeSubscription(BuildContext context, int membershipId) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (picked != null) {
      await ref.read(membershipsListProvider.notifier).resumeMembership(
            membershipId: membershipId,
            resumeDate: picked,
          );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Membership resumed and expiry date extended.')),
      );
    }
  }

  // Log Transaction Dialog
  void _showRecordPaymentDialog(BuildContext context, MemberDetailModel details) {
    final memberships = details.memberships;
    Membership selectedMembership = memberships.first;
    TransactionType type = TransactionType.payment;
    final amountController = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Record Transaction'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Membership>(
                      value: selectedMembership,
                      decoration: const InputDecoration(labelText: 'Select Active Membership'),
                      items: memberships.map((m) {
                        return DropdownMenuItem(
                          value: m,
                          child: Text('Subscription ends: ${m.endDate.toString().substring(0, 10)}'),
                        );
                      }).toList(),
                      onChanged: (val) => setState(() => selectedMembership = val!),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<TransactionType>(
                      value: type,
                      decoration: const InputDecoration(labelText: 'Transaction Type'),
                      items: TransactionType.values.map((t) {
                        return DropdownMenuItem(value: t, child: Text(t.label));
                      }).toList(),
                      onChanged: (val) => setState(() => type = val!),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount (INR)'),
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
                      decoration: const InputDecoration(labelText: 'Notes'),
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
                          membershipId: selectedMembership.id,
                          type: type,
                          amountCents: cents,
                          method: method,
                          date: DateTime.now(),
                          notes: notesController.text,
                        );
                    ref.invalidate(memberDetailsProvider(details.member.id));
                    Navigator.pop(context);
                  },
                  child: const Text('Post Ledger'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Log physical measurements dialog
  void _showLogMeasurementDialog(BuildContext context, MemberDetailModel details) {
    final weightController = TextEditingController();
    final heightController = TextEditingController();
    final chestController = TextEditingController();
    final waistController = TextEditingController();
    final bodyFatController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Log Physical Metrics'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: weightController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (kg)', prefixIcon: Icon(Icons.scale)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: heightController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Height (cm)', prefixIcon: Icon(Icons.height)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: chestController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Chest Dimension (cm)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: waistController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Waist Dimension (cm)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: bodyFatController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Body Fat Percentage (%)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final db = ref.read(databaseProvider);
                final weight = double.tryParse(weightController.text);
                final height = double.tryParse(heightController.text);
                final chest = double.tryParse(chestController.text);
                final waist = double.tryParse(waistController.text);
                final fat = double.tryParse(bodyFatController.text);

                // Simple BMI calculation
                double? bmi;
                if (weight != null && height != null && height > 0) {
                  final heightM = height / 100.0;
                  bmi = weight / (heightM * heightM);
                }

                await db.into(db.measurements).insert(
                  MeasurementsCompanion.insert(
                    memberId: details.member.id,
                    weight: Value(weight),
                    height: Value(height),
                    chest: Value(chest),
                    waist: Value(waist),
                    bodyFatPercentage: Value(fat),
                    bmi: Value(bmi),
                    date: DateTime.now(),
                  ),
                );

                ref.invalidate(memberDetailsProvider(details.member.id));
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}

// Custom teal opacity extension for empty list decorations
extension CustomTealColor on Colors {
  static const Color tealOpacity = Color(0xE0E0F2F1);
}
