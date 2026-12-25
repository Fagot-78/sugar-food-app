import 'dart:convert';

class MealProductItem {
  final String productName;
  final double? calories100g;
  final double? proteins100g;
  final double? fats100g;
  final double? carbs100g;
  final double? sugar100g;
  final double? gnPer100g;
  final double weightG;

  MealProductItem({
    required this.productName,
    this.calories100g,
    this.proteins100g,
    this.fats100g,
    this.carbs100g,
    this.sugar100g,
    this.gnPer100g,
    required this.weightG,
  });

  double get calories => (calories100g ?? 0) * weightG / 100;
  double get proteins => (proteins100g ?? 0) * weightG / 100;
  double get fats => (fats100g ?? 0) * weightG / 100;
  double get carbs => (carbs100g ?? 0) * weightG / 100;
  double get sugar => (sugar100g ?? 0) * weightG / 100;
  double get gn => (gnPer100g ?? 0) * weightG / 100;

  Map<String, dynamic> toMap() => {
        'product_name': productName,
        'calories100g': calories100g,
        'proteins100g': proteins100g,
        'fats100g': fats100g,
        'carbs100g': carbs100g,
        'sugar100g': sugar100g,
        'gn_per_100g': gnPer100g,
        'weight_g': weightG,
      };

  factory MealProductItem.fromMap(Map<String, dynamic> m) => MealProductItem(
        productName: m['product_name'] as String,
        calories100g: (m['calories100g'] as num?)?.toDouble(),
        proteins100g: (m['proteins100g'] as num?)?.toDouble(),
        fats100g: (m['fats100g'] as num?)?.toDouble(),
        carbs100g: (m['carbs100g'] as num?)?.toDouble(),
        sugar100g: (m['sugar100g'] as num?)?.toDouble(),
        gnPer100g: (m['gn_per_100g'] as num?)?.toDouble(),
        weightG: (m['weight_g'] as num).toDouble(),
      );
}

class MealEntry {
  final int? id;
  final DateTime dateTime;
  final String mealType;
  final List<MealProductItem> items;
  final DateTime createdAt;

  MealEntry({
    this.id,
    required this.dateTime,
    required this.mealType,
    required this.items,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  double get totalCalories => items.fold(0.0, (s, i) => s + i.calories);
  double get totalProteins => items.fold(0.0, (s, i) => s + i.proteins);
  double get totalFats => items.fold(0.0, (s, i) => s + i.fats);
  double get totalCarbs => items.fold(0.0, (s, i) => s + i.carbs);
  double get totalSugar => items.fold(0.0, (s, i) => s + i.sugar);
  double get totalGn => items.fold(0.0, (s, i) => s + i.gn);

  Map<String, dynamic> toMap() => {
        'id': id,
        'date_time': dateTime.toIso8601String(),
        'meal_type': mealType,
        'items_json': jsonEncode(items.map((i) => i.toMap()).toList()),
        'created_at': createdAt.toIso8601String(),
      };

  factory MealEntry.fromMap(Map<String, dynamic> map) {
    final raw = map['items_json'];
    List<MealProductItem> items = [];
    if (raw is String) {
      items = (jsonDecode(raw) as List)
          .map((j) => MealProductItem.fromMap(j as Map<String, dynamic>))
          .toList();
    } else if (raw is List) {
      items = raw
          .map((j) => MealProductItem.fromMap(j as Map<String, dynamic>))
          .toList();
    }
    return MealEntry(
      id: map['id'] as int?,
      dateTime: DateTime.parse(map['date_time'] as String),
      mealType: map['meal_type'] as String,
      items: items,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
