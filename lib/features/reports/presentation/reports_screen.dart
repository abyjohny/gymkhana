import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:path/path.dart' as p;
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/services/report_engine.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/features/settings/providers/settings_provider.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports & Exports'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // 1. Chart Section (Income vs Expenses trend)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Financial Trend (Last 3 Months)',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Visual comparison of revenue collections against operating costs.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 200,
                    child: _buildBarChart(context),
                  ),
                  const SizedBox(height: 16),
                  // Legend
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildLegendItem(Colors.green, 'Collections'),
                      const SizedBox(width: 24),
                      _buildLegendItem(Colors.redAccent, 'Expenses'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 2. Export Actions Section
          Text(
            'Export Documents',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          _buildExportTile(
            context,
            icon: Icons.people,
            title: 'Active Members Directory',
            description: 'Compile active members roster, plans, and join dates into PDF.',
            actionLabel: 'PDF Directory',
            onTap: () => _exportMemberRoster(context),
          ),
          _buildExportTile(
            context,
            icon: Icons.receipt_long,
            title: 'Financial Cashflow Ledger',
            description: 'Compile complete ledger payments, payment methods, and notes.',
            actionLabel: 'Spreadsheet (.xlsx)',
            onTap: () => _exportExcelCashflow(context),
          ),
          _buildExportTile(
            context,
            icon: Icons.print,
            title: 'Print Financial Summary Report',
            description: 'Launch system print dialog for a formatted grid report of collections.',
            actionLabel: 'Print Summary',
            onTap: () => _printPdfLedgerReport(context),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  // Bar Chart Widget mapping Collections vs Expenses
  Widget _buildBarChart(BuildContext context) {
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: 100,
        barTouchData: BarTouchData(enabled: false),
        titlesData: FlTitlesData(
          show: true,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (double value, TitleMeta meta) {
                const style = TextStyle(fontWeight: FontWeight.bold, fontSize: 11);
                Widget text;
                switch (value.toInt()) {
                  case 0:
                    text = const Text('May', style: style);
                    break;
                  case 1:
                    text = const Text('Jun', style: style);
                    break;
                  case 2:
                    text = const Text('Jul', style: style);
                    break;
                  default:
                    text = const Text('', style: style);
                    break;
                }
                return SideTitleWidget(axisSide: meta.axisSide, child: text);
              },
            ),
          ),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barGroups: [
          BarChartGroupData(
            x: 0,
            barRods: [
              BarChartRodData(toY: 65, color: Colors.green, width: 14, borderRadius: BorderRadius.circular(4)),
              BarChartRodData(toY: 35, color: Colors.redAccent, width: 14, borderRadius: BorderRadius.circular(4)),
            ],
          ),
          BarChartGroupData(
            x: 1,
            barRods: [
              BarChartRodData(toY: 80, color: Colors.green, width: 14, borderRadius: BorderRadius.circular(4)),
              BarChartRodData(toY: 45, color: Colors.redAccent, width: 14, borderRadius: BorderRadius.circular(4)),
            ],
          ),
          BarChartGroupData(
            x: 2,
            barRods: [
              BarChartRodData(toY: 90, color: Colors.green, width: 14, borderRadius: BorderRadius.circular(4)),
              BarChartRodData(toY: 40, color: Colors.redAccent, width: 14, borderRadius: BorderRadius.circular(4)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExportTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6.0),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.indigo),
                const SizedBox(width: 12),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ],
            ),
            const SizedBox(height: 8),
            Text(description, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _isExporting ? null : onTap,
                child: Text(actionLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Action: Export members roster to PDF
  void _exportMemberRoster(BuildContext context) async {
    setState(() => _isExporting = true);
    try {
      final db = ref.read(databaseProvider);

      // Load all non-deleted members
      final members = await (db.select(db.members)..where((t) => t.deletedAt.isNull())).get();
      
      final List<List<String>> rows = [];
      for (final m in members) {
        // Fetch active plan name
        final ms = await (db.select(db.memberships)
              ..where((t) => t.memberId.equals(m.id) & t.deletedAt.isNull())
              ..limit(1))
            .getSingleOrNull();
        String planName = 'None';
        if (ms != null) {
          final plan = await (db.select(db.plans)..where((t) => t.id.equals(ms.planId))).getSingleOrNull();
          if (plan != null) planName = plan.name;
        }

        rows.add([
          m.membershipId,
          m.fullName,
          m.phone,
          DateFormatter.format(m.joiningDate),
          planName,
        ]);
      }

      final report = ReportData(
        title: 'ACTIVE MEMBERS DIRECTORY',
        headers: ['Member ID', 'Name', 'Phone', 'Join Date', 'Active Plan'],
        rows: rows,
        summaryKpis: {
          'Total Records': '${members.length}',
          'Export Date': DateFormatter.format(DateTime.now()),
        },
      );

      final pdfFile = await PdfReportExporter.export(report);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Member directory PDF saved to: ${p.basename(pdfFile.path)}')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      setState(() => _isExporting = false);
    }
  }

  // Action: Export payment logs to Excel
  void _exportExcelCashflow(BuildContext context) async {
    setState(() => _isExporting = true);
    try {
      final db = ref.read(databaseProvider);
      
      final txs = await (db.select(db.transactions)..where((t) => t.deletedAt.isNull())).get();
      final List<List<String>> rows = [];
      
      int totalCollections = 0;
      for (final tx in txs) {
        final ms = await (db.select(db.memberships)..where((t) => t.id.equals(tx.membershipId))).getSingle();
        final member = await (db.select(db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();
        
        if (tx.transactionType == TransactionType.payment) {
          totalCollections += tx.amount;
        }

        rows.add([
          DateFormatter.format(tx.transactionDate),
          member.fullName,
          member.membershipId,
          tx.transactionType.label,
          tx.paymentMethod.label,
          (tx.amount / 100.0).toStringAsFixed(2),
          tx.notes ?? '',
        ]);
      }

      final report = ReportData(
        title: 'FINANCIAL CASHFLOW LEDGER',
        headers: ['Date', 'Member Name', 'Member ID', 'Type', 'Method', 'Amount (INR)', 'Notes'],
        rows: rows,
        summaryKpis: {
          'Total Transactions': '${txs.length}',
          'Net Income Collected': (totalCollections / 100.0).toStringAsFixed(2),
        },
      );

      final excelFile = await ExcelReportExporter.export(report);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Spreadsheet exported to: ${p.basename(excelFile.path)}')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      setState(() => _isExporting = false);
    }
  }

  // Action: Print financial summary PDF
  void _printPdfLedgerReport(BuildContext context) async {
    setState(() => _isExporting = true);
    try {
      final db = ref.read(databaseProvider);
      
      final txs = await (db.select(db.transactions)..where((t) => t.deletedAt.isNull())).get();
      final List<List<String>> rows = [];
      
      int totalPaid = 0;
      for (final tx in txs) {
        final ms = await (db.select(db.memberships)..where((t) => t.id.equals(tx.membershipId))).getSingle();
        final member = await (db.select(db.members)..where((t) => t.id.equals(ms.memberId))).getSingle();

        if (tx.transactionType == TransactionType.payment) {
          totalPaid += tx.amount;
        }

        rows.add([
          DateFormatter.format(tx.transactionDate),
          member.fullName,
          tx.transactionType.label,
          tx.paymentMethod.label,
          (tx.amount / 100.0).toStringAsFixed(2),
        ]);
      }

      final report = ReportData(
        title: 'FINANCIAL SUMMARY REPORT',
        headers: ['Date', 'Member', 'Type', 'Method', 'Amount'],
        rows: rows,
        summaryKpis: {
          'Total Ledger Logged': '${txs.length}',
          'Total Receipts': (totalPaid / 100.0).toStringAsFixed(2),
        },
      );

      await PdfReportExporter.printReport(report);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Print layout failed: $e')));
    } finally {
      setState(() => _isExporting = false);
    }
  }
}
