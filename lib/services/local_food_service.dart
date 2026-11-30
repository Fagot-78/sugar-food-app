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

  /// Проверяет, доступна ли локальная база данных
  Future<bool> isDbAvailable() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);
    return File(dbPath).existsSync();
  }

  /// Скачивает базу данных с сервера
  Future<void> downloadDatabase({Function(double)? onProgress}) async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);
    final gzPath = '$dbPath.gz';

    // Скачиваем файл
    final request = http.Request('GET', Uri.parse(_serverUrl));
    final response = await request.send();

    if (response.statusCode != 200) {
      throw Exception('Ошибка загрузки: ${response.statusCode}');
    }

    final totalBytes = response.contentLength ?? 0;
    int receivedBytes = 0;
    final file = File(gzPath);
    final sink = file.openWrite();

    await response.stream.forEach((chunk) {
      sink.add(chunk);
      receivedBytes += chunk.length;
      if (onProgress != null && totalBytes > 0) {
        onProgress(receivedBytes / totalBytes);
      }
    });

    await sink.close();

    // Распаковываем gzip
    final gzFile = File(gzPath);
    final dbFile = File(dbPath);
    
    final compressed = await gzFile.readAsBytes();
    final decompressed = gzip.decode(compressed);
    await dbFile.writeAsBytes(decompressed);

    // Удаляем временный .gz файл
    await gzFile.delete();

    // Закрываем старое подключение к базе, если было
    await closeDatabase();
  }

  /// Открывает подключение к базе данных продуктов
  Future<Database> _openProductsDb() async {
    if (_productsDb?.isOpen == true) return _productsDb!;

    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);

    _productsDb = await openDatabase(
      dbPath,
      readOnly: true,
    );

    return _productsDb!;
  }

  /// Закрывает подключение к базе
  Future<void> closeDatabase() async {
    if (_productsDb?.isOpen == true) {
      await _productsDb!.close();
    }
    _productsDb = null;
  }

  /// Ищет продукты по названию или бренду
  Future<List<FoodProduct>> searchProducts(String query) async {
    if (query.trim().isEmpty) return [];

    try {
      final db = await _openProductsDb();

      // Используем FTS5 для полнотекстового поиска
      final results = await db.rawQuery('''
        SELECT p.code, p.name, p.brands, p.kcal, p.proteins, p.fats, 
               p.carbs, p.sugars, p.fiber, p.salt
        FROM products p
        JOIN products_fts fts ON p.rowid = fts.rowid
        WHERE products_fts MATCH ?
        LIMIT 50
      ''', ['$query*']);

      return results.map((m) => FoodProduct(
        name: m['name'] as String? ?? 'Неизвестно',
        barcode: m['code'] as String?,
        calories100g: (m['kcal'] as num?)?.toDouble(),
        proteins100g: (m['proteins'] as num?)?.toDouble(),
        fats100g: (m['fats'] as num?)?.toDouble(),
        carbs100g: (m['carbs'] as num?)?.toDouble(),
        sugar100g: (m['sugars'] as num?)?.toDouble(),
        brands: m['brands'] as String?,
      )).toList();
    } catch (e) {
      print('Ошибка поиска: $e');
      return [];
    }
  }

  /// Проверяет размер базы данных
  Future<int?> getDatabaseSizeMb() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);
    final file = File(dbPath);
    if (await file.exists()) {
      return (await file.length()) ~/ (1024 * 1024);
    }
    return null;
  }
}
