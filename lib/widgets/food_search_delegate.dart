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

  // Ключевой фикс: фьючер поиска живёт в notifier.
  // Его изменение перестраивает _buildSearchView сам,
  // без showSuggestions/showResults и без закрытия клавиатуры.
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
    // Enter: запускаем поиск сразу, минуя debounce.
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
      _searchNotifier.value = null;
      return _emptyState(context);
    }

    _debounce?.cancel();
    final currentQuery = query;

    if (_searchNotifier.value == null) {
      // Первый запрос в этой сессии — ищем сразу, без задержки.
      _debouncedQuery = currentQuery;
      _searchNotifier.value = _searchProducts(currentQuery);
    } else {
      _debounce = Timer(const Duration(milliseconds: 400), () {
        if (_debouncedQuery != currentQuery) {
          _debouncedQuery = currentQuery;
          _searchNotifier.value = _searchProducts(currentQuery);
        }
      });
    }

    return _buildSearchView(context);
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
    return ValueListenableBuilder<Future<SearchResult>?>(
      valueListenable: _searchNotifier,
      builder: (context, future, _) {
        if (future == null) {
          return _emptyState(context);
        }
        return FutureBuilder<SearchResult>(
          future: future,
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
      },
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
