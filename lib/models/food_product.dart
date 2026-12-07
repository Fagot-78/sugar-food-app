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

  // Новые поля
  final String? countries;
  final String? ingredients;
  final String? categories;
  final double? fiber100g;
  final double? salt100g;
  final double? polyols100g;
  final double? sorbitol100g;
  final double? maltitol100g;
  final double? isomalt100g;
  final double? erythritol100g;
  final double? starch100g;
  final double? addedSugars100g;
  final double? sucrose100g;
  final double? glucose100g;
  final double? fructose100g;
  final double? lactose100g;
  final double? maltose100g;
  final double? maltodextrins100g;
  final String? servingSize;
  final double? servingQuantity;
  final String? states;
  final String? additives;
  final double? glycemicIndex;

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
    this.countries,
    this.ingredients,
    this.categories,
    this.fiber100g,
    this.salt100g,
    this.polyols100g,
    this.sorbitol100g,
    this.maltitol100g,
    this.isomalt100g,
    this.erythritol100g,
    this.starch100g,
    this.addedSugars100g,
    this.sucrose100g,
    this.glucose100g,
    this.fructose100g,
    this.lactose100g,
    this.maltose100g,
    this.maltodextrins100g,
    this.servingSize,
    this.servingQuantity,
    this.states,
    this.additives,
    this.glycemicIndex,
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
      countries: json['countries'] as String?,
      ingredients: json['ingredients'] as String?,
      categories: json['categories'] as String?,
      fiber100g: (json['fiber100g'] as num?)?.toDouble() ?? (json['fiber'] as num?)?.toDouble(),
      salt100g: (json['salt100g'] as num?)?.toDouble() ?? (json['salt'] as num?)?.toDouble(),
      polyols100g: (json['polyols100g'] as num?)?.toDouble() ?? (json['polyols'] as num?)?.toDouble(),
      sorbitol100g: (json['sorbitol100g'] as num?)?.toDouble() ?? (json['sorbitol'] as num?)?.toDouble(),
      maltitol100g: (json['maltitol100g'] as num?)?.toDouble() ?? (json['maltitol'] as num?)?.toDouble(),
      isomalt100g: (json['isomalt100g'] as num?)?.toDouble() ?? (json['isomalt'] as num?)?.toDouble(),
      erythritol100g: (json['erythritol100g'] as num?)?.toDouble() ?? (json['erythritol'] as num?)?.toDouble(),
      starch100g: (json['starch100g'] as num?)?.toDouble() ?? (json['starch'] as num?)?.toDouble(),
      addedSugars100g: (json['addedSugars100g'] as num?)?.toDouble() ?? (json['added_sugars'] as num?)?.toDouble(),
      sucrose100g: (json['sucrose100g'] as num?)?.toDouble() ?? (json['sucrose'] as num?)?.toDouble(),
      glucose100g: (json['glucose100g'] as num?)?.toDouble() ?? (json['glucose'] as num?)?.toDouble(),
      fructose100g: (json['fructose100g'] as num?)?.toDouble() ?? (json['fructose'] as num?)?.toDouble(),
      lactose100g: (json['lactose100g'] as num?)?.toDouble() ?? (json['lactose'] as num?)?.toDouble(),
      maltose100g: (json['maltose100g'] as num?)?.toDouble() ?? (json['maltose'] as num?)?.toDouble(),
      maltodextrins100g: (json['maltodextrins100g'] as num?)?.toDouble() ?? (json['maltodextrins'] as num?)?.toDouble(),
      servingSize: json['serving_size'] as String?,
      servingQuantity: (json['serving_quantity'] as num?)?.toDouble(),
      states: json['states'] as String?,
      additives: json['additives'] as String?,
      glycemicIndex: (json['glycemicIndex'] as num?)?.toDouble() ?? (json['glycemic_index'] as num?)?.toDouble(),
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
    if (countries != null) 'countries': countries,
    if (ingredients != null) 'ingredients': ingredients,
    if (categories != null) 'categories': categories,
    if (fiber100g != null) 'fiber100g': fiber100g,
    if (salt100g != null) 'salt100g': salt100g,
    if (polyols100g != null) 'polyols100g': polyols100g,
    if (sorbitol100g != null) 'sorbitol100g': sorbitol100g,
    if (maltitol100g != null) 'maltitol100g': maltitol100g,
    if (isomalt100g != null) 'isomalt100g': isomalt100g,
    if (erythritol100g != null) 'erythritol100g': erythritol100g,
    if (starch100g != null) 'starch100g': starch100g,
    if (addedSugars100g != null) 'addedSugars100g': addedSugars100g,
    if (sucrose100g != null) 'sucrose100g': sucrose100g,
    if (glucose100g != null) 'glucose100g': glucose100g,
    if (fructose100g != null) 'fructose100g': fructose100g,
    if (lactose100g != null) 'lactose100g': lactose100g,
    if (maltose100g != null) 'maltose100g': maltose100g,
    if (maltodextrins100g != null) 'maltodextrins100g': maltodextrins100g,
    if (servingSize != null) 'serving_size': servingSize,
    if (servingQuantity != null) 'serving_quantity': servingQuantity,
    if (states != null) 'states': states,
    if (additives != null) 'additives': additives,
    if (glycemicIndex != null) 'glycemic_index': glycemicIndex,
  };

  @override
  String toString() => 'FoodProduct($name, ${calories100g ?? 0} kcal/100g, brands=$brands)';
}
