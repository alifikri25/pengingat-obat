import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz;
import '../database/database_helper.dart';
import '../models/medication.dart';
import '../models/medication_log.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  static FlutterLocalNotificationsPlugin? _notificationsPlugin;
  static final DatabaseHelper _dbHelper = DatabaseHelper();

  NotificationService._internal();
  factory NotificationService() => _instance;

  static Future<void> initialize() async {
    try {
      _notificationsPlugin = FlutterLocalNotificationsPlugin();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _notificationsPlugin!.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onNotificationTap,
      );
      await _requestPermissions();

      // Inisialisasi timezone
      tz.initializeTimeZones();
    } catch (e) {
      if (kDebugMode) {
        print('Error initializing notifications: $e');
      }
    }
  }

  static Future<void> _requestPermissions() async {
    if (_notificationsPlugin == null) return;
    try {
      await _notificationsPlugin!
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _notificationsPlugin!
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      if (kDebugMode) {
        print('Error requesting permissions: $e');
      }
    }
  }

  static void _onNotificationTap(NotificationResponse response) {
    if (kDebugMode) {
      print('Notification tapped: ${response.payload}');
    }
  }

  static Future<void> scheduleAllMedicationReminders() async {
    try {
      await cancelAllNotifications();
      final medications = await _dbHelper.getAllMedications();
      for (final medication in medications) {
        if (!medication.isStockEmpty()) {
          await _scheduleMedicationReminders(medication);
        }
      }
      await _scheduleStockNotifications();
    } catch (e) {
      if (kDebugMode) {
        print('Error scheduling reminders: $e');
      }
    }
  }

  static Future<void> _scheduleMedicationReminders(
    Medication medication,
  ) async {
    if (_notificationsPlugin == null || medication.isStockEmpty()) return;

    try {
      // Jadwalkan untuk hari ini (belum diambil)
      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      final todayEnd = DateTime(today.year, today.month, today.day, 23, 59, 59);

      final todayLogs = await _dbHelper.database.then((db) async {
        final List<Map<String, dynamic>> maps = await db.query(
          'medication_logs',
          where:
              'medicationId = ? AND scheduledDate >= ? AND scheduledDate <= ? AND isTaken = 0',
          whereArgs: [
            medication.id,
            todayStart.millisecondsSinceEpoch,
            todayEnd.millisecondsSinceEpoch,
          ],
        );
        return maps.map((map) => MedicationLog.fromMap(map)).toList();
      });

      for (final log in todayLogs) {
        final timeStr = log.scheduledTime;
        final parts = timeStr.split(':');
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);

        final scheduledDate = DateTime(
          log.scheduledDate.year,
          log.scheduledDate.month,
          log.scheduledDate.day,
          hour,
          minute,
        );

        final notificationTime = scheduledDate.subtract(Duration(minutes: 5));

        if (notificationTime.isAfter(DateTime.now())) {
          final id = _generateNotificationId(medication.id!, log.id ?? 0, 0);

          await _notificationsPlugin!.zonedSchedule(
            id,
            'Waktunya Minum Obat',
            '${medication.name} - ${medication.dosage}\n5 menit lagi saatnya minum obat',
            tz.TZDateTime.from(notificationTime, tz.local),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'medication_reminders',
                'Pengingat Minum Obat',
                channelDescription:
                    'Notifikasi untuk mengingatkan jadwal minum obat',
                importance: Importance.high,
                priority: Priority.high,
                enableVibration: true,
                playSound: true,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload:
                'medication_${medication.id}_${scheduledDate.millisecondsSinceEpoch}',
          );
        }
      }

      // Jadwalkan untuk besok
      final tomorrow = DateTime.now().add(Duration(days: 1));
      final tomorrowDate = DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
      );

      if (medication.currentStock > 0) {
        final times = medication.getAllValidTimes();
        for (int i = 0; i < times.length && i < medication.currentStock; i++) {
          final timeStr = times[i];
          final parts = timeStr.split(':');
          final hour = int.parse(parts[0]);
          final minute = int.parse(parts[1]);

          final scheduledDate = DateTime(
            tomorrowDate.year,
            tomorrowDate.month,
            tomorrowDate.day,
            hour,
            minute,
          );

          final notificationTime = scheduledDate.subtract(Duration(minutes: 5));

          final id = _generateNotificationId(medication.id!, 0, i + 1000);

          await _notificationsPlugin!.zonedSchedule(
            id,
            'Waktunya Minum Obat',
            '${medication.name} - ${medication.dosage}\n5 menit lagi saatnya minum obat',
            tz.TZDateTime.from(notificationTime, tz.local),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'medication_reminders',
                'Pengingat Minum Obat',
                channelDescription:
                    'Notifikasi untuk mengingatkan jadwal minum obat',
                importance: Importance.high,
                priority: Priority.high,
                enableVibration: true,
                playSound: true,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload:
                'medication_${medication.id}_${scheduledDate.millisecondsSinceEpoch}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error scheduling medication reminders: $e');
      }
    }
  }

  static Future<void> _scheduleStockNotifications() async {
    if (_notificationsPlugin == null) return;

    try {
      final medications = await _dbHelper.getAllMedications();
      final now = DateTime.now();

      for (final medication in medications) {
        if (medication.isStockLow() && !medication.isStockEmpty()) {
          final lowStockId = _generateStockNotificationId(
            medication.id!,
            'low',
          );
          await _notificationsPlugin!.zonedSchedule(
            lowStockId,
            'Stok Obat Menipis',
            '${medication.name} tinggal ${medication.currentStock} butir\nSegera beli obat baru!',
            tz.TZDateTime.from(now.add(const Duration(minutes: 1)), tz.local),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'stock_alerts',
                'Peringatan Stok Obat',
                channelDescription:
                    'Notifikasi peringatan stok obat menipis atau habis',
                importance: Importance.high,
                priority: Priority.high,
                color: Colors.orange,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: 'stock_low_${medication.id}',
          );
        }

        if (medication.isStockEmpty()) {
          final emptyStockId = _generateStockNotificationId(
            medication.id!,
            'empty',
          );
          await _notificationsPlugin!.zonedSchedule(
            emptyStockId,
            'Obat Habis',
            '${medication.name} sudah habis\nBeli obat baru dan perbarui stok di aplikasi',
            tz.TZDateTime.from(now.add(const Duration(minutes: 2)), tz.local),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'stock_alerts',
                'Peringatan Stok Obat',
                channelDescription:
                    'Notifikasi peringatan stok obat menipis atau habis',
                importance: Importance.max,
                priority: Priority.max,
                color: Colors.red,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: 'stock_empty_${medication.id}',
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error scheduling stock notifications: $e');
      }
    }
  }

  static int _generateNotificationId(
    int medicationId,
    int dayOffset,
    int timeIndex,
  ) {
    final s = '$medicationId$dayOffset$timeIndex';
    return int.parse(s.substring(0, s.length > 9 ? 9 : s.length));
  }

  static int _generateStockNotificationId(int medicationId, String type) {
    final typeCode = type == 'low' ? '1' : '2';
    final s = '9$typeCode$medicationId';
    return int.parse(s.substring(0, s.length > 9 ? 9 : s.length));
  }

  static Future<void> cancelMedicationNotifications(int medicationId) async {
    if (_notificationsPlugin == null) return;
    try {
      final pending = await _notificationsPlugin!.pendingNotificationRequests();
      for (final n in pending) {
        final p = n.payload ?? '';
        if (p.contains('medication_$medicationId') ||
            p.contains('stock_low_$medicationId') ||
            p.contains('stock_empty_$medicationId')) {
          await _notificationsPlugin!.cancel(n.id);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error canceling notifications: $e');
      }
    }
  }

  static Future<void> cancelAllNotifications() async {
    if (_notificationsPlugin == null) return;
    try {
      await _notificationsPlugin!.cancelAll();
    } catch (e) {
      if (kDebugMode) {
        print('Error canceling all notifications: $e');
      }
    }
  }

  static Future<void> showInstantNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (_notificationsPlugin == null) return;
    try {
      await _notificationsPlugin!.show(
        DateTime.now().millisecondsSinceEpoch.remainder(1000000000),
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'instant_notifications',
            'Notifikasi Instan',
            channelDescription: 'Notifikasi instan dari aplikasi',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: payload,
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error showing notification: $e');
      }
    }
  }
}
