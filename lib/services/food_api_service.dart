import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/food_product.dart';
import 'package:flutter/foundation.dart';

class SearchResult {
  final List<FoodProduct> products;
  final bool isFromFallback;

  SearchResult({required this.products, this.isFromFallback = false});
}

class SearchProgress {
  final String message;
  final bool isActive;

  SearchProgress({this.message = '', this.isActive = false});
}

class FoodApiService {
  static const String _baseUrl = 'https://world.openfoodfacts.org';
  static FoodApiService? _instance;
  factory FoodApiService() => _instance ??= FoodApiService._();
  FoodApiService._();

  final Map<String, List<FoodProduct>> _cache = {};
  final Map<String, Timer> _debounceTimers = {};
  final Map<String, List<FoodProduct>> _retryCache = {};
  Timer? _requestTimer;
  bool _isCancelled = false;

  void cancel() {
    _isCancelled = true;
    _requestTimer?.cancel();
    for (final t in _debounceTimers.values) t.cancel();
    _debounceTimers.clear();
  }

  Future<bool> get _isEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('off_api_enabled') ?? true;
  }

  Future<SearchResult> searchProducts(
    String query, {
    ValueNotifier<SearchProgress>? progressNotifier,
  }) async {
    _isCancelled = false;
    progressNotifier?.value = SearchProgress(
      message: 'Поиск: $query',
      isActive: true,
    );

    if (query.length < 2) {
      return SearchResult(products: []);
    }

    final enabled = await _isEnabled;
    if (!enabled) {
      return SearchResult(products: []);
    }

    final normalizedQuery = query.toLowerCase().trim();
    if (_cache.containsKey(normalizedQuery)) {
      return SearchResult(products: _cache[normalizedQuery]!);
    }

    return _fetchWithRetry(query, normalizedQuery, progressNotifier);
  }

  Future<SearchResult> _fetchWithRetry(
    String query,
    String normalizedQuery,
    ValueNotifier<SearchProgress>? progressNotifier,
  ) async {
    const maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      if (_isCancelled) return SearchResult(products: []);

      try {
        final uri = Uri.parse(
          '$_baseUrl/cgi/search.pl?search_terms=${Uri.encodeComponent(query)}&json=1&page_size=20',
        );
        final response = await http
            .get(uri)
            .timeout(const Duration(seconds: 10));

        if (_isCancelled) return SearchResult(products: []);

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final products = data['products'] as List? ?? [];
          final results = products
              .map((p) => FoodProduct.fromJson(p as Map<String, dynamic>))
              .where((p) => p.name.isNotEmpty)
              .toList();
          _cache[normalizedQuery] = results;
          return SearchResult(products: results);
        }
      } catch (_) {}

      if (attempt < maxRetries) {
        progressNotifier?.value = SearchProgress(
          message: 'Ошибка, попытка $attempt/$maxRetries...',
          isActive: true,
        );
        await Future.delayed(Duration(seconds: 2 * attempt));
      }
    }

    if (_retryCache.containsKey(normalizedQuery)) {
      return SearchResult(
        products: _retryCache[normalizedQuery]!,
        isFromFallback: true,
      );
    }

    return SearchResult(products: []);
  }
}
