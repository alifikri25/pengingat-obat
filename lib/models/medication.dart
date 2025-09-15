class Medication {
  final int? id;
  final String name;
  final String dosage;
  final String time1;
  final String? time2;
  final String? time3;
  final String? imagePath;
  final DateTime createdAt;
  final int totalStock;
  final int currentStock;
  final DateTime? stockFinishDate;

  Medication({
    this.id,
    required this.name,
    required this.dosage,
    required this.time1,
    this.time2,
    this.time3,
    this.imagePath,
    required this.createdAt,
    required this.totalStock,
    required this.currentStock,
    this.stockFinishDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'time1': time1,
      'time2': time2,
      'time3': time3,
      'imagePath': imagePath,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'totalStock': totalStock,
      'currentStock': currentStock,
      'stockFinishDate': stockFinishDate?.millisecondsSinceEpoch,
    };
  }

  factory Medication.fromMap(Map<String, dynamic> map) {
    return Medication(
      id: map['id'],
      name: map['name'],
      dosage: map['dosage'],
      time1: map['time1'],
      time2: map['time2'],
      time3: map['time3'],
      imagePath: map['imagePath'],
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt']),
      totalStock: map['totalStock'] ?? 0,
      currentStock: map['currentStock'] ?? 0,
      stockFinishDate: map['stockFinishDate'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['stockFinishDate'])
          : null,
    );
  }

  List<String> getAllValidTimes() {
    List<String> times = [time1];
    if (time2 != null && time2!.isNotEmpty) times.add(time2!);
    if (time3 != null && time3!.isNotEmpty) times.add(time3!);
    return times;
  }

  int getFrequency() {
    int count = 1;
    if (time2 != null && time2!.isNotEmpty) count++;
    if (time3 != null && time3!.isNotEmpty) count++;
    return count;
  }

  int getDaysRemaining() {
    if (currentStock <= 0) return 0;
    return (currentStock / getFrequency()).floor();
  }

  DateTime? calculateFinishDate() {
    if (currentStock <= 0) return null;
    final daysRemaining = getDaysRemaining();
    final remainingPills = currentStock % getFrequency();

    if (remainingPills > 0) {
      return DateTime.now().add(Duration(days: daysRemaining + 1));
    } else {
      return DateTime.now().add(Duration(days: daysRemaining));
    }
  }

  bool isStockLow() {
    final daysRemaining = getDaysRemaining();
    return daysRemaining <= 3 && currentStock > 0;
  }

  bool isStockEmpty() {
    return currentStock <= 0;
  }

  String getStockStatus() {
    if (isStockEmpty()) return 'Habis';
    if (isStockLow()) return 'Menipis';
    return 'Cukup';
  }

  Medication decreaseStock() {
    return Medication(
      id: id,
      name: name,
      dosage: dosage,
      time1: time1,
      time2: time2,
      time3: time3,
      imagePath: imagePath,
      createdAt: createdAt,
      totalStock: totalStock,
      currentStock: currentStock > 0 ? currentStock - 1 : 0,
      stockFinishDate: stockFinishDate,
    );
  }

  String getTimeLabel(int index) {
    int frequency = getFrequency();

    switch (frequency) {
      case 1:
        return 'Sekali';
      case 2:
        return index == 0 ? 'Pagi' : 'Sore';
      case 3:
        return index == 0
            ? 'Pagi'
            : index == 1
            ? 'Siang'
            : 'Malam';
      default:
        return 'Waktu ${index + 1}';
    }
  }

  @override
  String toString() {
    return 'Medication{id: $id, name: $name, stock: $currentStock/$totalStock, days: ${getDaysRemaining()}}';
  }
}
