import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/food_product.dart';
import '../models/medication_entry.dart';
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
        SELECT p.catalog_id, p.name, p.gi, p.gi_source, p.brands, p.category_id,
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
        SELECT p.catalog_id, p.name, p.gi, p.gi_source, p.brands, p.category_id,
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

  Future<List<Map<String, dynamic>>> getProductUnitsByName(String name) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery(
        'SELECT catalog_id FROM products WHERE name = ? LIMIT 1',
        [name],
      );
      if (rows.isEmpty) return [];
      return getProductUnits(rows.first['catalog_id'] as int);
    } catch (e) {
      debugPrint('[LocalFoodService] getProductUnitsByName error: $e');
      return [];
    }
  }

  /// ГН на 100 г по catalog_id (из units.idx=0)
  Future<double?> getGnPer100g(int catalogId) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery(
        'SELECT gn FROM units WHERE catalog_id = ? AND idx = 0',
        [catalogId],
      );
      if (rows.isEmpty) return null;
      return (rows.first['gn'] as num?)?.toDouble();
    } catch (e) {
      debugPrint('[LocalFoodService] getGnPer100g error: $e');
      return null;
    }
  }

  /// ГН на 100 г по имени продукта (для продуктов из "последних"/"популярных")
  Future<double?> getGnPer100gByName(String name) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT u.gn FROM units u
        JOIN products p ON p.catalog_id = u.catalog_id
        WHERE p.name = ? AND u.idx = 0
      ''', [name]);
      if (rows.isEmpty) return null;
      return (rows.first['gn'] as num?)?.toDouble();
    } catch (e) {
      debugPrint('[LocalFoodService] getGnPer100gByName error: $e');
      return null;
    }
  }

  Future<List<FoodProduct>> getPopularProducts({int limit = 20}) async {
    try {
      final db = await _getDb();
      final rows = await db.rawQuery('''
        SELECT p.catalog_id, p.name, p.gi, p.gi_source, p.brands, p.category_id,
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

  /// Поиск лекарств — возвращает плоский список вариантов.
  Future<List<MedicationSearchResult>> searchMedications(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    try {
      final db = await _getDb();
      final tokens = q.toLowerCase().split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
      if (tokens.isEmpty) return [];
      final conditions = tokens.map((_) => '(d.trade_name_lc LIKE ? OR d.mnn_lc LIKE ? OR d.owner LIKE ?)').join(' AND ');
      final params = tokens.expand((t) => ['%$t%', '%$t%', '%$t%']).toList();
      final rows = await db.rawQuery('''
        SELECT d.id AS drug_id, d.trade_name, d.mnn,
               v.id AS variant_id, v.label, v.form_kind,
               v.dose_value, v.dose_unit, v.dose_text,
               v.dose_per_value, v.dose_per_unit,
               v.dose_convertible, v.is_combo,
               v.pack_size,
               bu.name AS base_unit,
               pu.name AS pack_unit,
               v.rx, v.requires_reconst, v.parse_status
        FROM med_drugs d
        JOIN med_variants v ON v.drug_id = d.id
        LEFT JOIN med_units bu ON bu.id = v.base_unit_id
        LEFT JOIN med_units pu ON pu.id = v.pack_unit_id
        WHERE ($conditions)
        ORDER BY length(d.trade_name), d.trade_name
        LIMIT 80
      ''', params);
      return rows.map(_rowToResult).toList();
    } catch (e) {
      debugPrint('[LocalFoodService] searchMedications error: $e');
      return [];
    }
  }

  MedicationSearchResult _rowToResult(Map<String, dynamic> r) {
    return MedicationSearchResult(
      drugId: r['drug_id'] as int,
      tradeName: r['trade_name'] as String,
      mnn: r['mnn'] as String?,
      variantId: r['variant_id'] as int?,
      label: r['label'] as String,
      formKind: r['form_kind'] as String?,
      baseUnit: r['base_unit'] as String?,
      doseValue: (r['dose_value'] as num?)?.toDouble(),
      doseUnit: r['dose_unit'] as String?,
      doseText: r['dose_text'] as String?,
      dosePerValue: (r['dose_per_value'] as num?)?.toDouble(),
      dosePerUnit: r['dose_per_unit'] as String?,
      doseConvertible: (r['dose_convertible'] as int?) == 1,
      isCombo: (r['is_combo'] as int?) == 1,
      packSize: (r['pack_size'] as num?)?.toDouble(),
      packUnit: r['pack_unit'] as String?,
      rx: r['rx'] as int?,
      requiresReconst: (r['requires_reconst'] as int?) == 1,
      parseStatus: r['parse_status'] as String,
    );
  }

  Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
