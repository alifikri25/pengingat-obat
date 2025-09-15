import 'package:flutter/material.dart';
import '../models/medication.dart';
import '../database/database_helper.dart';
import '../services/notification_service.dart';

class StockManagementDialog extends StatefulWidget {
  final Medication medication;
  final VoidCallback onStockUpdated;

  const StockManagementDialog({
    Key? key,
    required this.medication,
    required this.onStockUpdated,
  }) : super(key: key);

  @override
  State<StockManagementDialog> createState() => _StockManagementDialogState();

  static Future<void> show(
    BuildContext context,
    Medication medication,
    VoidCallback onStockUpdated,
  ) {
    return showDialog(
      context: context,
      builder: (context) => StockManagementDialog(
        medication: medication,
        onStockUpdated: onStockUpdated,
      ),
    );
  }
}

class _StockManagementDialogState extends State<StockManagementDialog> {
  final _stockController = TextEditingController();
  final DatabaseHelper _dbHelper = DatabaseHelper();
  bool _isLoading = false;

  @override
  void dispose() {
    _stockController.dispose();
    super.dispose();
  }

  int _calculateDaysFromStock(int newStock) {
    if (newStock <= 0) return 0;
    return (newStock / widget.medication.getFrequency()).floor();
  }

  Widget _buildStockPreview() {
    final newStock = int.tryParse(_stockController.text.trim()) ?? 0;
    if (newStock <= 0) return const SizedBox.shrink();

    final days = _calculateDaysFromStock(newStock);
    final remaining = newStock % widget.medication.getFrequency();

    String info;
    Color infoColor = Colors.blue;

    if (remaining > 0) {
      info = 'Stok baru akan habis dalam $days hari + $remaining dosis';
    } else {
      info = 'Stok baru akan habis dalam $days hari';
    }

    if (days <= 3) {
      infoColor = Colors.orange;
      info += '\n(Perlu beli lagi segera!)';
    } else if (days <= 7) {
      infoColor = Colors.amber;
    } else {
      infoColor = Colors.green;
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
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
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateStock() async {
    final newStock = int.tryParse(_stockController.text.trim());
    if (newStock == null || newStock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Masukkan jumlah stok yang valid'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final updatedMedication = Medication(
        id: widget.medication.id,
        name: widget.medication.name,
        dosage: widget.medication.dosage,
        time1: widget.medication.time1,
        time2: widget.medication.time2,
        time3: widget.medication.time3,
        imagePath: widget.medication.imagePath,
        createdAt: widget.medication.createdAt,
        totalStock: widget.medication.totalStock + newStock,
        currentStock: widget.medication.currentStock + newStock,
        stockFinishDate: widget.medication.stockFinishDate,
      );

      await _dbHelper.updateMedication(updatedMedication);
      await NotificationService.scheduleAllMedicationReminders();

      if (mounted) {
        Navigator.of(context).pop();
        widget.onStockUpdated();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Stok ${widget.medication.name} berhasil ditambahkan! Notifikasi telah dijadwalkan ulang.',
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal update stok: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            widget.medication.isStockEmpty()
                ? Icons.add_shopping_cart
                : Icons.inventory,
            color: Colors.green,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.medication.isStockEmpty()
                  ? 'Beli Obat Lagi'
                  : 'Tambah Stok',
              style: const TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.medication.name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.medication.isStockEmpty()
                  ? Colors.red.withOpacity(0.1)
                  : Colors.orange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.medication.isStockEmpty()
                    ? Colors.red.withOpacity(0.3)
                    : Colors.orange.withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  widget.medication.isStockEmpty()
                      ? Icons.error
                      : Icons.warning,
                  color: widget.medication.isStockEmpty()
                      ? Colors.red
                      : Colors.orange,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Stok saat ini: ${widget.medication.currentStock}/${widget.medication.totalStock} butir',
                    style: TextStyle(
                      color: widget.medication.isStockEmpty()
                          ? Colors.red
                          : Colors.orange,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Jumlah stok baru (butir/tablet):',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _stockController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: 'Contoh: 30',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Colors.green),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            onChanged: (value) {
              setState(() {});
            },
          ),
          _buildStockPreview(),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _updateStock,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text('Update Stok'),
        ),
      ],
    );
  }
}
