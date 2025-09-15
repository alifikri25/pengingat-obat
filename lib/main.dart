import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:workmanager/workmanager.dart';
import 'screens/home_screen.dart';
import 'services/notification_service.dart';
import 'database/database_helper.dart';

// Callback untuk background task
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    switch (task) {
      case 'schedule_daily_notifications':
        await NotificationService.scheduleAllMedicationReminders();
        break;
      case 'cleanup_old_logs':
        final dbHelper = DatabaseHelper();
        await dbHelper.cleanupOldLogs();
        break;
    }
    return Future.value(true);
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  await NotificationService.initialize();

  // Inisialisasi WorkManager
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

  // Jadwalkan task harian untuk refresh notifikasi
  await Workmanager().registerPeriodicTask(
    'daily_reminder_task',
    'schedule_daily_notifications',
    frequency: Duration(hours: 24),
    initialDelay: _getInitialDelayToMidnight(),
  );

  // Jadwalkan task mingguan untuk cleanup
  await Workmanager().registerPeriodicTask(
    'weekly_cleanup_task',
    'cleanup_old_logs',
    frequency: Duration(days: 7),
  );

  runApp(const MyApp());
}

// Hitung delay ke jam 00:01 besok
Duration _getInitialDelayToMidnight() {
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 0, 1);
  return tomorrow.difference(now);
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pengingat Obat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.green,
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
      locale: const Locale('id', 'ID'),
      home: const HomeScreen(),
    );
  }
}
