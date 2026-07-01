import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MoreMenuScreen extends StatelessWidget {
  const MoreMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('More Options'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        children: [
          _buildMenuItem(
            context,
            icon: Icons.card_membership,
            color: Colors.blue.shade600,
            title: 'Membership Plans',
            subtitle: 'Configure packages and joining fees',
            route: '/plans',
          ),
          _buildMenuItem(
            context,
            icon: Icons.account_balance_wallet,
            color: Colors.orange.shade600,
            title: 'Operating Expenses',
            subtitle: 'Log rent, salaries, utilities, and stock',
            route: '/expenses',
          ),
          _buildMenuItem(
            context,
            icon: Icons.bar_chart,
            color: Colors.green.shade600,
            title: 'Reports & Analytics',
            subtitle: 'Export financial ledgers & rosters to PDF/Excel',
            route: '/reports',
          ),
          _buildMenuItem(
            context,
            icon: Icons.settings,
            color: Colors.blueGrey.shade600,
            title: 'Settings & Profile',
            subtitle: 'Customize naming, currency, format & backups',
            route: '/settings',
          ),
          _buildMenuItem(
            context,
            icon: Icons.delete_outline,
            color: Colors.red.shade600,
            title: 'Recycle Bin',
            subtitle: 'Restore soft-deleted records',
            route: '/recycle_bin',
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String route,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        leading: Container(
          padding: const EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12.0),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 12,
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
        onTap: () => context.push(route),
      ),
    );
  }
}
