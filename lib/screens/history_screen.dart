import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/medication.dart';
import '../models/medication_log.dart';
import '../database/database_helper.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({Key? key}) : super(key: key);

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  DateTime _selectedMonth = DateTime.now();
  DateTime? _selectedDate;
  Map<String, List<Map<String, dynamic>>> _monthlyLogs = {};
  Map<String, Map<String, int>> _dailyStats = {};
  Timer? _refreshTimer;
  DateTime _lastCheckedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadMonthData();
    _startAutoRefresh();
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      final now = DateTime.now();
      // Cek apakah tanggal berubah
      if (now.day != _lastCheckedDate.day ||
          now.month != _lastCheckedDate.month ||
          now.year != _lastCheckedDate.year) {
        _loadMonthData();
        _lastCheckedDate = now;
      }
    });
  }

  Future<void> _loadMonthData() async {
    final startOfMonth = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final endOfMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + 1,
      0,
    );

    final logs = await _dbHelper.getLogsByDateRange(startOfMonth, endOfMonth);
    Map<String, List<Map<String, dynamic>>> groupedLogs = {};
    Map<String, Map<String, int>> stats = {};

    for (var log in logs) {
      final medication = await _dbHelper.getMedicationById(log.medicationId);
      if (medication != null) {
        final dateKey = DateFormat('yyyy-MM-dd').format(log.scheduledDate);

        if (!groupedLogs.containsKey(dateKey)) {
          groupedLogs[dateKey] = [];
          stats[dateKey] = {'total': 0, 'taken': 0};
        }

        groupedLogs[dateKey]!.add({'log': log, 'medication': medication});

        stats[dateKey]!['total'] = stats[dateKey]!['total']! + 1;
        if (log.isTaken) {
          stats[dateKey]!['taken'] = stats[dateKey]!['taken']! + 1;
        }
      }
    }

    if (mounted) {
      setState(() {
        _monthlyLogs = groupedLogs;
        _dailyStats = stats;
      });
    }
  }

  Color _getDayColor(DateTime date) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    final stats = _dailyStats[dateKey];

    if (stats == null || stats['total'] == 0) {
      return Colors.grey[300]!; // No medication scheduled
    }

    final percentage = stats['taken']! / stats['total']!;
    if (percentage == 1.0) {
      return Colors.green; // All taken
    } else if (percentage > 0.5) {
      return Colors.orange; // Partially taken
    } else {
      return Colors.red; // Mostly missed
    }
  }

  Widget _buildCalendarDay(DateTime date) {
    final isSelected =
        _selectedDate != null &&
        date.day == _selectedDate!.day &&
        date.month == _selectedDate!.month &&
        date.year == _selectedDate!.year;

    final isToday =
        date.day == DateTime.now().day &&
        date.month == DateTime.now().month &&
        date.year == DateTime.now().year;

    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    final stats = _dailyStats[dateKey];

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedDate = date;
        });
      },
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.blue
              : (isToday ? Colors.green[100] : Colors.transparent),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isToday ? Colors.green : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              date.day.toString(),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (isToday ? Colors.green[800] : Colors.black87),
              ),
            ),
            if (stats != null && stats['total']! > 0)
              Container(
                margin: const EdgeInsets.only(top: 2),
                width: 20,
                height: 4,
                decoration: BoxDecoration(
                  color: _getDayColor(date),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendar() {
    final firstDayOfMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month,
      1,
    );
    final lastDayOfMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + 1,
      0,
    );
    final firstDayWeekday = firstDayOfMonth.weekday % 7;

    List<Widget> dayWidgets = [];

    // Add empty containers for days before the first day of month
    for (int i = 0; i < firstDayWeekday; i++) {
      dayWidgets.add(Container());
    }

    // Add days of the month
    for (int day = 1; day <= lastDayOfMonth.day; day++) {
      final date = DateTime(_selectedMonth.year, _selectedMonth.month, day);
      dayWidgets.add(_buildCalendarDay(date));
    }

    return Column(
      children: [
        // Month navigation
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () {
                setState(() {
                  _selectedMonth = DateTime(
                    _selectedMonth.year,
                    _selectedMonth.month - 1,
                  );
                  _selectedDate = null;
                });
                _loadMonthData();
              },
              icon: const Icon(Icons.chevron_left, size: 30),
            ),
            Text(
              DateFormat('MMMM yyyy', 'id').format(_selectedMonth),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            IconButton(
              onPressed: () {
                setState(() {
                  _selectedMonth = DateTime(
                    _selectedMonth.year,
                    _selectedMonth.month + 1,
                  );
                  _selectedDate = null;
                });
                _loadMonthData();
              },
              icon: const Icon(Icons.chevron_right, size: 30),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Days of week header
        Row(
          children: ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab']
              .map(
                (day) => Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),

        const SizedBox(height: 10),

        // Calendar grid
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: dayWidgets,
        ),
      ],
    );
  }

  Widget _buildLegend() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Keterangan:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildLegendItem(Colors.green, 'Semua diminum'),
                _buildLegendItem(Colors.orange, 'Sebagian'),
                _buildLegendItem(Colors.red, 'Banyak terlewat'),
                _buildLegendItem(Colors.grey[300]!, 'Tidak ada obat'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _buildDayDetails() {
    if (_selectedDate == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: Text(
              'Pilih tanggal untuk melihat detail',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      );
    }

    final dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate!);
    final dayLogs = _monthlyLogs[dateKey] ?? [];
    final stats = _dailyStats[dateKey];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  DateFormat('EEEE, dd MMMM yyyy', 'id').format(_selectedDate!),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (stats != null)
                  Text(
                    '${stats['taken']}/${stats['total']}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: stats['taken'] == stats['total']
                          ? Colors.green
                          : Colors.orange,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            if (dayLogs.isEmpty)
              const Text(
                'Tidak ada jadwal obat',
                style: TextStyle(color: Colors.grey),
              )
            else
              ...dayLogs.map((item) {
                final log = item['log'] as MedicationLog;
                final medication = item['medication'] as Medication;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: log.isTaken ? Colors.green[50] : Colors.red[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: log.isTaken
                          ? Colors.green[200]!
                          : Colors.red[200]!,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        log.isTaken ? Icons.check_circle : Icons.cancel,
                        color: log.isTaken ? Colors.green : Colors.red,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${log.scheduledTime} - ${medication.name}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              medication.dosage,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                            if (log.isTaken && log.takenTime != null)
                              Text(
                                'Diminum: ${DateFormat('HH:mm').format(log.takenTime!)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.green,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF4CAF50), Color(0xFF45a049)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(20.0),
                child: Text(
                  'Riwayat Minum Obat',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),

          // Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Calendar
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _buildCalendar(),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Legend
                  _buildLegend(),

                  const SizedBox(height: 16),

                  // Day details
                  _buildDayDetails(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
