import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/food_product.dart';
import '../config.dart';
class LocalFoodService {
  static Database? _productsDb;
  static const String _dbFileName = 'products.db';
  static const String _serverUrl = AppConfig.productsDbUrl;

  Future<bool> isDbAvailable() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);
    return File(dbPath).existsSync();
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

    final compressed = await File(gzPath).readAsBytes();
    final decompressed = gzip.decode(compressed);
    await File(dbPath).writeAsBytes(decompressed);
    await File(gzPath).delete();

    await closeDatabase();
  }

  Future<Database> _openProductsDb() async {
    if (_productsDb?.isOpen == true) return _productsDb!;

    final dir = await getApplicationDocumentsDirectory();
    final dbPath = join(dir.path, _dbFileName);

    _productsDb = await openDatabase(dbPath, readOnly: true);
    return _productsDb!;
  }

  Future<void> closeDatabase() async {
    if (_productsDb?.isOpen == true) {
      await _productsDb!.close();
    }
    _productsDb = null;
  }

  /// ВАЖНО: ошибки НЕ глотаются — они пробрасываются наружу,
  /// чтобы UI показал настоящую причину.
  Future<List<FoodProduct>> searchProducts(String query) async {
    if (query.trim().isEmpty) return [];

    final db = await _openProductsDb();
    final q = '%${query.toLowerCase()}%';
    final prefix = '${query.toLowerCase()}%';

    final results = await db.rawQuery('''
      SELECT code, name, brands, kcal, proteins, fats,
             carbs, sugars, fiber, salt
      FROM products
      WHERE lower(name) LIKE ? OR lower(brands) LIKE ?
      ORDER BY
        CASE WHEN lower(name) LIKE ? THEN 0 ELSE 1 END,
        length(name)
      LIMIT 50
    ''', [q, q, prefix]);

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
