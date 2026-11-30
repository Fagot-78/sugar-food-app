import 'dart:async';
import 'package:flutter/material.dart';
import '../models/food_product.dart';
import '../services/local_food_service.dart';
import '../database/database_helper.dart';

class SearchResult {
  final List<FoodProduct> products;
  SearchResult({required this.products});
}

class FoodSearchDelegate extends SearchDelegate<FoodProduct?> {
  final LocalFoodService _localService = LocalFoodService();
  final DatabaseHelper _db = DatabaseHelper.instance;
  Timer? _debounce;
  String _debouncedQuery = '';
  Future<SearchResult>? _searchFuture;
  String _lastError = '';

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
    // Enter нажат: выполняем поиск СРАЗУ, без debounce, и показываем
    // тот же вид, что и при наборе текста. Никаких showSuggestions.
    if (query.isNotEmpty && _debouncedQuery != query) {
      _debouncedQuery = query;
      _searchFuture = _searchProducts(query);
    }
    return _buildSearchView(context);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.isEmpty) {
      _debouncedQuery = '';
      return _emptyState(context);
    }

    _debounce?.cancel();
    final currentQuery = query;
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (_debouncedQuery != currentQuery) {
        _debouncedQuery = currentQuery;
        _searchFuture = _searchProducts(currentQuery);
        if (context is BuildContext) {
          showResults(context);
        }
      }
    });

    if (_debouncedQuery != query) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Поиск...'),
        ]),
      );
    }

    return _buildSearchView(context);
  }

  Future<SearchResult> _searchProducts(String query) async {
    final List<FoodProduct> allProducts = [];
    _lastError = '';

    // 1. Локальная база продуктов
    try {
      final available = await _localService.isDbAvailable();
      if (!available) {
        _lastError = 'База не установлена. Загрузите её в Настройках.';
      } else {
        final products = await _localService.searchProducts(query);
        allProducts.addAll(products);
      }
    } catch (e) {
      _lastError = 'Локальная база: $e';
    }

    // 2. Ручные продукты из приложения
    try {
      final manualProducts = await _db.searchManualProducts(query);
      for (final m in manualProducts) {
        allProducts.add(FoodProduct(
          name: m.name,
          calories100g: m.calories100g,
          proteins100g: m.proteins100g,
          fats100g: m.fats100g,
          carbs100g: m.carbs100g,
          sugar100g: m.sugar100g,
          isManual: true,
        ));
      }
    } catch (_) {}

    return SearchResult(products: allProducts);
  }

  Widget _buildSearchView(BuildContext context) {
    return FutureBuilder<SearchResult>(
      future: _searchFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final result = snapshot.data;
        if (result == null || result.products.isEmpty) {
          return _buildEmptyView(context);
        }
        return _buildResultsList(result.products);
      },
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.search_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('Продукты не найдены локально'),
          if (_lastError.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _lastError,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.restaurant, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text('Найдите продукт по названию'),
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
