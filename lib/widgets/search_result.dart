import '../models/food_product.dart';

class SearchResult {
  final List<FoodProduct> products;
  final bool isFromFallback;
  SearchResult({required this.products, this.isFromFallback = false});
}
