class MedicationLog {
  final int? id;
  final int medicationId;
  final String scheduledTime;
  final DateTime scheduledDate;
  final DateTime? takenTime;
  final bool isTaken;

  MedicationLog({
    this.id,
    required this.medicationId,
    required this.scheduledTime,
    required this.scheduledDate,
    this.takenTime,
    this.isTaken = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medicationId': medicationId,
      'scheduledTime': scheduledTime,
      'scheduledDate': scheduledDate.millisecondsSinceEpoch,
      'takenTime': takenTime?.millisecondsSinceEpoch,
      'isTaken': isTaken ? 1 : 0,
    };
  }

  factory MedicationLog.fromMap(Map<String, dynamic> map) {
    return MedicationLog(
      id: map['id'],
      medicationId: map['medicationId'],
      scheduledTime: map['scheduledTime'],
      scheduledDate: DateTime.fromMillisecondsSinceEpoch(map['scheduledDate']),
      takenTime: map['takenTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['takenTime'])
          : null,
      isTaken: map['isTaken'] == 1,
    );
  }
}
