import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../models/medication.dart';
import '../database/database_helper.dart';
import '../services/notification_service.dart';

class AddMedicationScreen extends StatefulWidget {
  final VoidCallback? onMedicationAdded;

  const AddMedicationScreen({Key? key, this.onMedicationAdded})
    : super(key: key);

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _dosageController = TextEditingController();
  final _stockController = TextEditingController();

  int _frequency = 3;

  TimeOfDay _time1 = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _time2 = const TimeOfDay(hour: 13, minute: 0);
  TimeOfDay _time3 = const TimeOfDay(hour: 20, minute: 0);

  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();
  final DatabaseHelper _dbHelper = DatabaseHelper();

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, size: 30),
                title: const Text('Ambil Foto', style: TextStyle(fontSize: 18)),
                onTap: () async {
                  Navigator.pop(context);
                  final XFile? image = await _picker.pickImage(
                    source: ImageSource.camera,
                  );
                  if (image != null) {
                    setState(() {
                      _selectedImage = File(image.path);
                    });
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, size: 30),
                title: const Text(
                  'Pilih dari Galeri',
                  style: TextStyle(fontSize: 18),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final XFile? image = await _picker.pickImage(
                    source: ImageSource.gallery,
                  );
                  if (image != null) {
                    setState(() {
                      _selectedImage = File(image.path);
                    });
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _selectTime(int timeNumber) async {
    TimeOfDay currentTime;
    switch (timeNumber) {
      case 1:
        currentTime = _time1;
        break;
      case 2:
        currentTime = _time2;
        break;
      case 3:
        currentTime = _time3;
        break;
      default:
        currentTime = _time1;
    }

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: currentTime,
    );

    if (picked != null) {
      setState(() {
        switch (timeNumber) {
          case 1:
            _time1 = picked;
            break;
          case 2:
            _time2 = picked;
            break;
          case 3:
            _time3 = picked;
            break;
        }
      });
    }
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  String _getTimeLabel(int timeNumber) {
    switch (_frequency) {
      case 1:
        return 'Sekali';
      case 2:
        return timeNumber == 1 ? 'Pagi' : 'Sore';
      case 3:
        return timeNumber == 1
            ? 'Pagi'
            : timeNumber == 2
            ? 'Siang'
            : 'Malam';
      default:
        return 'Waktu $timeNumber';
    }
  }

  void _updateFrequency(int newFrequency) {
    setState(() {
      _frequency = newFrequency;

      switch (newFrequency) {
        case 1:
          _time1 = const TimeOfDay(hour: 8, minute: 0);
          break;
        case 2:
          _time1 = const TimeOfDay(hour: 8, minute: 0);
          _time2 = const TimeOfDay(hour: 18, minute: 0);
          break;
        case 3:
          _time1 = const TimeOfDay(hour: 8, minute: 0);
          _time2 = const TimeOfDay(hour: 13, minute: 0);
          _time3 = const TimeOfDay(hour: 20, minute: 0);
          break;
      }
    });
  }

  int _calculateDaysFromStock() {
    final stock = int.tryParse(_stockController.text.trim()) ?? 0;
    if (stock <= 0) return 0;
    return (stock / _frequency).floor();
  }

  Widget _buildStockInfo() {
    final stock = int.tryParse(_stockController.text.trim()) ?? 0;
    if (stock <= 0) return const SizedBox.shrink();

    final days = _calculateDaysFromStock();
    final remaining = stock % _frequency;

    String info;
    Color infoColor = Colors.blue;

    if (remaining > 0) {
      info = 'Obat akan habis dalam $days hari + ${remaining} dosis';
    } else {
      info = 'Obat akan habis dalam $days hari';
    }

    if (days <= 3) {
      infoColor = Colors.orange;
      info += ' (Stok akan segera habis!)';
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: infoColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: infoColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            days <= 3 ? Icons.warning : Icons.info,
            color: infoColor,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              info,
              style: TextStyle(
                color: infoColor,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveMedication() async {
    if (_formKey.currentState!.validate()) {
      final stock = int.tryParse(_stockController.text.trim()) ?? 0;

      final medication = Medication(
        name: _nameController.text.trim(),
        dosage: _dosageController.text.trim(),
        time1: _formatTime(_time1),
        time2: _frequency >= 2 ? _formatTime(_time2) : null,
        time3: _frequency >= 3 ? _formatTime(_time3) : null,
        imagePath: _selectedImage?.path,
        createdAt: DateTime.now(),
        totalStock: stock,
        currentStock: stock,
      );

      try {
        await _dbHelper.insertMedication(medication);
        await NotificationService.scheduleAllMedicationReminders();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Obat berhasil ditambahkan! Notifikasi telah dijadwalkan untuk ${_calculateDaysFromStock()} hari ke depan.',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
            ),
          );

          if (widget.onMedicationAdded != null) {
            widget.onMedicationAdded!();
          }

          _clearForm();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  void _clearForm() {
    _nameController.clear();
    _dosageController.clear();
    _stockController.clear();
    setState(() {
      _selectedImage = null;
      _frequency = 3;
      _time1 = const TimeOfDay(hour: 8, minute: 0);
      _time2 = const TimeOfDay(hour: 13, minute: 0);
      _time3 = const TimeOfDay(hour: 20, minute: 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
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
            child: const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(20.0),
                child: Text(
                  'Tambah Obat Baru',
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
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nama Obat',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _nameController,
                      decoration: InputDecoration(
                        hintText: 'Contoh: Paracetamol',
                        hintStyle: TextStyle(color: Colors.grey[400]),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.grey),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.green),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 15,
                        ),
                      ),
                      style: const TextStyle(fontSize: 16),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Nama obat harus diisi';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Dosis & Petunjuk',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _dosageController,
                      decoration: InputDecoration(
                        hintText: 'Contoh: 1 tablet sesudah makan',
                        hintStyle: TextStyle(color: Colors.grey[400]),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.grey),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.green),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 15,
                        ),
                      ),
                      style: const TextStyle(fontSize: 16),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Dosis harus diisi';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Jumlah Stok (butir/tablet)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _stockController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: 'Contoh: 10',
                        hintStyle: TextStyle(color: Colors.grey[400]),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.grey),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Colors.green),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 15,
                        ),
                      ),
                      style: const TextStyle(fontSize: 16),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Jumlah stok harus diisi';
                        }
                        final stock = int.tryParse(value.trim());
                        if (stock == null || stock <= 0) {
                          return 'Stok harus berupa angka positif';
                        }
                        return null;
                      },
                      onChanged: (value) {
                        setState(() {});
                      },
                    ),
                    _buildStockInfo(),
                    const SizedBox(height: 20),
                    const Text(
                      'Frekuensi Minum',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildFrequencyOption(1, '1x sehari'),
                          ),
                          Container(
                            width: 1,
                            height: 50,
                            color: Colors.grey[300],
                          ),
                          Expanded(
                            child: _buildFrequencyOption(2, '2x sehari'),
                          ),
                          Container(
                            width: 1,
                            height: 50,
                            color: Colors.grey[300],
                          ),
                          Expanded(
                            child: _buildFrequencyOption(3, '3x sehari'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Waktu Minum (${_frequency}x sehari)',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildTimeSelectors(),
                    const SizedBox(height: 20),
                    const Text(
                      'Foto Obat',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: _pickImage,
                      child: Container(
                        height: 120,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.grey[100],
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: _selectedImage != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  _selectedImage!,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo,
                                    size: 40,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Tap untuk tambah foto',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saveMedication,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Simpan Obat',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrequencyOption(int frequency, String label) {
    bool isSelected = _frequency == frequency;

    BorderRadius borderRadius;
    if (frequency == 1) {
      borderRadius = const BorderRadius.only(
        topLeft: Radius.circular(10),
        bottomLeft: Radius.circular(10),
      );
    } else if (frequency == 3) {
      borderRadius = const BorderRadius.only(
        topRight: Radius.circular(10),
        bottomRight: Radius.circular(10),
      );
    } else {
      borderRadius = BorderRadius.zero;
    }

    return GestureDetector(
      onTap: () {
        _updateFrequency(frequency);
        setState(() {});
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: isSelected ? Colors.green : Colors.white,
          borderRadius: borderRadius,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : Colors.black87,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildTimeSelectors() {
    switch (_frequency) {
      case 1:
        return _buildSingleTimeSelector();
      case 2:
        return _buildDoubleTimeSelector();
      case 3:
      default:
        return _buildTripleTimeSelector();
    }
  }

  Widget _buildSingleTimeSelector() {
    return Center(
      child: SizedBox(
        width: 120,
        child: _buildTimeButton(_getTimeLabel(1), _time1, () => _selectTime(1)),
      ),
    );
  }

  Widget _buildDoubleTimeSelector() {
    return Row(
      children: [
        Expanded(
          child: _buildTimeButton(
            _getTimeLabel(1),
            _time1,
            () => _selectTime(1),
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: _buildTimeButton(
            _getTimeLabel(2),
            _time2,
            () => _selectTime(2),
          ),
        ),
      ],
    );
  }

  Widget _buildTripleTimeSelector() {
    return Row(
      children: [
        Expanded(
          child: _buildTimeButton(
            _getTimeLabel(1),
            _time1,
            () => _selectTime(1),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildTimeButton(
            _getTimeLabel(2),
            _time2,
            () => _selectTime(2),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildTimeButton(
            _getTimeLabel(3),
            _time3,
            () => _selectTime(3),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeButton(String label, TimeOfDay time, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey[300]!),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              spreadRadius: 1,
              blurRadius: 3,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              _formatTime(time),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
