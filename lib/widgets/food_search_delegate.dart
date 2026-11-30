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
    return IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => close(context, null));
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

  Future<SearchResult> _loadRecentAndPopular() async {
    final recent = await _db.getRecentProducts(limit: 10);
    final popular = await _db.getPopularProducts(limit: 10);

    final recentProducts = recent.map((m) => FoodProduct(
      name: m['product_name'] as String,
      isManual: false,
    )).toList();

    final popularProducts = popular.map((m) => FoodProduct(
      name: m['product_name'] as String,
      isManual: false,
    )).toList();

    return SearchResult(
      products: [],
      recentProducts: recentProducts,
      popularProducts: popularProducts,
    );
  }

  Future<SearchResult> _searchProducts(String query) async {
    final List<FoodProduct> allProducts = [];

    // 1. Локальная база продуктов
    try {
      final available = await _localService.isDbAvailable();
      if (available) {
        final products = await _localService.searchProducts(query);
        allProducts.addAll(products);
      }
    } catch (_) {}

    // 2. Ручные продукты из приложения
    try {
      final manualProducts = await _db.searchManualProducts(query);
      allProducts.addAll(manualProducts);
    } catch (_) {}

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
            final result = snapshot.data;
            if (result == null) {
              return _buildEmptyView(context);
            }
            
            // Если есть результаты поиска — показываем только их
            if (result.products.isNotEmpty) {
              return _buildResultsList(result.products);
            }
            
            // Если запрос пустой — показываем recent/popular
            if (_debouncedQuery.isEmpty) {
              return _buildRecentAndPopular(context, result);
            }
            
            // Если запрос есть, но ничего не найдено
            return _buildEmptyView(context);
          },
        );
      },
    );
  }

  Widget _buildRecentAndPopular(BuildContext context, SearchResult result) {
    final recent = result.recentProducts;
    final popular = result.popularProducts;
    
    // Объединяем без дубликатов (по имени)
    final seen = <String>{};
    final combined = <FoodProduct>[];
    
    for (final p in recent) {
      if (!seen.contains(p.name)) {
        seen.add(p.name);
        combined.add(p);
      }
    }
    for (final p in popular) {
      if (!seen.contains(p.name)) {
        seen.add(p.name);
        combined.add(p);
      }
    }

    if (combined.isEmpty) {
      return _buildEmptyView(context);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (recent.isNotEmpty) ...[
          Text('Последние', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...recent.take(10).map((p) => _buildProductTile(context, p)),
          const SizedBox(height: 16),
        ],
        if (popular.isNotEmpty) ...[
          Text('Популярные', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...popular.take(10).map((p) => _buildProductTile(context, p)),
        ],
      ],
    );
  }

  Widget _buildProductTile(BuildContext context, FoodProduct product) {
    return ListTile(
      title: Text(product.name),
      subtitle: product.isManual
          ? Text('Ручной', style: TextStyle(color: Colors.deepPurple.shade400, fontSize: 12))
          : null,
      onTap: () => close(context, product),
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.search_off, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text('Продукты не найдены локально'),
        const SizedBox(height: 8),
        const Text('Попробуйте другой запрос', style: TextStyle(color: Colors.grey)),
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
              ? Text('Ручной', style: TextStyle(color: Colors.deepPurple.shade400, fontSize: 12))
              : (product.brands != null && product.brands!.isNotEmpty
                  ? Text(product.brands!, style: const TextStyle(color: Colors.grey, fontSize: 12))
                  : null),
          trailing: Text('${product.calories100g?.toStringAsFixed(0) ?? "?"} ккал'),
          onTap: () => close(context, product),
        );
      },
    );
  }
}
