class FoodProduct {
  final int? id;
  final String name;
  final String? barcode;
  final double? calories100g;
  final double? proteins100g;
  final double? fats100g;
  final double? carbs100g;
  final double? sugar100g;
  final String? brands;
  final bool isManual;
  final Map<String, dynamic>? raw;

  FoodProduct({
    this.id,
    required this.name,
    this.barcode,
    this.calories100g,
    this.proteins100g,
    this.fats100g,
    this.carbs100g,
    this.sugar100g,
    this.brands,
    this.isManual = false,
    this.raw,
  });

  factory FoodProduct.fromJson(Map<String, dynamic> json) {
    return FoodProduct(
      id: json['id'] as int?,
      name: json['name'] as String? ?? json['product_name'] as String? ?? '',
      barcode: json['barcode'] as String? ?? json['code'] as String?,
      calories100g: (json['calories100g'] as num?)?.toDouble() ??
          (json['kcal'] as num?)?.toDouble() ??
          (json['energy-kcal_100g'] as num?)?.toDouble(),
      proteins100g: (json['proteins100g'] as num?)?.toDouble() ??
          (json['proteins'] as num?)?.toDouble() ??
          (json['proteins_100g'] as num?)?.toDouble(),
      fats100g: (json['fats100g'] as num?)?.toDouble() ??
          (json['fats'] as num?)?.toDouble() ??
          (json['fat_100g'] as num?)?.toDouble(),
      carbs100g: (json['carbs100g'] as num?)?.toDouble() ??
          (json['carbs'] as num?)?.toDouble() ??
          (json['carbohydrates_100g'] as num?)?.toDouble(),
      sugar100g: (json['sugar100g'] as num?)?.toDouble() ??
          (json['sugars'] as num?)?.toDouble() ??
          (json['sugars_100g'] as num?)?.toDouble(),
      brands: json['brands'] as String?,
      isManual: json['is_manual'] == 1 || json['isManual'] == true,
      raw: json,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        if (barcode != null) 'barcode': barcode,
        if (calories100g != null) 'calories100g': calories100g,
        if (proteins100g != null) 'proteins100g': proteins100g,
        if (fats100g != null) 'fats100g': fats100g,
        if (carbs100g != null) 'carbs100g': carbs100g,
        if (sugar100g != null) 'sugar100g': sugar100g,
        if (brands != null) 'brands': brands,
        'is_manual': isManual ? 1 : 0,
      };

  @override
  String toString() => 'FoodProduct($name, ${calories100g ?? 0} kcal/100g, brands=$brands)';
}
