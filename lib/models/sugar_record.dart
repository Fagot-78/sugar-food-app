class SugarRecord {
  final int? id;
  final DateTime dateTime;
  final double value;
  final String unit; // mmol/L или mg/dL
  final String context; // натощак, до еды, после еды, перед сном, другое
  final String? note;
  final DateTime updatedAt;
  final bool synced;

  SugarRecord({
    this.id,
    required this.dateTime,
    required this.value,
    required this.unit,
    required this.context,
    this.note,
    DateTime? updatedAt,
    this.synced = false,
  }) : updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
        'id': id,
        'date_time': dateTime.toIso8601String(),
        'value': value,
        'unit': unit,
        'context': context,
        'note': note,
        'updated_at': updatedAt.toIso8601String(),
        'synced': synced ? 1 : 0,
      };

  factory SugarRecord.fromMap(Map<String, dynamic> map) => SugarRecord(
        id: map['id'] as int?,
        dateTime: DateTime.parse(map['date_time'] as String),
        value: (map['value'] as num).toDouble(),
        unit: map['unit'] as String,
        context: map['context'] as String,
        note: map['note'] as String?,
        updatedAt: DateTime.parse(map['updated_at'] as String),
        synced: (map['synced'] as int?) == 1,
      );

  SugarRecord copyWith({
    int? id,
    DateTime? dateTime,
    double? value,
    String? unit,
    String? context,
    String? note,
    DateTime? updatedAt,
    bool? synced,
  }) =>
      SugarRecord(
        id: id ?? this.id,
        dateTime: dateTime ?? this.dateTime,
        value: value ?? this.value,
        unit: unit ?? this.unit,
        context: context ?? this.context,
        note: note ?? this.note,
        updatedAt: updatedAt ?? this.updatedAt,
        synced: synced ?? this.synced,
      );
}
