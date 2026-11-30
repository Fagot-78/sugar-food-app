import '../models/food_product.dart';

class LocalFoodService {
  Future<bool> isDbAvailable() async {
    return false;
  }

  Future<List<FoodProduct>> searchProducts(String query) async {
    return [];
  }
}
