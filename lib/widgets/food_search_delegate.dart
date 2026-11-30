import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/food_product.dart';
import '../services/food_api_service.dart';
import '../services/local_food_service.dart';
import '../database/database_helper.dart';

class FoodSearchDelegate extends SearchDelegate<FoodProduct?> {
  final FoodApiService _apiService = FoodApiService();
  final LocalFoodService _localService = LocalFoodService();
  final DatabaseHelper _db = DatabaseHelper.instance;
  Timer? _debounce;
  String _debouncedQuery = '';
  int _buildVersion = 0;
  final ValueNotifier<SearchProgress> _progressNotifier =
      ValueNotifier(SearchProgress());
  Future<SearchResult>? _searchFuture;

  @override
  String get searchFieldLabel => '\u041f\u043e\u0438\u0441\u043a \u043f\u0440\u043e\u0434\u0443\u043a\u0442\u043e\u0432...';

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
    // FIX: Force fresh search when Enter pressed
    if (query.isNotEmpty) {
      _debouncedQuery = ''; // reset to force re-search
      _searchFuture = _searchProducts(query);
      showSuggestions(context);
    }
    return const Center(child: Text('\u041d\u0430\u0436\u043c\u0438\u0442\u0435 \u043d\u0430 \u043f\u0440\u043e\u0434\u0443\u043a\u0442 \u0434\u043b\u044f \u0432\u044b\u0431\u043e\u0440\u0430'));
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.isEmpty) {
      _debouncedQuery = '';
      return _emptyState(context);
    }

    _debounce?.cancel();
    final currentQuery = query;
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (_debouncedQuery != currentQuery) {
        _debouncedQuery = currentQuery;
        _buildVersion++;
        _apiService.cancel();
        _searchFuture = _searchProducts(_debouncedQuery);
        showSuggestions(context);
      }
    });

    // Show spinner if query changed but debounce hasn't fired yet
    if (_debouncedQuery != query) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('\u041f\u043e\u0438\u0441\u043a...'),
        ]),
      );
    }

    // Show search view with existing future
    return _buildSearchView(context);
  }

  Future<SearchResult> _searchProducts(String query) async {
    final List<FoodProduct> allProducts = [];

    // 1. Search local downloaded database
    try {
      final available = await _localService.isDbAvailable();
      if (available) {
        final products = await _localService.searchProducts(query);
        allProducts.addAll(products);
      }
    } catch (_) {}

    // 2. Search manual products from app database
    try {
      final manualMaps = await _db.searchManualProducts(query);
      for (final m in manualMaps) {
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

    if (allProducts.isNotEmpty) {
      return SearchResult(products: allProducts);
    }

    // 3. Check if OFF is disabled
    try {
      final prefs = await SharedPreferences.getInstance();
      final offEnabled = prefs.getBool('off_api_enabled') ?? true;
      if (!offEnabled) {
        return SearchResult(products: []);
      }
    } catch (_) {}

    // 4. Fallback to API
    return _apiService.searchProducts(query, progressNotifier: _progressNotifier);
  }

  Widget _buildSearchView(BuildContext context) {
    return ValueListenableBuilder<SearchProgress>(
      valueListenable: _progressNotifier,
      builder: (context, progress, _) {
        if (progress.isActive) {
          return _buildProgressView(context, progress);
        }
        return FutureBuilder<SearchResult>(
          future: _searchFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _buildErrorView(context);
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

  Widget _buildProgressView(BuildContext context, SearchProgress progress) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(progress.message, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () {
            _apiService.cancel();
            _progressNotifier.value = SearchProgress();
            _searchFuture = Future.value(SearchResult(products: []));
            showSuggestions(context);
          },
          icon: const Icon(Icons.cancel),
          label: const Text('\u041e\u0442\u043c\u0435\u043d\u0438\u0442\u044c'),
        ),
      ]),
    );
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.search_off, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text('\u041f\u0440\u043e\u0434\u0443\u043a\u0442\u044b \u043d\u0435 \u043d\u0430\u0439\u0434\u0435\u043d\u044b'),
      ]),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.cloud_off, size: 64, color: Colors.orange),
        const SizedBox(height: 16),
        const Text('\u0421\u0435\u0440\u0432\u0438\u0441 Open Food Facts \u043d\u0435\u0434\u043e\u0441\u0442\u0443\u043f\u0435\u043d'),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: () {
            _searchFuture = _searchProducts(_debouncedQuery);
            showSuggestions(context);
          },
          icon: const Icon(Icons.refresh),
          label: const Text('\u041f\u043e\u0432\u0442\u043e\u0440\u0438\u0442\u044c'),
        ),
      ]),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.restaurant, size: 64, color: Colors.grey),
        const SizedBox(height: 16),
        const Text('\u041d\u0430\u0439\u0434\u0438\u0442\u0435 \u043f\u0440\u043e\u0434\u0443\u043a\u0442 \u043f\u043e \u043d\u0430\u0437\u0432\u0430\u043d\u0438\u044e'),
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
              ? Text('\u0420\u0443\u0447\u043d\u043e\u0439', style: TextStyle(color: Colors.deepPurple.shade400, fontSize: 12))
              : (product.brands != null && product.brands!.isNotEmpty
                  ? Text(product.brands!, style: const TextStyle(color: Colors.grey, fontSize: 12))
                  : null),
          trailing: Text('${product.calories100g?.toStringAsFixed(0) ?? "?"} \u043a\u043a\u0430\u043b'),
          onTap: () => close(context, product),
        );
      },
    );
  }
}

