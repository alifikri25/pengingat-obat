import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/medication.dart';
import '../models/medication_log.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;
  final StreamController<void> _dataChangeController =
      StreamController.broadcast();

  DatabaseHelper._internal();

  factory DatabaseHelper() => _instance;

  // Stream untuk notifikasi perubahan data
  Stream<void> get onDataChanged => _dataChangeController.stream;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'medications.db');
    return await openDatabase(
      path,
      version: 7,
      onCreate: _createDatabase,
      onUpgrade: _upgradeDatabase,
    );
  }

  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE medications(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        dosage TEXT NOT NULL,
        time1 TEXT NOT NULL,
        time2 TEXT,
        time3 TEXT,
        imagePath TEXT,
        createdAt INTEGER NOT NULL,
        totalStock INTEGER NOT NULL DEFAULT 0,
        currentStock INTEGER NOT NULL DEFAULT 0,
        stockFinishDate INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE medication_logs(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        medicationId INTEGER NOT NULL,
        scheduledTime TEXT NOT NULL,
        scheduledDate INTEGER NOT NULL,
        takenTime INTEGER,
        isTaken INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (medicationId) REFERENCES medications (id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _upgradeDatabase(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE medications ADD COLUMN totalStock INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE medications ADD COLUMN currentStock INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE medications ADD COLUMN stockFinishDate INTEGER',
      );
    }

    if (oldVersion < 6) {
      await db.execute('DROP TABLE IF EXISTS medications');
      await db.execute('DROP TABLE IF EXISTS medication_logs');
      await _createDatabase(db, newVersion);
    }

    if (oldVersion < 7) {
      await db.execute('DROP TABLE IF EXISTS medications');
      await db.execute('DROP TABLE IF EXISTS medication_logs');
      await _createDatabase(db, newVersion);
    }
  }

  // Method untuk notifikasi perubahan data
  void _notifyDataChanged() {
    _dataChangeController.add(null);
  }

  Future<int> insertMedication(Medication medication) async {
    final db = await database;

    Map<String, dynamic> medicationMap = medication.toMap();
    medicationMap.remove('id');

    print('Inserting medication: $medicationMap');

    int medicationId = await db.insert('medications', medicationMap);
    _notifyDataChanged(); // Notifikasi perubahan data

    await _generateLogsUntilStockEmpty(medicationId, medication);

    return medicationId;
  }

  Future<List<Medication>> getAllMedications() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'medications',
      orderBy: 'createdAt DESC',
    );

    return List.generate(maps.length, (i) {
      return Medication.fromMap(maps[i]);
    });
  }

  Future<int> updateMedication(Medication medication) async {
    final db = await database;

    await db.delete(
      'medication_logs',
      where: 'medicationId = ? AND scheduledDate >= ? AND isTaken = 0',
      whereArgs: [medication.id, DateTime.now().millisecondsSinceEpoch],
    );

    int result = await db.update(
      'medications',
      medication.toMap(),
      where: 'id = ?',
      whereArgs: [medication.id],
    );

    await _generateLogsUntilStockEmpty(medication.id!, medication);
    _notifyDataChanged(); // Notifikasi perubahan data

    return result;
  }

  Future<int> deleteMedication(int id) async {
    final db = await database;
    await db.delete(
      'medication_logs',
      where: 'medicationId = ?',
      whereArgs: [id],
    );
    int result = await db.delete(
      'medications',
      where: 'id = ?',
      whereArgs: [id],
    );
    _notifyDataChanged(); // Notifikasi perubahan data
    return result;
  }

  Future<int> insertMedicationLog(MedicationLog log) async {
    final db = await database;
    int result = await db.insert('medication_logs', log.toMap());
    _notifyDataChanged(); // Notifikasi perubahan data
    return result;
  }

  Future<List<MedicationLog>> getTodayLogs() async {
    final db = await database;
    final now = DateTime.now();
    final todayStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).millisecondsSinceEpoch;
    final todayEnd = DateTime(
      now.year,
      now.month,
      now.day,
      23,
      59,
      59,
    ).millisecondsSinceEpoch;

    final List<Map<String, dynamic>> maps = await db.query(
      'medication_logs',
      where: 'scheduledDate >= ? AND scheduledDate <= ? AND isTaken = 0',
      whereArgs: [todayStart, todayEnd],
      orderBy: 'scheduledTime ASC',
    );

    return List.generate(maps.length, (i) {
      return MedicationLog.fromMap(maps[i]);
    });
  }

  Future<List<MedicationLog>> getLogsByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    final db = await database;
    final startTime = DateTime(
      start.year,
      start.month,
      start.day,
    ).millisecondsSinceEpoch;
    final endTime = DateTime(
      end.year,
      end.month,
      end.day,
      23,
      59,
      59,
    ).millisecondsSinceEpoch;

    final List<Map<String, dynamic>> maps = await db.query(
      'medication_logs',
      where: 'scheduledDate >= ? AND scheduledDate <= ? AND isTaken = 1',
      whereArgs: [startTime, endTime],
      orderBy: 'scheduledDate DESC, scheduledTime ASC',
    );

    return List.generate(maps.length, (i) {
      return MedicationLog.fromMap(maps[i]);
    });
  }

  Future<int> markAsTaken(int logId) async {
    final db = await database;

    final log = await getLogById(logId);
    if (log == null) return 0;

    final medication = await getMedicationById(log.medicationId);
    if (medication == null) return 0;

    final updatedMedication = medication.decreaseStock();
    await updateMedication(updatedMedication);

    final result = await db.update(
      'medication_logs',
      {'isTaken': 1, 'takenTime': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [logId],
    );

    await _generateTomorrowLogs(updatedMedication);
    _notifyDataChanged(); // Notifikasi perubahan data

    if (updatedMedication.currentStock <= 0) {
      await _stopFutureReminders(log.medicationId);
    }

    return result;
  }

  Future<void> _generateTomorrowLogs(Medication medication) async {
    final db = await database;
    final tomorrow = DateTime.now().add(Duration(days: 1));
    final tomorrowDate = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);

    final existingLogs = await db.query(
      'medication_logs',
      where: 'medicationId = ? AND scheduledDate = ?',
      whereArgs: [medication.id, tomorrowDate.millisecondsSinceEpoch],
    );

    if (existingLogs.isEmpty && medication.currentStock > 0) {
      final times = medication.getAllValidTimes();
      for (int i = 0; i < times.length; i++) {
        if (i >= medication.currentStock) break;

        final log = MedicationLog(
          medicationId: medication.id!,
          scheduledTime: times[i],
          scheduledDate: tomorrowDate,
        );

        await db.insert('medication_logs', log.toMap());
      }
    }
  }

  Future<void> _stopFutureReminders(int medicationId) async {
    final db = await database;
    final tomorrow = DateTime.now().add(Duration(days: 1));
    final tomorrowStart = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
    ).millisecondsSinceEpoch;

    await db.delete(
      'medication_logs',
      where: 'medicationId = ? AND scheduledDate >= ? AND isTaken = 0',
      whereArgs: [medicationId, tomorrowStart],
    );
  }

  Future<MedicationLog?> getLogById(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'medication_logs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return MedicationLog.fromMap(maps.first);
    }
    return null;
  }

  Future<void> _generateLogsUntilStockEmpty(
    int medicationId,
    Medication medication,
  ) async {
    final db = await database;
    final now = DateTime.now();
    final times = medication.getAllValidTimes();

    final daysUntilEmpty = medication.getDaysRemaining();
    final remainingPills = medication.currentStock % medication.getFrequency();

    int pillsScheduled = 0;

    for (int dayOffset = 0; dayOffset <= daysUntilEmpty; dayOffset++) {
      final date = now.add(Duration(days: dayOffset));
      final scheduleDate = DateTime(date.year, date.month, date.day);

      for (int timeIndex = 0; timeIndex < times.length; timeIndex++) {
        if (pillsScheduled >= medication.currentStock) break;

        if (dayOffset == daysUntilEmpty && timeIndex >= remainingPills) break;

        final log = MedicationLog(
          medicationId: medicationId,
          scheduledTime: times[timeIndex],
          scheduledDate: scheduleDate,
        );

        await db.insert('medication_logs', log.toMap());
        pillsScheduled++;
      }

      if (pillsScheduled >= medication.currentStock) break;
    }
  }

  Future<Medication?> getMedicationById(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'medications',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return Medication.fromMap(maps.first);
    }
    return null;
  }

  Future<Map<String, double>> getComplianceStats(int medicationId) async {
    final db = await database;

    final totalQuery = await db.rawQuery(
      '''
      SELECT COUNT(*) as total FROM medication_logs 
      WHERE medicationId = ? AND scheduledDate <= ?
    ''',
      [medicationId, DateTime.now().millisecondsSinceEpoch],
    );

    final takenQuery = await db.rawQuery(
      '''
      SELECT COUNT(*) as taken FROM medication_logs 
      WHERE medicationId = ? AND isTaken = 1 AND scheduledDate <= ?
    ''',
      [medicationId, DateTime.now().millisecondsSinceEpoch],
    );

    int total = totalQuery.first['total'] as int;
    int taken = takenQuery.first['taken'] as int;

    double compliance = total > 0 ? (taken / total) * 100 : 0.0;

    return {
      'total': total.toDouble(),
      'taken': taken.toDouble(),
      'compliance': compliance,
    };
  }

  Future<List<Medication>> getLowStockMedications() async {
    final medications = await getAllMedications();
    return medications.where((med) => med.isStockLow()).toList();
  }

  Future<List<Medication>> getEmptyStockMedications() async {
    final medications = await getAllMedications();
    return medications.where((med) => med.isStockEmpty()).toList();
  }

  Future<void> cleanupOldLogs({int daysToKeep = 90}) async {
    final db = await database;
    final cutoffDate = DateTime.now()
        .subtract(Duration(days: daysToKeep))
        .millisecondsSinceEpoch;

    await db.delete(
      'medication_logs',
      where: 'scheduledDate < ?',
      whereArgs: [cutoffDate],
    );
  }

  Future<void> resetDatabase() async {
    String path = join(await getDatabasesPath(), 'medications.db');
    await databaseFactory.deleteDatabase(path);
    _database = null;
    _notifyDataChanged(); // Notifikasi perubahan data
  }

  Future<void> deleteDatabase() async {
    String path = join(await getDatabasesPath(), 'medications.db');
    await databaseFactory.deleteDatabase(path);
    _database = null;
    _notifyDataChanged(); // Notifikasi perubahan data
  }

  Future<List<Map<String, dynamic>>> exportData() async {
    final db = await database;
    final medications = await db.query('medications');
    final logs = await db.query('medication_logs');

    return [
      {'table': 'medications', 'data': medications},
      {'table': 'medication_logs', 'data': logs},
    ];
  }

  // Debug function
  Future<void> debugDatabaseSchema() async {
    final db = await database;
    final tables = await db.rawQuery(
      "SELECT name, sql FROM sqlite_master WHERE type='table' AND name='medications'",
    );

    print('=== MEDICATIONS TABLE SCHEMA ===');
    for (var table in tables) {
      print(table['sql']);
    }

    final pragma = await db.rawQuery('PRAGMA table_info(medications)');
    print('=== COLUMN INFO ===');
    for (var column in pragma) {
      print(
        '${column['name']}: ${column['type']} NOT NULL: ${column['notnull']}',
      );
    }
  }

  // Dispose stream controller
  void dispose() {
    _dataChangeController.close();
  }
}
