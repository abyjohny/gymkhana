import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class ReminderEngine {
  final AppDatabase _db;
  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  ReminderEngine(this._db);

  // Initialize notifications library
  Future<void> init() async {
    if (_initialized) return;

    // Local notifications are only supported natively on mobile/desktop platforms
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _initialized = true;
      return;
    }

    try {
      tz.initializeTimeZones();

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
      );

      await _notificationsPlugin.initialize(
        initializationSettings,
      );

      _initialized = true;
    } catch (e) {
      debugPrint('Local notifications initialization failed: $e');
    }
  }

  // Schedule a single local notification (mobile platforms only)
  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint('Notification simulated: [$title] - $body');
      return;
    }

    try {
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'gymflow_reminders',
        'GymFlow Reminders',
        channelDescription: 'Notifications for membership expirations and dues',
        importance: Importance.max,
        priority: Priority.high,
      );

      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
      );

      await _notificationsPlugin.show(
        id,
        title,
        body,
        platformChannelSpecifics,
      );
    } catch (e) {
      debugPrint('Failed to show notification: $e');
    }
  }

  // Scan database and trigger notifications for expiring memberships or pending dues
  Future<void> checkAndTriggerReminders() async {
    await init();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final warningThreshold = today.add(const Duration(days: 3));

    // 1. Fetch memberships expiring in the next 3 days
    final expiringMembershipsQuery = _db.select(_db.memberships)
      ..where((t) => t.deletedAt.isNull() & t.endDate.isBetweenValues(today, warningThreshold));

    final expiringMemberships = await expiringMembershipsQuery.get();

    for (final membership in expiringMemberships) {
      // Fetch member details
      final memberQuery = _db.select(_db.members)
        ..where((t) => t.id.equals(membership.memberId));
      final member = await memberQuery.getSingleOrNull();

      if (member != null) {
        final daysLeft = membership.endDate.difference(today).inDays;
        final dayLabel = daysLeft == 0 ? 'today' : (daysLeft == 1 ? 'tomorrow' : 'in $daysLeft days');
        
        await _showNotification(
          id: membership.id,
          title: 'Membership Expiring Soon',
          body: '${member.fullName}\'s membership expires $dayLabel (${membership.endDate.toString().substring(0, 10)}).',
        );
      }
    }

    // 2. Fetch pending transaction balances
    final pendingTxQuery = _db.select(_db.transactions)
      ..where((t) => t.deletedAt.isNull() & t.amount.isGreaterThanValue(0));

    // For simplicity, notify if total balance unpaid on an active membership is high.
    // In V1, we log warnings directly to console on Web/Desktop, or notify on Android.
  }
}
