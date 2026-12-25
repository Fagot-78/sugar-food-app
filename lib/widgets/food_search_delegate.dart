import 'dart:async';
import 'package:flutter/material.dart';
import '../models/food_product.dart';
import '../services/local_food_service.dart';
import '../database/database_helper.dart';

class SearchResult {
  final List<FoodProduct> products;
  final List<FoodProduct> recentProducts;
  final List<FoodProduct> popularProducts;
  SearchResult({
    required this.products,
    this.recentProducts = const [],
    this.popularProducts = const [],
  });
}

class FoodSearchDelegate extends SearchDelegate<FoodProduct?> {
  final LocalFoodService _localService = LocalFoodService();
  final DatabaseHelper _db = DatabaseHelper.instance;

  @override
  String get searchFieldLabel => 'Поиск продуктов...';

  @override
  ThemeData appBarTheme(BuildContext context) => Theme.of(context);

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () {
            query = '';
            showSuggestions(context);
          },
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  FoodProduct _fromUsage(Map<String, dynamic> m) => FoodProduct(
        name: m['product_name'] as String,
        calories100g: (m['kcal'] as num?)?.toDouble(),
        proteins100g: (m['proteins'] as num?)?.toDouble(),
        fats100g: (m['fats'] as num?)?.toDouble(),
        carbs100g: (m['carbs'] as num?)?.toDouble(),
        sugar100g: (m['sugars'] as num?)?.toDouble(),
        isManual: false,
      );

  Future<SearchResult> _loadRecentAndPopular() async {
    List<FoodProduct> recent = [];
    List<FoodProduct> popular = [];
    try {
      recent =
          (await _db.getRecentProducts(limit: 10)).map(_fromUsage).toList();
    } catch (e) {
      debugPrint('[Search] getRecentProducts error: $e');
    }
    try {
      popular =
          (await _db.getPopularProducts(limit: 10)).map(_fromUsage).toList();
    } catch (e) {
      debugPrint('[Search] getPopularProducts error: $e');
    }
    return SearchResult(
      products: [],
      recentProducts: recent,
      popularProducts: popular,
    );
  }

  Future<SearchResult> _searchProducts(String query) async {
    final List<FoodProduct> allProducts = [];
    try {
      final available = await _localService.isDbAvailable();
      if (available) {
        final localResults = await _localService.searchProducts(query);
        allProducts.addAll(localResults);
        debugPrint('[Search] Найдено в локальной БД: ${localResults.length}');
      }
    } catch (e, stack) {
      debugPrint('[Search] Ошибка поиска в локальной БД: $e');
      debugPrint('[Search] Stack: $stack');
    }
    try {
      final manualResults = await _db.searchManualProducts(query);
      allProducts.addAll(manualResults);
      debugPrint('[Search] Найдено ручных продуктов: ${manualResults.length}');
    } catch (e) {
      debugPrint('[Search] searchManualProducts error: $e');
    }
    return SearchResult(products: allProducts);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty) {
      return FutureBuilder<SearchResult>(
        future: _loadRecentAndPopular(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Ошибка: ${snapshot.error}'));
          }
          final result = snapshot.data!;
          final recent = result.recentProducts;
          final popular = result.popularProducts;
          if (recent.isEmpty && popular.isEmpty) {
            return _buildEmptyView(context);
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (recent.isNotEmpty) ...[
                Text('Последние',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                ...recent.map((p) => _buildProductTile(context, p)),
                const SizedBox(height: 16),
              ],
              if (popular.isNotEmpty) ...[
                Text('Популярные',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                ...popular.map((p) => _buildProductTile(context, p)),
              ],
            ],
          );
        },
      );
    }
    return FutureBuilder<SearchResult>(
      future: _searchProducts(q),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Ошибка загрузки: ${snapshot.error}',
                  textAlign: TextAlign.center),
            ),
          );
        }
        final result = snapshot.data!;
        final products = result.products;
        if (products.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Ничего не найдено по запросу "$q"',
                style: const TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.builder(
          itemCount: products.length,
          itemBuilder: (context, index) {
            return _buildProductTile(context, products[index]);
          },
        );
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  /// Определяет цвет ГИ
  Color _getGiColor(int gi) {
    if (gi <= 55) return Colors.green;
    if (gi <= 70) return Colors.orange;
    return Colors.red;
  }

  /// Плитка продукта с брендом и обводкой ГИ по measured
  Widget _buildProductTile(BuildContext context, FoodProduct product) {
    final gi = product.gi;
    final giColor = gi != null ? _getGiColor(gi) : null;
    final isMeasured = product.giSource == 'measured';
    final hasBrand =
        product.brands != null && product.brands!.trim().isNotEmpty;

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                  // Если есть бренд — имя в 1 строку, иначе в 2. Итого не больше 2 строк.
                  maxLines: hasBrand ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (hasBrand)
                  Text(
                    product.brands!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                      height: 1.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (gi != null)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: giColor!.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
                // Обводка: тёмно-зелёная для measured, красная для остальных
                border: Border.all(
                  color: isMeasured
                      ? Colors.green.shade800
                      : Colors.red.shade400,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ГИ',
                    style: TextStyle(
                      color: isMeasured
                          ? Colors.green.shade800
                          : Colors.red.shade400,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$gi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isMeasured
                          ? Colors.green.shade900
                          : Colors.red.shade700,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          '${product.calories100g?.toStringAsFixed(0) ?? '0'} ккал · '
          'Б:${product.proteins100g?.toStringAsFixed(1) ?? '0'} '
          'Ж:${product.fats100g?.toStringAsFixed(1) ?? '0'} '
          'У:${product.carbs100g?.toStringAsFixed(1) ?? '0'}',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
      ),
      onTap: () => close(context, product),
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.search_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('Списки пусты'),
          const SizedBox(height: 8),
          const Text(
            'Добавьте продукты через поиск — они появятся здесь',
            style: TextStyle(color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
