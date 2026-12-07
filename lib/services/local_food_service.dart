import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/food_product.dart';
import '../utils/app_logger.dart';

class LocalFoodService {
  static Database? _productsDb;
  static const String _dbFileName = 'products.db';
  static const String _serverUrl = 'http://192.168.1.92:8888/products.db.gz';

  Future<bool> isDbAvailable() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(join(dir.path, _dbFileName)).existsSync();
  }

  Future<void> downloadDatabase({Function(double)? onProgress}) async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);
    final gzPath = '$dbPath.gz';

    final request = http.Request('GET', Uri.parse(_serverUrl));
    final response = await request.send();
    if (response.statusCode != 200) {
      throw Exception('Ошибка загрузки: ${response.statusCode}');
    }

    final totalBytes = response.contentLength ?? 0;
    int receivedBytes = 0;
    final sink = File(gzPath).openWrite();
    await for (final chunk in response.stream) {
      sink.add(chunk);
      receivedBytes += chunk.length;
      if (onProgress != null && totalBytes > 0) {
        onProgress(receivedBytes / totalBytes);
      }
    }
    await sink.close();

    final dbFile = File(dbPath);
    if (await dbFile.exists()) await dbFile.delete();

    final gunzipResult = await Process.run('gunzip', ['-f', gzPath]);
    if (gunzipResult.exitCode != 0) {
      throw Exception('Ошибка распаковки: ${gunzipResult.stderr}');
    }

    await closeDatabase();
    await AppLogger.log('✅ База продуктов успешно загружена и распакована', level: 'SUCCESS');
  }

  Future<Database> _openProductsDb() async {
    if (_productsDb?.isOpen == true) return _productsDb!;
    final dir = await getApplicationDocumentsDirectory();
    final path = join(dir.path, _dbFileName);
    _productsDb = await openDatabase(path, readOnly: true);
    
    try {
      final cols = await _productsDb!.rawQuery('PRAGMA table_info(products)');
      await AppLogger.log('БД открыта. Колонки products: ${cols.map((c) => c['name']).join(', ')}');
    } catch (e) {
      await AppLogger.log('Ошибка чтения схемы БД: $e', level: 'ERROR');
    }
    
    return _productsDb!;
  }

  Future<void> closeDatabase() async {
    if (_productsDb?.isOpen == true) await _productsDb!.close();
    _productsDb = null;
  }

  List<String> _tokenize(String query) {
    final regex = RegExp(r'[а-яёa-z0-9]+');
    return regex
        .allMatches(query.toLowerCase())
        .map((m) => m.group(0)!)
        .where((w) => w.length >= 2)
        .toList();
  }

  double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) {
      final cleaned = value.replaceAll(',', '.').trim();
      return cleaned.isEmpty ? null : double.tryParse(cleaned);
    }
    return null;
  }

  Future<List<FoodProduct>> searchProducts(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final db = await _openProductsDb();
      final tokens = _tokenize(query);
      if (tokens.isEmpty) return [];

      final subqueries = tokens
          .map((_) => 'SELECT product_id FROM product_words INDEXED BY idx_word WHERE word LIKE ?')
          .join(' INTERSECT ');
      final params = tokens.map((t) => '$t%').toList();

      final results = await db.rawQuery('''
        SELECT p.code, p.name, p.brands, p.countries,
        p.kcal, p.proteins, p.fats, p.carbs, p.sugars, p.fiber, p.salt,
        p.ingredients, p.categories,
        p.polyols, p.sorbitol, p.maltitol, p.isomalt, p.erythritol,
        p.starch, p.added_sugars,
        p.sucrose, p.glucose, p.fructose, p.lactose, p.maltose, p.maltodextrins,
        p.serving_size, p.serving_quantity,
        p.states, p.additives, p.glycemic_index
        FROM products p
        WHERE p.rowid IN ($subqueries)
        ORDER BY length(p.name)
        LIMIT 50
      ''', params);

      await AppLogger.log('✅ Поиск "$query": найдено ${results.length} продуктов', level: 'SUCCESS');

      return results.map((m) => FoodProduct(
        name: m['name'] as String? ?? 'Неизвестно',
        barcode: m['code'] as String?,
        calories100g: _parseDouble(m['kcal']),
        proteins100g: _parseDouble(m['proteins']),
        fats100g: _parseDouble(m['fats']),
        carbs100g: _parseDouble(m['carbs']),
        sugar100g: _parseDouble(m['sugars']),
        brands: m['brands'] as String?,
        countries: m['countries'] as String?,
        ingredients: m['ingredients'] as String?,
        categories: m['categories'] as String?,
        fiber100g: _parseDouble(m['fiber']),
        salt100g: _parseDouble(m['salt']),
        polyols100g: _parseDouble(m['polyols']),
        sorbitol100g: _parseDouble(m['sorbitol']),
        maltitol100g: _parseDouble(m['maltitol']),
        isomalt100g: _parseDouble(m['isomalt']),
        erythritol100g: _parseDouble(m['erythritol']),
        starch100g: _parseDouble(m['starch']),
        addedSugars100g: _parseDouble(m['added_sugars']),
        sucrose100g: _parseDouble(m['sucrose']),
        glucose100g: _parseDouble(m['glucose']),
        fructose100g: _parseDouble(m['fructose']),
        lactose100g: _parseDouble(m['lactose']),
        maltose100g: _parseDouble(m['maltose']),
        maltodextrins100g: _parseDouble(m['maltodextrins']),
        servingSize: m['serving_size'] as String?,
        servingQuantity: _parseDouble(m['serving_quantity']),
        states: m['states'] as String?,
        additives: m['additives'] as String?,
        glycemicIndex: _parseDouble(m['glycemic_index']),
      )).toList();
    } catch (e, stackTrace) {
      await AppLogger.log('❌ ОШИБКА ПОИСКА "$query": $e\n$stackTrace', level: 'ERROR');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> searchGrlsDrugs(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final db = await _openProductsDb();
      final tokens = _tokenize(query);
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
      await AppLogger.log('Ошибка поиска ГРЛС: $e', level: 'ERROR');
      return [];
    }
  }

  Future<int?> getDatabaseSizeMb() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(join(dir.path, _dbFileName));
    if (await file.exists()) {
      return (await file.length()) ~/ (1024 * 1024);
    }
    return null;
  }
}
