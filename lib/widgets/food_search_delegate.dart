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
  Timer? _debounce;
  String _debouncedQuery = '';
  final ValueNotifier<Future<SearchResult>?> _searchNotifier =
      ValueNotifier<Future<SearchResult>?>(null);

  @override
  String get searchFieldLabel => 'Поиск продуктов...';

  @override
  ThemeData appBarTheme(BuildContext context) => Theme.of(context);

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => close(context, null));
  }

  @override
  Widget buildResults(BuildContext context) {
    if (query.isNotEmpty) {
      _debounce?.cancel();
      _debouncedQuery = query;
      _searchNotifier.value = _searchProducts(query);
    }
    return _buildSearchView(context);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.isEmpty) {
      _debouncedQuery = '';
      _searchNotifier.value = _loadRecentAndPopular();
      return _buildSearchView(context);
    }
    _debounce?.cancel();
    final currentQuery = query;
    if (_debouncedQuery != currentQuery) {
      _debouncedQuery = currentQuery;
      _searchNotifier.value = _searchProducts(currentQuery);
    }
    return _buildSearchView(context);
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
      recent = (await _db.getRecentProducts(limit: 10)).map(_fromUsage).toList();
    } catch (e) {
      print('[Search] getRecentProducts error: $e');
    }
    try {
      popular = (await _db.getPopularProducts(limit: 10)).map(_fromUsage).toList();
    } catch (e) {
      print('[Search] getPopularProducts error: $e');
    }
    return SearchResult(
        products: [], recentProducts: recent, popularProducts: popular);
  }

  Future<SearchResult> _searchProducts(String query) async {
    final List<FoodProduct> allProducts = [];
    
    // Поиск в локальной базе продуктов
    try {
      final available = await _localService.isDbAvailable();
      print('[Search] База продуктов доступна: $available');
      if (available) {
        final localResults = await _localService.searchProducts(query);
        print('[Search] Найдено в локальной БД: ${localResults.length}');
        allProducts.addAll(localResults);
      }
    } catch (e, stack) {
      print('❌ [Search] ОШИБКА поиска в локальной БД: $e');
      print('❌ [Search] StackTrace: $stack');
    }
    
    // Поиск среди ручных продуктов
    try {
      final manualResults = await _db.searchManualProducts(query);
      print('[Search] Найдено ручных продуктов: ${manualResults.length}');
      allProducts.addAll(manualResults);
    } catch (e) {
      print('[Search] searchManualProducts error: $e');
    }
    
    return SearchResult(products: allProducts);
  }

  Widget _buildSearchView(BuildContext context) {
    return ValueListenableBuilder<Future<SearchResult>?>(
      valueListenable: _searchNotifier,
      builder: (context, future, _) {
        if (future == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return FutureBuilder<SearchResult>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      'Ошибка загрузки списков:\n${snapshot.error}',
                      textAlign: TextAlign.center),
                ),
              );
            }
            final result = snapshot.data;
            if (result == null) return _buildEmptyView(context);
            if (result.products.isNotEmpty) return _buildResultsList(result.products);
            if (_debouncedQuery.isEmpty) return _buildRecentAndPopular(context, result);
            return _buildEmptyView(context);
          },
        );
      },
    );
  }

  Widget _buildRecentAndPopular(BuildContext context, SearchResult result) {
    final recent = result.recentProducts;
    final popular = result.popularProducts;
    if (recent.isEmpty && popular.isEmpty) return _buildEmptyView(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (recent.isNotEmpty) ...[
          Text('Последние', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...recent.map((p) => _buildProductTile(context, p)),
          const SizedBox(height: 16),
        ],
        if (popular.isNotEmpty) ...[
          Text('Популярные', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...popular.map((p) => _buildProductTile(context, p)),
        ],
      ],
    );
  }

  Widget _buildProductTile(BuildContext context, FoodProduct product) {
    final kcal = product.calories100g;
    final hasData = kcal != null && kcal > 0;
    final sub = hasData
        ? '${kcal.toStringAsFixed(0)} ккал · '
            'Б${(product.proteins100g ?? 0).toStringAsFixed(1)} '
            'Ж${(product.fats100g ?? 0).toStringAsFixed(1)} '
            'У${(product.carbs100g ?? 0).toStringAsFixed(1)}'
        : 'Нет данных КБЖУ';
    return ListTile(
      title: Text(product.name),
      subtitle: Text(sub,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      trailing: hasData
          ? Text('${kcal.toStringAsFixed(0)}',
              style: TextStyle(color: Colors.orange.shade700, fontSize: 12))
          : null,
      onTap: () => close(context, product),
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.search_off, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text('Списки пусты'),
        const SizedBox(height: 8),
        const Text('Добавьте продукты через поиск — они появятся здесь',
            style: TextStyle(color: Colors.grey)),
      ]),
    );
  }

  ListView _buildResultsList(List<FoodProduct> products) {
    return ListView.builder(
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        return ListTile(
          title: Text(product.name),
          subtitle: product.isManual
              ? Text('Ручной',
                  style: TextStyle(
                      color: Colors.deepPurple.shade400, fontSize: 12))
              : (product.brands != null && product.brands!.isNotEmpty
                  ? Text(product.brands!,
                      style: const TextStyle(color: Colors.grey, fontSize: 12))
                  : null),
          trailing:
              Text('${product.calories100g?.toStringAsFixed(0) ?? "?"} ккал'),
          onTap: () => close(context, product),
        );
      },
    );
  }
}
