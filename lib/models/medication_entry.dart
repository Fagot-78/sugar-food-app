class MedicationProductItem {
  final String productName;
  final String? mnn;
  final String? dosageForm;
  final double amount;
  final String unit;
  final String? dosage;

  MedicationProductItem({
    required this.productName,
    this.mnn,
    this.dosageForm,
    required this.amount,
    required this.unit,
    this.dosage,
  });

  Map<String, dynamic> toMap() => {
    'product_name': productName,
    'mnn': mnn,
    'dosage_form': dosageForm,
    'amount': amount,
    'unit': unit,
    'dosage': dosage,
  };

  factory MedicationProductItem.fromMap(Map<String, dynamic> m) =>
      MedicationProductItem(
        productName: m['product_name'] as String,
        mnn: m['mnn'] as String?,
        dosageForm: m['dosage_form'] as String?,
        amount: (m['amount'] as num).toDouble(),
        unit: m['unit'] as String,
        dosage: m['dosage'] as String?,
      );
}

class MedicationEntry {
  final int? id;
  final DateTime dateTime;
  final List<MedicationProductItem> items;
  final DateTime createdAt;

  MedicationEntry({
    this.id,
    required this.dateTime,
    required this.items,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'id': id,
    'date_time': dateTime.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
  };

  factory MedicationEntry.fromMap(Map<String, dynamic> map) {
    return MedicationEntry(
      id: map['id'] as int?,
      dateTime: DateTime.parse(map['date_time'] as String),
      items: [],
      createdAt: DateTime.parse(map['created_at'] as String? ?? DateTime.now().toIso8601String()),
    );
  }
}
