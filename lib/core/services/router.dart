import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:gymkhana/core/widgets/scaffold_with_nav_bar.dart';
import 'package:gymkhana/features/dashboard/presentation/dashboard_screen.dart';
import 'package:gymkhana/features/members/presentation/add_edit_member_screen.dart';
import 'package:gymkhana/features/members/presentation/member_details_screen.dart';
import 'package:gymkhana/features/members/presentation/members_screen.dart';
import 'package:gymkhana/features/payments/presentation/payments_screen.dart';
import 'package:gymkhana/features/attendance/presentation/attendance_screen.dart';
import 'package:gymkhana/features/more/presentation/more_menu_screen.dart';
import 'package:gymkhana/features/plans/presentation/plan_list_screen.dart';
import 'package:gymkhana/features/expenses/presentation/expenses_screen.dart';
import 'package:gymkhana/features/reports/presentation/reports_screen.dart';
import 'package:gymkhana/features/settings/presentation/settings_screen.dart';
import 'package:gymkhana/features/settings/presentation/recycle_bin_screen.dart';

// Global keys for navigation stacks
final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _dashboardNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'dashboard');
final _membersNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'members');
final _paymentsNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'payments');
final _attendanceNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'attendance');
final _moreNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'more');

final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/dashboard',
  routes: [
    // Stateful Shell Route for Persistent Navigation Bar
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return ScaffoldWithNavBar(navigationShell: navigationShell);
      },
      branches: [
        // Tab 1: Dashboard
        StatefulShellBranch(
          navigatorKey: _dashboardNavigatorKey,
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),
        // Tab 2: Members List
        StatefulShellBranch(
          navigatorKey: _membersNavigatorKey,
          routes: [
            GoRoute(
              path: '/members',
              builder: (context, state) => const MembersScreen(),
            ),
          ],
        ),
        // Tab 3: Payments
        StatefulShellBranch(
          navigatorKey: _paymentsNavigatorKey,
          routes: [
            GoRoute(
              path: '/payments',
              builder: (context, state) => const PaymentsScreen(),
            ),
          ],
        ),
        // Tab 4: Attendance
        StatefulShellBranch(
          navigatorKey: _attendanceNavigatorKey,
          routes: [
            GoRoute(
              path: '/attendance',
              builder: (context, state) => const AttendanceScreen(),
            ),
          ],
        ),
        // Tab 5: More Options Menu
        StatefulShellBranch(
          navigatorKey: _moreNavigatorKey,
          routes: [
            GoRoute(
              path: '/more',
              builder: (context, state) => const MoreMenuScreen(),
            ),
          ],
        ),
      ],
    ),

    // Sub-routes pushed on top of Navigation Shell (Hiding Bottom Nav Bar)
    GoRoute(
      path: '/members/add',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AddEditMemberScreen(),
    ),
    GoRoute(
      path: '/members/edit/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id'];
        return AddEditMemberScreen(memberId: id);
      },
    ),
    GoRoute(
      path: '/members/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id'];
        return MemberDetailsScreen(memberId: id ?? '');
      },
    ),
    GoRoute(
      path: '/plans',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const PlanListScreen(),
    ),
    GoRoute(
      path: '/expenses',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const ExpensesScreen(),
    ),
    GoRoute(
      path: '/reports',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const ReportsScreen(),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/recycle_bin',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const RecycleBinScreen(),
    ),
  ],
);
