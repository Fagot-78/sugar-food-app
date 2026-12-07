import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/food_product.dart';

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

    // 1. Скачиваем .gz файл потоково (не в память)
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

    // 2. Удаляем старую базу если есть
    final dbFile = File(dbPath);
    if (await dbFile.exists()) await dbFile.delete();

    // 3. Распаковываем через системный gunzip (потоково, без нагрузки на RAM)
    final gunzipResult = await Process.run('gunzip', ['-f', gzPath]);
    if (gunzipResult.exitCode != 0) {
      throw Exception('Ошибка распаковки: ${gunzipResult.stderr}');
    }

    // 4. Закрываем старое соединение с БД
    await closeDatabase();
  }

  Future<Database> _openProductsDb() async {
    if (_productsDb?.isOpen == true) return _productsDb!;
    final dir = await getApplicationDocumentsDirectory();
    _productsDb = await openDatabase(join(dir.path, _dbFileName), readOnly: true);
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

  Future<List<FoodProduct>> searchProducts(String query) async {
    if (query.trim().isEmpty) return [];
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
    return results.map((m) => FoodProduct(
      name: m['name'] as String? ?? 'Неизвестно',
      barcode: m['code'] as String?,
      calories100g: (m['kcal'] as num?)?.toDouble(),
      proteins100g: (m['proteins'] as num?)?.toDouble(),
      fats100g: (m['fats'] as num?)?.toDouble(),
      carbs100g: (m['carbs'] as num?)?.toDouble(),
      sugar100g: (m['sugars'] as num?)?.toDouble(),
      brands: m['brands'] as String?,
      countries: m['countries'] as String?,
      ingredients: m['ingredients'] as String?,
      categories: m['categories'] as String?,
      fiber100g: (m['fiber'] as num?)?.toDouble(),
      salt100g: (m['salt'] as num?)?.toDouble(),
      polyols100g: (m['polyols'] as num?)?.toDouble(),
      sorbitol100g: (m['sorbitol'] as num?)?.toDouble(),
      maltitol100g: (m['maltitol'] as num?)?.toDouble(),
      isomalt100g: (m['isomalt'] as num?)?.toDouble(),
      erythritol100g: (m['erythritol'] as num?)?.toDouble(),
      starch100g: (m['starch'] as num?)?.toDouble(),
      addedSugars100g: (m['added_sugars'] as num?)?.toDouble(),
      sucrose100g: (m['sucrose'] as num?)?.toDouble(),
      glucose100g: (m['glucose'] as num?)?.toDouble(),
      fructose100g: (m['fructose'] as num?)?.toDouble(),
      lactose100g: (m['lactose'] as num?)?.toDouble(),
      maltose100g: (m['maltose'] as num?)?.toDouble(),
      maltodextrins100g: (m['maltodextrins'] as num?)?.toDouble(),
      servingSize: m['serving_size'] as String?,
      servingQuantity: (m['serving_quantity'] as num?)?.toDouble(),
      states: m['states'] as String?,
      additives: m['additives'] as String?,
      glycemicIndex: (m['glycemic_index'] as num?)?.toDouble(),
    )).toList();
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
