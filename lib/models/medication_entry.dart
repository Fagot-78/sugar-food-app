class MedicationProductItem {
  final String productName;
  final String? mnn;
  final String? dosageForm;
  final double amount;
  final String unit;
  final String? dosage;
  final int? variantId;
  final String? doseText;
  final double? mgTotal;
  final String? baseUnit;
  final double? packSize;

  MedicationProductItem({
    required this.productName,
    this.mnn,
    this.dosageForm,
    required this.amount,
    required this.unit,
    this.dosage,
    this.variantId,
    this.doseText,
    this.mgTotal,
    this.baseUnit,
    this.packSize,
  });

  Map<String, dynamic> toMap() => {
        'product_name': productName,
        'mnn': mnn,
        'dosage_form': dosageForm,
        'amount': amount,
        'unit': unit,
        'dosage': dosage,
        'variant_id': variantId,
        'dose_text': doseText,
        'mg_total': mgTotal,
        'base_unit': baseUnit,
        'pack_size': packSize,
      };

  factory MedicationProductItem.fromMap(Map<String, dynamic> m) =>
      MedicationProductItem(
        productName: m['product_name'] as String,
        mnn: m['mnn'] as String?,
        dosageForm: m['dosage_form'] as String?,
        amount: (m['amount'] as num).toDouble(),
        unit: m['unit'] as String,
        dosage: m['dosage'] as String?,
        variantId: m['variant_id'] as int?,
        doseText: m['dose_text'] as String?,
        mgTotal: (m['mg_total'] as num?)?.toDouble(),
        baseUnit: m['base_unit'] as String?,
        packSize: (m['pack_size'] as num?)?.toDouble(),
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

/// Результат поиска лекарства — препарат + конкретный вариант.
class MedicationSearchResult {
  final int drugId;
  final String tradeName;
  final String? mnn;
  final int? variantId;
  final String label;
  final String? formKind;
  final String? baseUnit;
  final double? doseValue;
  final String? doseUnit;
  final String? doseText;
  final double? dosePerValue;
  final String? dosePerUnit;
  final bool doseConvertible;
  final bool isCombo;
  final double? packSize;
  final String? packUnit;
  final int? rx;
  final bool requiresReconst;
  final String parseStatus;

  MedicationSearchResult({
    required this.drugId,
    required this.tradeName,
    this.mnn,
    this.variantId,
    required this.label,
    this.formKind,
    this.baseUnit,
    this.doseValue,
    this.doseUnit,
    this.doseText,
    this.dosePerValue,
    this.dosePerUnit,
    this.doseConvertible = false,
    this.isCombo = false,
    this.packSize,
    this.packUnit,
    this.rx,
    this.requiresReconst = false,
    required this.parseStatus,
  });

  double? calcMg(double amount) {
    if (!doseConvertible || doseValue == null) return null;
    final dv = doseValue!;
    final dpv = dosePerValue ?? 1.0;
    final effectiveAmount = (packUnit != null && packSize != null)
        ? amount * packSize!
        : amount;
    return effectiveAmount * dv / dpv;
  }
}
