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
  final int? gi;
  final String? giSource;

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
    this.gi,
    this.giSource,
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
      fiber100g: (json['fiber100g'] as num?)?.toDouble() ??
          (json['fiber'] as num?)?.toDouble(),
      salt100g: (json['salt100g'] as num?)?.toDouble() ??
          (json['salt'] as num?)?.toDouble(),
      polyols100g: (json['polyols100g'] as num?)?.toDouble() ??
          (json['polyols'] as num?)?.toDouble(),
      sorbitol100g: (json['sorbitol100g'] as num?)?.toDouble() ??
          (json['sorbitol'] as num?)?.toDouble(),
      maltitol100g: (json['maltitol100g'] as num?)?.toDouble() ??
          (json['maltitol'] as num?)?.toDouble(),
      isomalt100g: (json['isomalt100g'] as num?)?.toDouble() ??
          (json['isomalt'] as num?)?.toDouble(),
      erythritol100g: (json['erythritol100g'] as num?)?.toDouble() ??
          (json['erythritol'] as num?)?.toDouble(),
      starch100g: (json['starch100g'] as num?)?.toDouble() ??
          (json['starch'] as num?)?.toDouble(),
      addedSugars100g: (json['addedSugars100g'] as num?)?.toDouble() ??
          (json['added_sugars'] as num?)?.toDouble(),
      sucrose100g: (json['sucrose100g'] as num?)?.toDouble() ??
          (json['sucrose'] as num?)?.toDouble(),
      glucose100g: (json['glucose100g'] as num?)?.toDouble() ??
          (json['glucose'] as num?)?.toDouble(),
      fructose100g: (json['fructose100g'] as num?)?.toDouble() ??
          (json['fructose'] as num?)?.toDouble(),
      lactose100g: (json['lactose100g'] as num?)?.toDouble() ??
          (json['lactose'] as num?)?.toDouble(),
      maltose100g: (json['maltose100g'] as num?)?.toDouble() ??
          (json['maltose'] as num?)?.toDouble(),
      maltodextrins100g: (json['maltodextrins100g'] as num?)?.toDouble() ??
          (json['maltodextrins'] as num?)?.toDouble(),
      servingSize: json['serving_size'] as String?,
      servingQuantity: (json['serving_quantity'] as num?)?.toDouble(),
      states: json['states'] as String?,
      additives: json['additives'] as String?,
      glycemicIndex: (json['glycemicIndex'] as num?)?.toDouble() ??
          (json['glycemic_index'] as num?)?.toDouble(),
      gi: json['gi'] as int?,
      giSource: json['gi_source'] as String?,
    );
  }

  factory FoodProduct.fromMap(Map<String, dynamic> map) {
    return FoodProduct(
      id: map['catalog_id'] as int?,
      name: (map['name'] as String?)?.trim() ?? 'Без названия',
      calories100g: _toDouble(map['cals']),
      proteins100g: _toDouble(map['prot']),
      fats100g: _toDouble(map['fats']),
      carbs100g: _toDouble(map['carb']),
      sugar100g: _toDouble(map['sugar']),
      brands: map['brands'] as String?,
      gi: map['gi'] as int?,
      giSource: map['gi_source'] as String?,
    );
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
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
        if (maltodextrins100g != null)
          'maltodextrins100g': maltodextrins100g,
        if (servingSize != null) 'serving_size': servingSize,
        if (servingQuantity != null) 'serving_quantity': servingQuantity,
        if (states != null) 'states': states,
        if (additives != null) 'additives': additives,
        if (glycemicIndex != null) 'glycemic_index': glycemicIndex,
        if (gi != null) 'gi': gi,
        if (giSource != null) 'gi_source': giSource,
      };

  FoodProduct copyWith({
    int? id,
    String? name,
    String? barcode,
    double? calories100g,
    double? proteins100g,
    double? fats100g,
    double? carbs100g,
    double? sugar100g,
    String? brands,
    bool? isManual,
    Map<String, dynamic>? raw,
    String? countries,
    String? ingredients,
    String? categories,
    double? fiber100g,
    double? salt100g,
    double? polyols100g,
    double? sorbitol100g,
    double? maltitol100g,
    double? isomalt100g,
    double? erythritol100g,
    double? starch100g,
    double? addedSugars100g,
    double? sucrose100g,
    double? glucose100g,
    double? fructose100g,
    double? lactose100g,
    double? maltose100g,
    double? maltodextrins100g,
    String? servingSize,
    double? servingQuantity,
    String? states,
    String? additives,
    double? glycemicIndex,
    int? gi,
    String? giSource,
  }) =>
      FoodProduct(
        id: id ?? this.id,
        name: name ?? this.name,
        barcode: barcode ?? this.barcode,
        calories100g: calories100g ?? this.calories100g,
        proteins100g: proteins100g ?? this.proteins100g,
        fats100g: fats100g ?? this.fats100g,
        carbs100g: carbs100g ?? this.carbs100g,
        sugar100g: sugar100g ?? this.sugar100g,
        brands: brands ?? this.brands,
        isManual: isManual ?? this.isManual,
        raw: raw ?? this.raw,
        countries: countries ?? this.countries,
        ingredients: ingredients ?? this.ingredients,
        categories: categories ?? this.categories,
        fiber100g: fiber100g ?? this.fiber100g,
        salt100g: salt100g ?? this.salt100g,
        polyols100g: polyols100g ?? this.polyols100g,
        sorbitol100g: sorbitol100g ?? this.sorbitol100g,
        maltitol100g: maltitol100g ?? this.maltitol100g,
        isomalt100g: isomalt100g ?? this.isomalt100g,
        erythritol100g: erythritol100g ?? this.erythritol100g,
        starch100g: starch100g ?? this.starch100g,
        addedSugars100g: addedSugars100g ?? this.addedSugars100g,
        sucrose100g: sucrose100g ?? this.sucrose100g,
        glucose100g: glucose100g ?? this.glucose100g,
        fructose100g: fructose100g ?? this.fructose100g,
        lactose100g: lactose100g ?? this.lactose100g,
        maltose100g: maltose100g ?? this.maltose100g,
        maltodextrins100g: maltodextrins100g ?? this.maltodextrins100g,
        servingSize: servingSize ?? this.servingSize,
        servingQuantity: servingQuantity ?? this.servingQuantity,
        states: states ?? this.states,
        additives: additives ?? this.additives,
        glycemicIndex: glycemicIndex ?? this.glycemicIndex,
        gi: gi ?? this.gi,
        giSource: giSource ?? this.giSource,
      );

  @override
  String toString() =>
      'FoodProduct($name, ${calories100g ?? 0} kcal/100g, brands=$brands, gi=$gi)';
}
