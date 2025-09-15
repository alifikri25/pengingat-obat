import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/medication.dart';
import '../models/medication_log.dart';
import '../database/database_helper.dart';
import '../services/notification_service.dart';
import '../widgets/stock_management_dialog.dart';
import 'add_medication_screen.dart';
import 'history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> todaySchedule = [];
  List<Medication> allMedications = [];
  int _currentIndex = 0;
  Timer? _refreshTimer;
  DateTime _lastCheckedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadData();
    _startAutoRefresh();
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      final now = DateTime.now();
      // Cek apakah tanggal berubah
      if (now.day != _lastCheckedDate.day ||
          now.month != _lastCheckedDate.month ||
          now.year != _lastCheckedDate.year) {
        _loadData();
        _lastCheckedDate = now;
      }
    });
  }

  Future<void> _loadData() async {
    await _loadTodaySchedule();
    await _loadAllMedications();
    await NotificationService.scheduleAllMedicationReminders();
  }

  Future<void> _loadAllMedications() async {
    final medications = await _dbHelper.getAllMedications();
    setState(() {
      allMedications = medications;
    });
  }

  Future<void> _loadTodaySchedule() async {
    final logs = await _dbHelper.getTodayLogs();
    List<Map<String, dynamic>> schedule = [];

    for (MedicationLog log in logs) {
      final medication = await _dbHelper.getMedicationById(log.medicationId);
      if (medication != null) {
        schedule.add({'log': log, 'medication': medication});
      }
    }

    schedule.sort((a, b) {
      final timeA = (a['log'] as MedicationLog).scheduledTime;
      final timeB = (b['log'] as MedicationLog).scheduledTime;
      return timeA.compareTo(timeB);
    });

    setState(() {
      todaySchedule = schedule;
    });
  }

  Future<void> _markAsTaken(int logId, Medication medication) async {
    await _dbHelper.markAsTaken(logId);

    final updatedMedication = await _dbHelper.getMedicationById(medication.id!);
    if (updatedMedication != null) {
      if (updatedMedication.isStockLow() && !updatedMedication.isStockEmpty()) {
        await NotificationService.showInstantNotification(
          title: '⚠️ Stok Menipis',
          body:
              '${updatedMedication.name} tinggal ${updatedMedication.currentStock} butir. Segera beli obat baru!',
        );
      } else if (updatedMedication.isStockEmpty()) {
        await NotificationService.showInstantNotification(
          title: '🚫 Obat Habis',
          body:
              '${updatedMedication.name} sudah habis. Beli obat baru dan perbarui stok di aplikasi.',
        );
      }
    }

    await _loadData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Obat sudah diminum!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _showDeleteConfirmation(Medication medication) async {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Hapus Obat'),
          content: Text(
            'Yakin ingin menghapus obat "${medication.name}"?\n\nSemua jadwal dan riwayat obat ini akan ikut terhapus.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _deleteMedication(medication.id!);
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteMedication(int medicationId) async {
    try {
      await NotificationService.cancelMedicationNotifications(medicationId);
      await _dbHelper.deleteMedication(medicationId);
      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Obat berhasil dihapus'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus obat: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _buildHomeTab(),
          AddMedicationScreen(
            onMedicationAdded: () async {
              await _loadData();
            },
          ),
          const HistoryScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
          if (index == 0) _loadData();
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home, size: 30),
            label: 'Hari Ini',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle, size: 30),
            label: 'Tambah',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history, size: 30),
            label: 'Riwayat',
          ),
        ],
        selectedItemColor: Colors.green,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }

  Widget _buildHomeTab() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF4CAF50), Color(0xFF45a049)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  const Text(
                    'Pengingat Obat',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat(
                      'EEEE, dd MMMM yyyy',
                      'id',
                    ).format(DateTime.now()),
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  _buildSummaryInfo(),
                  if (allMedications.isNotEmpty) const SizedBox(height: 8),
                  if (allMedications.isNotEmpty) _buildStockSummary(),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: todaySchedule.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: todaySchedule.length,
                  itemBuilder: (context, index) {
                    final item = todaySchedule[index];
                    final log = item['log'] as MedicationLog;
                    final medication = item['medication'] as Medication;
                    return _buildMedicationCard(log, medication);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.medication, size: 80, color: Colors.grey),
          SizedBox(height: 20),
          Text(
            'Belum ada obat hari ini',
            style: TextStyle(
              fontSize: 20,
              color: Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Tap tombol + untuk menambah obat',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryInfo() {
    final total = todaySchedule.length;
    final taken = todaySchedule
        .where((item) => (item['log'] as MedicationLog).isTaken)
        .length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$taken dari $total obat sudah diminum',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildStockSummary() {
    final lowStockCount = allMedications
        .where((med) => med.isStockLow())
        .length;
    final emptyStockCount = allMedications
        .where((med) => med.isStockEmpty())
        .length;

    if (lowStockCount == 0 && emptyStockCount == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.green.withOpacity(0.2),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white.withOpacity(0.3)),
        ),
        child: const Text(
          '✅ Semua stok obat cukup',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Column(
      children: [
        if (emptyStockCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.2),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Text(
              '🚫 $emptyStockCount obat habis',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (lowStockCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.2),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Text(
              '⚠️ $lowStockCount obat menipis',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMedicationCard(MedicationLog log, Medication medication) {
    final now = DateTime.now();
    final timeFormat = DateFormat('HH:mm');
    final medicationTime = timeFormat.parse(log.scheduledTime);
    final todayMedicationTime = DateTime(
      now.year,
      now.month,
      now.day,
      medicationTime.hour,
      medicationTime.minute,
    );

    final isOverdue = now.isAfter(todayMedicationTime) && !log.isTaken;
    final isTaken = log.isTaken;

    Color borderColor = Colors.green;
    if (isTaken) {
      borderColor = Colors.grey;
    } else if (isOverdue) {
      borderColor = Colors.red;
    } else if (medication.isStockEmpty()) {
      borderColor = Colors.red;
    } else if (medication.isStockLow()) {
      borderColor = Colors.orange;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            spreadRadius: 2,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border(left: BorderSide(color: borderColor, width: 5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    log.scheduledTime +
                        (isTaken
                            ? ' - Sudah diminum'
                            : (isOverdue ? ' - Terlewat' : '')),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isTaken
                          ? Colors.grey
                          : (isOverdue ? Colors.red : Colors.green),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTaken)
                      const Icon(
                        Icons.check_circle,
                        color: Colors.grey,
                        size: 24,
                      ),
                    const SizedBox(width: 8),
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'delete') {
                          _showDeleteConfirmation(medication);
                        } else if (value == 'add_stock') {
                          StockManagementDialog.show(
                            context,
                            medication,
                            _loadData,
                          );
                        }
                      },
                      itemBuilder: (context) => [
                        if (medication.isStockEmpty() ||
                            medication.isStockLow())
                          PopupMenuItem(
                            value: 'add_stock',
                            child: Row(
                              children: [
                                Icon(
                                  medication.isStockEmpty()
                                      ? Icons.add_shopping_cart
                                      : Icons.inventory,
                                  color: Colors.green,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  medication.isStockEmpty()
                                      ? 'Beli Obat'
                                      : 'Tambah Stok',
                                ),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete, color: Colors.red, size: 20),
                              SizedBox(width: 8),
                              Text('Hapus Obat'),
                            ],
                          ),
                        ),
                      ],
                      child: const Icon(
                        Icons.more_vert,
                        color: Colors.grey,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              medication.name,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: isTaken ? Colors.grey : Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              medication.dosage,
              style: TextStyle(
                fontSize: 16,
                color: isTaken ? Colors.grey : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            _buildStockInfo(medication),
            if (medication.imagePath != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                height: 60,
                width: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  image: DecorationImage(
                    image: FileImage(File(medication.imagePath!)),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton(
                    onPressed: (isTaken || medication.isStockEmpty())
                        ? null
                        : () => _markAsTaken(log.id!, medication),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isTaken
                          ? Colors.grey
                          : (medication.isStockEmpty()
                                ? Colors.red
                                : Colors.green),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      isTaken
                          ? 'Sudah Diminum'
                          : medication.isStockEmpty()
                          ? 'Stok Habis'
                          : 'Sudah Minum',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (medication.isStockEmpty() || medication.isStockLow())
                  const SizedBox(width: 8),
                if (medication.isStockEmpty() || medication.isStockLow())
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () => StockManagementDialog.show(
                        context,
                        medication,
                        _loadData,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: medication.isStockEmpty()
                            ? Colors.orange
                            : Colors.blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        medication.isStockEmpty() ? 'Beli Obat' : 'Tambah',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (isTaken && log.takenTime != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Diminum: ${DateFormat('HH:mm, dd MMM', 'id').format(log.takenTime!)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockInfo(Medication medication) {
    Color stockColor = Colors.green;
    String stockText = '';
    String statusText = 'Cukup';

    if (medication.isStockEmpty()) {
      stockColor = Colors.red;
      statusText = 'Habis';
      stockText = 'Stok: 0/${medication.totalStock} butir - $statusText';
    } else if (medication.isStockLow()) {
      stockColor = Colors.orange;
      statusText = 'Menipis';
      stockText =
          'Stok: ${medication.currentStock}/${medication.totalStock} butir - $statusText';
    } else {
      stockText =
          'Stok: ${medication.currentStock}/${medication.totalStock} butir - $statusText';
    }

    final daysRemaining = medication.getDaysRemaining();
    final remainingPills = medication.currentStock % medication.getFrequency();

    String durationText = '';
    if (medication.isStockEmpty()) {
      durationText = 'Obat sudah habis';
    } else if (remainingPills > 0) {
      durationText = 'Tersisa $daysRemaining hari + $remainingPills dosis';
    } else {
      durationText = 'Tersisa $daysRemaining hari';
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: stockColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: stockColor.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                medication.isStockEmpty()
                    ? Icons.error
                    : medication.isStockLow()
                    ? Icons.warning
                    : Icons.check_circle,
                color: stockColor,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  stockText,
                  style: TextStyle(
                    color: stockColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(durationText, style: TextStyle(color: stockColor, fontSize: 12)),
        ],
      ),
    );
  }
}
