import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/food_product.dart';
import '../utils/app_logger.dart';

class LocalFoodService {
  static Database? _db;
  static const String _dbFileName = 'food_database.db';
  static const String _assetsDbPath = 'assets/food_database.db';

  Future<String> _dbPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return join(dir.path, _dbFileName);
  }

  Future<bool> isDbAvailable() async {
    final p = await _dbPath();
    final exists = File(p).existsSync();
    debugPrint('[LocalFoodService] isDbAvailable: $exists (path=$p)');
    return exists;
  }

  Future<int?> getDatabaseSizeMb() async {
    final p = await _dbPath();
    final f = File(p);
    if (await f.exists()) {
      return (await f.length()) ~/ (1024 * 1024);
    }
    return null;
  }

  Future<void> copyDatabaseFromAssets() async {
    final p = await _dbPath();
    if (await File(p).exists()) {
      debugPrint('[LocalFoodService] База уже существует');
      return;
    }
    debugPrint('[LocalFoodService] Копируем базу из assets...');
    try {
      final data = await rootBundle.load(_assetsDbPath);
      final bytes = data.buffer.asUint8List();
      await File(p).writeAsBytes(bytes);
      debugPrint('[LocalFoodService] База скопирована (${bytes.length} байт)');
    } catch (e) {
      debugPrint('[LocalFoodService] Ошибка копирования: $e');
      rethrow;
    }
  }

  Future<Database> _getDb() async {
    if (_db != null && _db!.isOpen) return _db!;
    final p = await _dbPath();
    debugPrint('[LocalFoodService] Открываем БД: $p');
    _db = await openDatabase(p, singleInstance: false);
    return _db!;
  }

  Future<List<FoodProduct>> searchProducts(String query) async {
    final q = query.trim();
    debugPrint('[LocalFoodService] searchProducts("$q")');
    if (q.isEmpty) return [];

    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT p.catalog_id, p.name, p.gi, p.category_id,
               u.cals, u.prot, u.fats, u.carb
        FROM products p
        JOIN units u ON p.catalog_id = u.catalog_id AND u.idx = 0
        WHERE p.name LIKE ?
        ORDER BY length(p.name), p.name
        LIMIT 50
      ''', ['%$q%']);
      debugPrint('[LocalFoodService] LIKE нашёл ${rows.length} продуктов');
      return rows.map((r) => FoodProduct.fromMap(r)).toList();
    } catch (e, stack) {
      debugPrint('[LocalFoodService] Ошибка поиска: $e');
      debugPrint('[LocalFoodService] Stack: $stack');
      return [];
    }
  }

  Future<FoodProduct?> getProductById(int id) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT p.catalog_id, p.name, p.gi, p.category_id,
               u.cals, u.prot, u.fats, u.carb
        FROM products p
        JOIN units u ON p.catalog_id = u.catalog_id AND u.idx = 0
        WHERE p.catalog_id = ?
      ''', [id]);
      if (rows.isEmpty) return null;
      return FoodProduct.fromMap(rows.first);
    } catch (e) {
      debugPrint('[LocalFoodService] getProductById error: $e');
      return null;
    }
  }

  /// Получить список единиц измерения продукта
  Future<List<Map<String, dynamic>>> getProductUnits(int catalogId) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT unit_id, name, cals, prot, fats, carb, idx, unit_type
        FROM units
        WHERE catalog_id = ?
        ORDER BY idx
      ''', [catalogId]);
      debugPrint('[LocalFoodService] getProductUnits($catalogId): ${rows.length} единиц');
      return rows;
    } catch (e) {
      debugPrint('[LocalFoodService] getProductUnits error: $e');
      return [];
    }
  }

  Future<List<FoodProduct>> getPopularProducts({int limit = 20}) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT p.catalog_id, p.name, p.gi, p.category_id,
               u.cals, u.prot, u.fats, u.carb
        FROM products p
        JOIN units u ON p.catalog_id = u.catalog_id AND u.idx = 0
        WHERE p.is_show = 1
        ORDER BY p.name
        LIMIT ?
      ''', [limit]);
      return rows.map((r) => FoodProduct.fromMap(r)).toList();
    } catch (e) {
      debugPrint('[LocalFoodService] getPopularProducts error: $e');
      return [];
    }
  }

  Future<List<FoodProduct>> getRecentProducts({int limit = 10}) async {
    return [];
  }

  Future<List<Map<String, dynamic>>> searchGrlsDrugs(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    try {
      final db = await _getDb();
      final tokens = q.toLowerCase().split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
      if (tokens.isEmpty) return [];
      final subqueries = tokens
          .map((_) => 'SELECT id FROM grls_drugs WHERE trade_name LIKE ? OR mnn LIKE ?')
          .join(' INTERSECT ');
      final params = tokens.expand((t) => ['%$t%', '%$t%']).toList();
      final results = await db.rawQuery('''
        SELECT id, trade_name, mnn, dosage_form, manufacturer, reg_number, owner
        FROM grls_drugs
        WHERE id IN ($subqueries)
        ORDER BY length(trade_name)
        LIMIT 50
      ''', params);
      return results;
    } catch (e) {
      debugPrint('[LocalFoodService] Ошибка поиска ГРЛС: $e');
      return [];
    }
  }

  Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
