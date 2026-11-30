import 'dart:convert';
import 'food_product.dart';

class FoodEntry {
  final int? id;
  final DateTime dateTime;
  final FoodProduct product;
  final double grams;
  final DateTime updatedAt;
  final bool synced;

  FoodEntry({
    this.id,
    required this.dateTime,
    required this.product,
    required this.grams,
    DateTime? updatedAt,
    this.synced = false,
  }) : updatedAt = updatedAt ?? DateTime.now();

  double get calories => (product.calories100g ?? 0) * grams / 100;
  double get proteins => (product.proteins100g ?? 0) * grams / 100;
  double get fats => (product.fats100g ?? 0) * grams / 100;
  double get carbs => (product.carbs100g ?? 0) * grams / 100;
  double get sugar => (product.sugar100g ?? 0) * grams / 100;

  Map<String, dynamic> toMap() => {
        'id': id,
        'date_time': dateTime.toIso8601String(),
        'product_json': product.toJson(),
        'grams': grams,
        'updated_at': updatedAt.toIso8601String(),
        'synced': synced ? 1 : 0,
      };

  factory FoodEntry.fromMap(Map<String, dynamic> map) {
    FoodProduct parsedProduct;
    final rawJson = map['product_json'];
    if (rawJson is String && rawJson.isNotEmpty) {
      parsedProduct = FoodProduct.fromJson(
          jsonDecode(rawJson) as Map<String, dynamic>);
    } else if (rawJson is Map<String, dynamic>) {
      parsedProduct = FoodProduct.fromJson(rawJson);
    } else {
      parsedProduct = FoodProduct(name: '');
    }
    return FoodEntry(
      id: map['id'] as int?,
      dateTime: DateTime.parse(map['date_time'] as String),
      product: parsedProduct,
      grams: (map['grams'] as num).toDouble(),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      synced: (map['synced'] as int?) == 1,
    );
  }

  FoodEntry copyWith({
    int? id,
    DateTime? dateTime,
    FoodProduct? product,
    double? grams,
    DateTime? updatedAt,
    bool? synced,
  }) =>
      FoodEntry(
        id: id ?? this.id,
        dateTime: dateTime ?? this.dateTime,
        product: product ?? this.product,
        grams: grams ?? this.grams,
        updatedAt: updatedAt ?? this.updatedAt,
        synced: synced ?? this.synced,
      );
}