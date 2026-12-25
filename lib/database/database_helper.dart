import '../utils/app_logger.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import '../models/sugar_record.dart';
import '../models/food_entry.dart';
import '../models/food_product.dart';
import '../models/meal_entry.dart';
import '../models/medication_entry.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();
  static DatabaseHelper get instance => _instance;

  static Database? _database;
  static const String _dbName = 'sugar_tracker.db';

  final StreamController<void> _changesController =
      StreamController<void>.broadcast();
  Stream<void> get changes => _changesController.stream;

  void notifyChanges() {
    if (!_changesController.isClosed) _changesController.add(null);
  }

  Future<Database> get database async {
    if (_database?.isOpen == true) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await sqflite.getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(path, version: 19, onCreate: _onCreate, onUpgrade: _onUpgrade);
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createSugarTable(db);
    await _createFoodTables(db);
    await _createFoodEntriesTable(db);
    await _createMealTables(db);
    await _createManualProductTable(db);
    await _createProductUsageTable(db);
    await _createPendingDeletionsTable(db);
    await _createMedicationTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _createFoodTables(db);
    if (oldVersion < 3) await _createMealTables(db);
    if (oldVersion < 4) await _createManualProductTable(db);
    if (oldVersion < 5) {
      try { await db.execute('ALTER TABLE sugar_records ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
      try { await db.execute('ALTER TABLE food_entries ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
    }
    if (oldVersion < 6) {
      await db.execute('DROP TABLE IF EXISTS sugar_records');
      await _createSugarTable(db);
    }
    if (oldVersion < 7) {
      await _createProductUsageTable(db);
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN last_used_at TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN use_count INTEGER DEFAULT 0'); } catch (_) {}
    }
    if (oldVersion < 9) await _createFoodEntriesTable(db);
    if (oldVersion < 10) {
      try { await db.execute('ALTER TABLE meal_entries ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
      try { await db.execute('ALTER TABLE meal_products ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
    }
    if (oldVersion < 11) {
      try { await db.execute('ALTER TABLE meal_entries ADD COLUMN updated_at TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE meal_entries ADD COLUMN server_id INTEGER'); } catch (_) {}
      try { await db.execute('ALTER TABLE meal_products ADD COLUMN updated_at TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE meal_products ADD COLUMN server_id INTEGER'); } catch (_) {}
      try { await db.execute('ALTER TABLE food_entries ADD COLUMN server_id INTEGER'); } catch (_) {}
    }
    if (oldVersion < 12) {
      try { await db.execute('ALTER TABLE product_usage ADD COLUMN kcal REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE product_usage ADD COLUMN proteins REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE product_usage ADD COLUMN fats REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE product_usage ADD COLUMN carbs REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE product_usage ADD COLUMN sugars REAL'); } catch (_) {}
    }
    if (oldVersion < 13) await _createPendingDeletionsTable(db);
    if (oldVersion < 14) await _createMedicationTables(db);
    if (oldVersion < 15) {
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN dosage TEXT'); } catch (_) {}
    }
    if (oldVersion < 16) {
      try { await db.execute('ALTER TABLE sugar_records ADD COLUMN server_id INTEGER'); } catch (_) {}
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN server_id INTEGER'); } catch (_) {}
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
      await _deduplicateSugar(db);
    }
    if (oldVersion < 17) {
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN gi INTEGER'); } catch (_) {}
    }
    if (oldVersion < 18) {
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN variant_id INTEGER'); } catch (_) {}
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN dose_text TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN mg_total REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN base_unit TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE medication_products ADD COLUMN pack_size REAL'); } catch (_) {}
    }
    if (oldVersion < 19) {
      try { await db.execute('ALTER TABLE sugar_records ADD COLUMN visible INTEGER DEFAULT 1'); } catch (_) {}
      try { await db.execute('ALTER TABLE meal_entries ADD COLUMN visible INTEGER DEFAULT 1'); } catch (_) {}
      try { await db.execute('ALTER TABLE medication_entries ADD COLUMN visible INTEGER DEFAULT 1'); } catch (_) {}
      try { await db.execute('ALTER TABLE food_entries ADD COLUMN visible INTEGER DEFAULT 1'); } catch (_) {}
      try { await db.execute('ALTER TABLE manual_products ADD COLUMN visible INTEGER DEFAULT 1'); } catch (_) {}
    }
  }

  Future<void> _deduplicateSugar(Database db) async {
    final rows = await db.query('sugar_records', where: 'visible != 0', orderBy: 'id ASC');
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final key = '${r['date_time']}|${r['value']}|${r['context']}';
      groups.putIfAbsent(key, () => []).add(r);
    }
    final toDelete = <int>[];
    for (final group in groups.values) {
      if (group.length <= 1) continue;
      Map<String, dynamic>? best;
      for (final r in group) {
        if (r['server_id'] != null) { best = r; break; }
      }
      best ??= group.first;
      for (final r in group) {
        if (r['id'] != best['id']) toDelete.add(r['id'] as int);
      }
    }
    if (toDelete.isNotEmpty) {
      final placeholders = toDelete.map((_) => '?').join(',');
      await db.rawDelete('DELETE FROM sugar_records WHERE id IN ($placeholders)', toDelete);
      await AppLogger.log('Дедупликация сахара: удалено ${toDelete.length} записей', level: 'WARN');
    }
  }

  Future<void> _createSugarTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS sugar_records ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'date_time TEXT NOT NULL, '
        'value REAL NOT NULL, '
        'unit TEXT NOT NULL DEFAULT "mmol/L", '
        'context TEXT NOT NULL DEFAULT "fasting", '
        'note TEXT, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'visible INTEGER DEFAULT 1, '
        'created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  Future<void> _createFoodTables(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS sugar_diary_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, meal_type TEXT NOT NULL DEFAULT "snack", time TEXT, product_name TEXT NOT NULL, weight_g REAL, entry_data TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  Future<void> _createFoodEntriesTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS food_entries ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'date_time TEXT NOT NULL, '
        'product_json TEXT NOT NULL, '
        'grams REAL NOT NULL, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'visible INTEGER DEFAULT 1)');
  }

  Future<void> _createMealTables(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS meal_entries ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'date TEXT NOT NULL, '
        'meal_type TEXT NOT NULL, '
        'created_at TEXT DEFAULT CURRENT_TIMESTAMP, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'visible INTEGER DEFAULT 1)');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS meal_products ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'meal_id INTEGER NOT NULL, '
        'product_name TEXT NOT NULL, '
        'weight_g REAL NOT NULL, '
        'kcal REAL, proteins REAL, fats REAL, carbs REAL, sugars REAL, '
        'gn_per_100g REAL, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'FOREIGN KEY (meal_id) REFERENCES meal_entries(id) ON DELETE CASCADE)');
  }

  Future<void> _createManualProductTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS manual_products (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, kcal REAL DEFAULT 0, proteins REAL DEFAULT 0, fats REAL DEFAULT 0, carbs REAL DEFAULT 0, sugars REAL DEFAULT 0, gi INTEGER, last_used_at TEXT, use_count INTEGER DEFAULT 0, synced INTEGER DEFAULT 0, server_id INTEGER, visible INTEGER DEFAULT 1, created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  Future<void> _createProductUsageTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS product_usage ('
        'product_name TEXT PRIMARY KEY, '
        'use_count INTEGER DEFAULT 1, '
        'last_used_at TEXT NOT NULL, '
        'kcal REAL, proteins REAL, fats REAL, carbs REAL, sugars REAL)');
  }

  Future<void> _createPendingDeletionsTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS pending_deletions ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'table_name TEXT NOT NULL, '
        'server_id INTEGER NOT NULL, '
        'created_at TEXT NOT NULL)');
  }

  Future<void> _createMedicationTables(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS medication_entries ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'date_time TEXT NOT NULL, '
        'created_at TEXT DEFAULT CURRENT_TIMESTAMP, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'visible INTEGER DEFAULT 1)');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS medication_products ('
        'id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'medication_id INTEGER NOT NULL, '
        'product_name TEXT NOT NULL, '
        'mnn TEXT, '
        'dosage_form TEXT, '
        'amount REAL NOT NULL, '
        'unit TEXT NOT NULL, '
        'dosage TEXT, '
        'variant_id INTEGER, '
        'dose_text TEXT, '
        'mg_total REAL, '
        'base_unit TEXT, '
        'pack_size REAL, '
        'created_at TEXT DEFAULT CURRENT_TIMESTAMP, '
        'updated_at TEXT, '
        'synced INTEGER DEFAULT 0, '
        'server_id INTEGER, '
        'FOREIGN KEY (medication_id) REFERENCES medication_entries(id) ON DELETE CASCADE)');
  }

  // ИСПРАВЛЕНО: проверяем только visible=0 локально, НЕ pending_deletions
  Future<bool> isDeletedLocally(String tableName, int serverId) async {
    final db = await database;
    final local = await db.query(tableName,
        where: 'server_id = ? AND visible = 0',
        whereArgs: [serverId]);
    return local.isNotEmpty;
  }

  Future<int> insertMedicationEntry(MedicationEntry entry) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    final id = await db.insert('medication_entries', {
      'date_time': entry.dateTime.toIso8601String(),
      'created_at': nowIso, 'updated_at': nowIso, 'synced': 0, 'visible': 1,
    });
    for (final item in entry.items) {
      await db.insert('medication_products', {
        'medication_id': id, 'product_name': item.productName,
        'mnn': item.mnn, 'dosage_form': item.dosageForm,
        'amount': item.amount, 'unit': item.unit, 'dosage': item.dosage,
        'variant_id': item.variantId, 'dose_text': item.doseText,
        'mg_total': item.mgTotal, 'base_unit': item.baseUnit,
        'pack_size': item.packSize,
        'created_at': nowIso, 'updated_at': nowIso, 'synced': 0,
      });
    }
    notifyChanges();
    return id;
  }

  Future<List<MedicationEntry>> getAllMedicationEntries() async {
    final db = await database;
    final entries = await db.query('medication_entries',
        where: 'visible != 0', orderBy: 'date_time DESC');
    final result = <MedicationEntry>[];
    for (final entry in entries) {
      final products = await db.query('medication_products',
          where: 'medication_id = ?', whereArgs: [entry['id']]);
      result.add(MedicationEntry(
        id: entry['id'] as int?,
        dateTime: DateTime.parse(entry['date_time'] as String),
        items: products.map((p) => MedicationProductItem.fromMap(p)).toList(),
        createdAt: DateTime.parse(entry['created_at'] as String? ?? DateTime.now().toIso8601String()),
      ));
    }
    return result;
  }

  Future<void> deleteMedicationEntry(int id) async {
    final db = await database;
    final entry = await db.query('medication_entries', where: 'id = ?', whereArgs: [id]);
    if (entry.isEmpty) return;
    final serverId = entry.first['server_id'] as int?;
    if (serverId != null) await markForDeletion('medication_entries', serverId);
    await db.update('medication_entries',
        {'visible': 0, 'synced': 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<void> updateMedicationEntry(MedicationEntry entry) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    await db.update('medication_entries',
        {'date_time': entry.dateTime.toIso8601String(), 'updated_at': nowIso, 'synced': 0, 'visible': 1},
        where: 'id = ?', whereArgs: [entry.id]);
    await db.delete('medication_products', where: 'medication_id = ?', whereArgs: [entry.id]);
    for (final item in entry.items) {
      await db.insert('medication_products', {
        'medication_id': entry.id, 'product_name': item.productName,
        'mnn': item.mnn, 'dosage_form': item.dosageForm,
        'amount': item.amount, 'unit': item.unit, 'dosage': item.dosage,
        'variant_id': item.variantId, 'dose_text': item.doseText,
        'mg_total': item.mgTotal, 'base_unit': item.baseUnit,
        'pack_size': item.packSize,
        'updated_at': nowIso, 'synced': 0,
      });
    }
    notifyChanges();
  }

  Future<String?> getLastMedicationDosage(String productName) async {
    final db = await database;
    final rows = await db.query('medication_products',
        where: 'product_name = ? AND dosage IS NOT NULL AND dosage != ""',
        whereArgs: [productName], orderBy: 'created_at DESC', limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['dosage'] as String?;
  }

  Future<void> markForDeletion(String tableName, int serverId) async {
    final db = await database;
    await db.insert('pending_deletions', {
      'table_name': tableName, 'server_id': serverId,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getPendingDeletions() async {
    final db = await database;
    return db.query('pending_deletions', orderBy: 'id ASC');
  }

  Future<void> clearPendingDeletions(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final placeholders = ids.map((_) => '?').join(',');
    await db.rawDelete('DELETE FROM pending_deletions WHERE id IN ($placeholders)', ids);
  }

  Future<int> getPendingDeletionsCount() async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM pending_deletions');
    return (r.first['c'] as int?) ?? 0;
  }

  Future<void> recordProductUsage(String productName, {
    double? kcal, double? proteins, double? fats, double? carbs, double? sugars,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query('product_usage', where: 'product_name = ?', whereArgs: [productName]);
    if (existing.isEmpty) {
      await db.insert('product_usage', {
        'product_name': productName, 'use_count': 1, 'last_used_at': now,
        'kcal': kcal, 'proteins': proteins, 'fats': fats, 'carbs': carbs, 'sugars': sugars,
      });
    } else {
      await db.update('product_usage', {
        'use_count': (existing.first['use_count'] as int) + 1, 'last_used_at': now,
        'kcal': kcal, 'proteins': proteins, 'fats': fats, 'carbs': carbs, 'sugars': sugars,
      }, where: 'product_name = ?', whereArgs: [productName]);
    }
  }

  Future<List<Map<String, dynamic>>> getRecentProducts({int limit = 10}) async {
    final db = await database;
    return db.query('product_usage', orderBy: 'last_used_at DESC', limit: limit);
  }

  Future<List<Map<String, dynamic>>> getPopularProducts({int limit = 10}) async {
    final db = await database;
    return db.query('product_usage', orderBy: 'use_count DESC', limit: limit);
  }

  Future<List<FoodProduct>> getAllManualProducts() async {
    final db = await database;
    final results = await db.query('manual_products',
        where: 'visible != 0', orderBy: 'name ASC');
    return results.map((m) => FoodProduct(
      id: m['id'] as int?,
      name: m['name'] as String,
      calories100g: (m['kcal'] as num?)?.toDouble(),
      proteins100g: (m['proteins'] as num?)?.toDouble(),
      fats100g: (m['fats'] as num?)?.toDouble(),
      carbs100g: (m['carbs'] as num?)?.toDouble(),
      sugar100g: (m['sugars'] as num?)?.toDouble(),
      gi: m['gi'] as int?,
      isManual: true,
    )).toList();
  }

  Future<int> insertManualProduct(FoodProduct product) async {
    final db = await database;
    final id = await db.insert('manual_products', {
      'name': product.name,
      'kcal': product.calories100g ?? 0,
      'proteins': product.proteins100g ?? 0,
      'fats': product.fats100g ?? 0,
      'carbs': product.carbs100g ?? 0,
      'sugars': product.sugar100g ?? 0,
      'gi': product.gi,
      'synced': 0, 'visible': 1,
    });
    notifyChanges();
    return id;
  }

  Future<int> updateManualProduct(FoodProduct product, int id) async {
    final db = await database;
    final res = await db.update('manual_products', {
      'name': product.name,
      'kcal': product.calories100g ?? 0,
      'proteins': product.proteins100g ?? 0,
      'fats': product.fats100g ?? 0,
      'carbs': product.carbs100g ?? 0,
      'sugars': product.sugar100g ?? 0,
      'gi': product.gi,
      'synced': 0, 'visible': 1,
    }, where: 'id = ?', whereArgs: [id]);
    notifyChanges();
    return res;
  }

  Future<void> deleteManualProduct(int id) async {
    final db = await database;
    final entry = await db.query('manual_products', where: 'id = ?', whereArgs: [id]);
    if (entry.isEmpty) return;
    final serverId = entry.first['server_id'] as int?;
    if (serverId != null) await markForDeletion('manual_products', serverId);
    await db.update('manual_products', {'visible': 0, 'synced': 0},
        where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<List<FoodProduct>> searchManualProducts(String query) async {
    final db = await database;
    final results = await db.query('manual_products',
        where: 'visible != 0 AND name LIKE ?', whereArgs: ['%$query%'], limit: 20);
    return results.map((m) => FoodProduct(
      id: m['id'] as int?,
      name: m['name'] as String,
      calories100g: (m['kcal'] as num?)?.toDouble(),
      proteins100g: (m['proteins'] as num?)?.toDouble(),
      fats100g: (m['fats'] as num?)?.toDouble(),
      carbs100g: (m['carbs'] as num?)?.toDouble(),
      sugar100g: (m['sugars'] as num?)?.toDouble(),
      gi: m['gi'] as int?,
      isManual: true,
    )).toList();
  }

  Future<int> insertMealEntry(MealEntry entry) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    final id = await db.insert('meal_entries', {
      'date': entry.dateTime.toIso8601String(), 'meal_type': entry.mealType,
      'created_at': nowIso, 'updated_at': nowIso, 'synced': 0, 'server_id': null, 'visible': 1,
    });
    for (final product in entry.items) {
      await db.insert('meal_products', {
        'meal_id': id, 'product_name': product.productName, 'weight_g': product.weightG,
        'kcal': product.calories100g, 'proteins': product.proteins100g,
        'fats': product.fats100g, 'carbs': product.carbs100g, 'sugars': product.sugar100g,
        'gn_per_100g': product.gnPer100g,
        'updated_at': nowIso, 'synced': 0, 'server_id': null,
      });
    }
    notifyChanges();
    return id;
  }

  Future<void> updateMealEntry(MealEntry entry) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    await db.update('meal_entries', {
      'date': entry.dateTime.toIso8601String(),
      'meal_type': entry.mealType,
      'updated_at': nowIso,
      'synced': 0, 'visible': 1,
    }, where: 'id = ?', whereArgs: [entry.id]);
    await db.delete('meal_products', where: 'meal_id = ?', whereArgs: [entry.id]);
    for (final product in entry.items) {
      await db.insert('meal_products', {
        'meal_id': entry.id, 'product_name': product.productName, 'weight_g': product.weightG,
        'kcal': product.calories100g, 'proteins': product.proteins100g,
        'fats': product.fats100g, 'carbs': product.carbs100g, 'sugars': product.sugar100g,
        'gn_per_100g': product.gnPer100g,
        'updated_at': nowIso, 'synced': 0, 'server_id': null,
      });
    }
    notifyChanges();
  }

  Future<List<MealEntry>> getMealsByDate(String date) async {
    final db = await database;
    final meals = await db.query('meal_entries',
        where: 'visible != 0 AND date LIKE ?', whereArgs: ['$date%']);
    final result = <MealEntry>[];
    for (final meal in meals) {
      final products = await db.query('meal_products', where: 'meal_id = ?', whereArgs: [meal['id']]);
      result.add(MealEntry(
        id: meal['id'] as int?, dateTime: DateTime.parse(meal['date'] as String),
        mealType: meal['meal_type'] as String,
        items: products.map((p) => MealProductItem(
          productName: p['product_name'] as String,
          weightG: (p['weight_g'] as num).toDouble(),
          calories100g: (p['kcal'] as num?)?.toDouble(),
          proteins100g: (p['proteins'] as num?)?.toDouble(),
          fats100g: (p['fats'] as num?)?.toDouble(),
          carbs100g: (p['carbs'] as num?)?.toDouble(),
          sugar100g: (p['sugars'] as num?)?.toDouble(),
          gnPer100g: (p['gn_per_100g'] as num?)?.toDouble(),
        )).toList(),
      ));
    }
    return result;
  }

  Future<List<MealEntry>> getMealEntriesForDate(DateTime date) async {
    final formatted = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return getMealsByDate(formatted);
  }

  Future<List<MealEntry>> getAllMealEntries() async {
    final db = await database;
    final meals = await db.query('meal_entries',
        where: 'visible != 0', orderBy: 'date DESC');
    final result = <MealEntry>[];
    for (final meal in meals) {
      final products = await db.query('meal_products', where: 'meal_id = ?', whereArgs: [meal['id']]);
      result.add(MealEntry(
        id: meal['id'] as int?, dateTime: DateTime.parse(meal['date'] as String),
        mealType: meal['meal_type'] as String,
        items: products.map((p) => MealProductItem(
          productName: p['product_name'] as String,
          weightG: (p['weight_g'] as num).toDouble(),
          calories100g: (p['kcal'] as num?)?.toDouble(),
          proteins100g: (p['proteins'] as num?)?.toDouble(),
          fats100g: (p['fats'] as num?)?.toDouble(),
          carbs100g: (p['carbs'] as num?)?.toDouble(),
          sugar100g: (p['sugars'] as num?)?.toDouble(),
          gnPer100g: (p['gn_per_100g'] as num?)?.toDouble(),
        )).toList(),
      ));
    }
    return result;
  }

  Future<void> deleteMealEntry(int id) async {
    final db = await database;
    final entry = await db.query('meal_entries', where: 'id = ?', whereArgs: [id]);
    if (entry.isEmpty) return;
    final serverId = entry.first['server_id'] as int?;
    if (serverId != null) await markForDeletion('meal_entries', serverId);
    await db.update('meal_entries',
        {'visible': 0, 'synced': 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<int> insertSugarRecord(SugarRecord record) async {
    final db = await database;
    final id = await db.insert('sugar_records', {...record.toMap(), 'visible': 1});
    notifyChanges();
    return id;
  }

  Future<List<SugarRecord>> getSugarRecords({String? date}) async {
    final db = await database;
    List<Map<String, dynamic>> maps;
    if (date != null) {
      maps = await db.query('sugar_records',
          where: 'visible != 0 AND date_time LIKE ?', whereArgs: ['$date%'], orderBy: 'date_time DESC');
    } else {
      maps = await db.query('sugar_records',
          where: 'visible != 0', orderBy: 'date_time DESC');
    }
    return maps.map((m) => SugarRecord.fromMap(m)).toList();
  }

  Future<int> updateSugarRecord(SugarRecord record) async {
    final db = await database;
    final res = await db.update('sugar_records', {...record.toMap(), 'visible': 1},
        where: 'id = ?', whereArgs: [record.id]);
    notifyChanges();
    return res;
  }

  Future<void> deleteSugarRecord(int id) async {
    final db = await database;
    final record = await db.query('sugar_records', where: 'id = ?', whereArgs: [id]);
    if (record.isEmpty) return;
    final serverId = record.first['server_id'] as int?;
    if (serverId != null) await markForDeletion('sugar_records', serverId);
    await db.update('sugar_records', {'visible': 0, 'synced': 0},
        where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<List<SugarRecord>> getAllUnsyncedSugarRecords() async {
    final db = await database;
    final maps = await db.query('sugar_records',
        where: 'visible != 0 AND (synced = 0 OR synced IS NULL)', orderBy: 'id ASC');
    return maps.map((m) => SugarRecord.fromMap(m)).toList();
  }

  Future<void> markSugarRecordSynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('sugar_records', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<FoodEntry>> getAllUnsyncedFoodEntries() async {
    final db = await database;
    final maps = await db.query('food_entries',
        where: 'visible != 0 AND (synced = 0 OR synced IS NULL)', orderBy: 'id ASC');
    return maps.map((m) => FoodEntry.fromMap(m)).toList();
  }

  Future<void> markFoodEntrySynced(int id) async {
    final db = await database;
    await db.update('food_entries', {'synced': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setFoodEntryServerId(int id, int serverId) async {
    final db = await database;
    await db.update('food_entries', {'server_id': serverId}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllUnsyncedMealEntries() async {
    final db = await database;
    return db.query('meal_entries',
        where: 'visible != 0 AND (synced = 0 OR synced IS NULL)', orderBy: 'id ASC');
  }

  Future<void> markMealEntrySynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('meal_entries', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllUnsyncedMealProducts() async {
    final db = await database;
    return db.query('meal_products', where: 'synced = 0 OR synced IS NULL', orderBy: 'id ASC');
  }

  Future<void> markMealProductSynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('meal_products', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllUnsyncedManualProducts() async {
    final db = await database;
    return db.query('manual_products',
        where: 'visible != 0 AND (synced = 0 OR synced IS NULL)', orderBy: 'id ASC');
  }

  Future<void> markManualProductSynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('manual_products', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllUnsyncedMedicationEntries() async {
    final db = await database;
    return db.query('medication_entries',
        where: 'visible != 0 AND (synced = 0 OR synced IS NULL)', orderBy: 'id ASC');
  }

  Future<void> markMedicationEntrySynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('medication_entries', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllUnsyncedMedicationProducts() async {
    final db = await database;
    return db.query('medication_products', where: 'synced = 0 OR synced IS NULL', orderBy: 'id ASC');
  }

  Future<void> markMedicationProductSynced(int id, {int? serverId}) async {
    final db = await database;
    final values = <String, dynamic>{'synced': 1};
    if (serverId != null) values['server_id'] = serverId;
    await db.update('medication_products', values, where: 'id = ?', whereArgs: [id]);
  }

  // ИСПРАВЛЕНО: isDeletedLocally проверяет только visible=0, НЕ pending_deletions
  Future<void> upsertSugarRecordFromServer(Map<String, dynamic> data) async {
    final db = await database;
    final serverId = data['id'] as int?;
    if (serverId != null && await isDeletedLocally('sugar_records', serverId)) {
      debugPrint('[DB] sugar server_id=$serverId удалён локально — пропуск');
      return;
    }
    final visible = data['visible'] == 0 ? 0 : 1;
    if (serverId != null) {
      final existing = await db.query('sugar_records', where: 'server_id = ?', whereArgs: [serverId]);
      if (existing.isNotEmpty) {
        await db.update('sugar_records', {
          'date_time': data['date_time'], 'value': data['value'], 'unit': data['unit'],
          'context': data['context'], 'note': data['note'],
          'updated_at': data['updated_at'], 'synced': 1, 'visible': visible,
        }, where: 'id = ?', whereArgs: [existing.first['id']]);
        return;
      }
      final byContent = await db.query('sugar_records',
          where: 'date_time = ? AND value = ? AND context = ?',
          whereArgs: [data['date_time'], data['value'], data['context']]);
      if (byContent.isNotEmpty) {
        await db.update('sugar_records', {'server_id': serverId, 'synced': 1, 'visible': visible},
            where: 'id = ?', whereArgs: [byContent.first['id']]);
        return;
      }
    }
    await db.insert('sugar_records', {
      'date_time': data['date_time'], 'value': data['value'], 'unit': data['unit'],
      'context': data['context'], 'note': data['note'],
      'updated_at': data['updated_at'], 'synced': 1, 'server_id': serverId, 'visible': visible,
    });
  }

  Future<void> upsertMealEntryFromServer(Map<String, dynamic> data, {String? myDeviceId}) async {
    final db = await database;
    final serverId = data['id'] as int?;
    final localId = data['local_id'] as int?;
    final deviceId = data['device_id'] as String?;
    if (serverId != null && await isDeletedLocally('meal_entries', serverId)) {
      debugPrint('[DB] meal server_id=$serverId удалён локально — пропуск');
      return;
    }
    final visible = data['visible'] == 0 ? 0 : 1;
    if (serverId != null) {
      final byServer = await db.query('meal_entries', where: 'server_id = ?', whereArgs: [serverId]);
      if (byServer.isNotEmpty) {
        await db.update('meal_entries', {
          'date': data['date'], 'meal_type': data['meal_type'],
          'created_at': data['created_at'], 'updated_at': data['updated_at'],
          'synced': 1, 'visible': visible,
        }, where: 'id = ?', whereArgs: [byServer.first['id']]);
        return;
      }
    }
    if (localId != null && myDeviceId != null && deviceId == myDeviceId && serverId != null) {
      final byLocal = await db.query('meal_entries', where: 'id = ? AND server_id IS NULL', whereArgs: [localId]);
      if (byLocal.isNotEmpty) {
        await db.update('meal_entries', {'server_id': serverId, 'updated_at': data['updated_at'], 'synced': 1, 'visible': visible},
            where: 'id = ?', whereArgs: [localId]);
        return;
      }
    }
    await db.insert('meal_entries', {
      'date': data['date'], 'meal_type': data['meal_type'],
      'created_at': data['created_at'], 'updated_at': data['updated_at'],
      'synced': 1, 'server_id': serverId, 'visible': visible,
    });
  }

  Future<void> upsertMealProductFromServer(Map<String, dynamic> data, {String? myDeviceId}) async {
    final db = await database;
    final serverId = data['id'] as int?;
    final localId = data['local_id'] as int?;
    final deviceId = data['device_id'] as String?;
    final mealServerId = data['meal_id'] as int?;
    int? localMealId;
    if (mealServerId != null) {
      final meal = await db.query('meal_entries', where: 'server_id = ?', whereArgs: [mealServerId]);
      if (meal.isNotEmpty) localMealId = meal.first['id'] as int;
    }
    if (localMealId == null) return;
    final row = {
      'meal_id': localMealId, 'product_name': data['product_name'], 'weight_g': data['weight_g'],
      'kcal': data['kcal'], 'proteins': data['proteins'], 'fats': data['fats'],
      'carbs': data['carbs'], 'sugars': data['sugars'],
      'gn_per_100g': data['gn_per_100g'],
      'updated_at': data['updated_at'], 'synced': 1,
    };
    if (serverId != null) {
      final byServer = await db.query('meal_products', where: 'server_id = ?', whereArgs: [serverId]);
      if (byServer.isNotEmpty) {
        await db.update('meal_products', {...row, 'server_id': serverId}, where: 'id = ?', whereArgs: [byServer.first['id']]);
        return;
      }
    }
    if (localId != null && myDeviceId != null && deviceId == myDeviceId && serverId != null) {
      final byLocal = await db.query('meal_products', where: 'id = ? AND server_id IS NULL', whereArgs: [localId]);
      if (byLocal.isNotEmpty) {
        await db.update('meal_products', {...row, 'server_id': serverId}, where: 'id = ?', whereArgs: [localId]);
        return;
      }
    }
    await db.insert('meal_products', {...row, 'server_id': serverId});
  }

  Future<void> upsertManualProductFromServer(Map<String, dynamic> data) async {
    final db = await database;
    final serverId = data['id'] as int?;
    if (serverId != null && await isDeletedLocally('manual_products', serverId)) {
      debugPrint('[DB] manual server_id=$serverId удалён локально — пропуск');
      return;
    }
    final visible = data['visible'] == 0 ? 0 : 1;
    if (serverId != null) {
      final existing = await db.query('manual_products', where: 'server_id = ?', whereArgs: [serverId]);
      if (existing.isNotEmpty) {
        await db.update('manual_products', {
          'name': data['name'], 'kcal': data['kcal'], 'proteins': data['proteins'],
          'fats': data['fats'], 'carbs': data['carbs'], 'sugars': data['sugars'],
          'gi': data['gi'], 'synced': 1, 'visible': visible,
        }, where: 'id = ?', whereArgs: [existing.first['id']]);
        return;
      }
    }
    final name = data['name'] as String?;
    if (name != null) {
      final byName = await db.query('manual_products', where: 'name = ?', whereArgs: [name]);
      if (byName.isNotEmpty) {
        await db.update('manual_products', {
          'kcal': data['kcal'], 'proteins': data['proteins'], 'fats': data['fats'],
          'carbs': data['carbs'], 'sugars': data['sugars'], 'gi': data['gi'],
          'server_id': serverId, 'synced': 1, 'visible': visible,
        }, where: 'id = ?', whereArgs: [byName.first['id']]);
        return;
      }
    }
    await db.insert('manual_products', {
      'name': name, 'kcal': data['kcal'], 'proteins': data['proteins'],
      'fats': data['fats'], 'carbs': data['carbs'], 'sugars': data['sugars'],
      'gi': data['gi'], 'server_id': serverId, 'synced': 1, 'visible': visible,
    });
  }

  Future<void> upsertMedicationEntryFromServer(Map<String, dynamic> data, {String? myDeviceId}) async {
    final db = await database;
    final serverId = data['id'] as int?;
    final localId = data['local_id'] as int?;
    final deviceId = data['device_id'] as String?;
    if (serverId != null && await isDeletedLocally('medication_entries', serverId)) {
      debugPrint('[DB] med server_id=$serverId удалён локально — пропуск');
      return;
    }
    final visible = data['visible'] == 0 ? 0 : 1;
    if (serverId != null) {
      final byServer = await db.query('medication_entries', where: 'server_id = ?', whereArgs: [serverId]);
      if (byServer.isNotEmpty) {
        await db.update('medication_entries', {
          'date_time': data['date_time'], 'updated_at': data['updated_at'],
          'synced': 1, 'visible': visible,
        }, where: 'id = ?', whereArgs: [byServer.first['id']]);
        return;
      }
    }
    if (localId != null && myDeviceId != null && deviceId == myDeviceId && serverId != null) {
      final byLocal = await db.query('medication_entries', where: 'id = ? AND server_id IS NULL', whereArgs: [localId]);
      if (byLocal.isNotEmpty) {
        await db.update('medication_entries', {'server_id': serverId, 'synced': 1, 'visible': visible}, where: 'id = ?', whereArgs: [localId]);
        return;
      }
    }
    await db.insert('medication_entries', {
      'date_time': data['date_time'], 'created_at': data['created_at'],
      'updated_at': data['updated_at'], 'synced': 1, 'server_id': serverId, 'visible': visible,
    });
  }

  Future<void> upsertMedicationProductFromServer(Map<String, dynamic> data, {String? myDeviceId}) async {
    final db = await database;
    final serverId = data['id'] as int?;
    final localId = data['local_id'] as int?;
    final deviceId = data['device_id'] as String?;
    final medServerId = data['medication_id'] as int?;
    int? localMedId;
    if (medServerId != null) {
      final med = await db.query('medication_entries', where: 'server_id = ?', whereArgs: [medServerId]);
      if (med.isNotEmpty) localMedId = med.first['id'] as int;
    }
    if (localMedId == null) return;
    final row = {
      'medication_id': localMedId, 'product_name': data['product_name'],
      'mnn': data['mnn'], 'dosage_form': data['dosage_form'],
      'amount': data['amount'], 'unit': data['unit'], 'dosage': data['dosage'],
      'variant_id': data['variant_id'], 'dose_text': data['dose_text'],
      'mg_total': data['mg_total'], 'base_unit': data['base_unit'],
      'pack_size': data['pack_size'],
      'updated_at': data['updated_at'], 'synced': 1,
    };
    if (serverId != null) {
      final byServer = await db.query('medication_products', where: 'server_id = ?', whereArgs: [serverId]);
      if (byServer.isNotEmpty) {
        await db.update('medication_products', {...row, 'server_id': serverId}, where: 'id = ?', whereArgs: [byServer.first['id']]);
        return;
      }
    }
    if (localId != null && myDeviceId != null && deviceId == myDeviceId && serverId != null) {
      final byLocal = await db.query('medication_products', where: 'id = ? AND server_id IS NULL', whereArgs: [localId]);
      if (byLocal.isNotEmpty) {
        await db.update('medication_products', {...row, 'server_id': serverId}, where: 'id = ?', whereArgs: [localId]);
        return;
      }
    }
    await db.insert('medication_products', {...row, 'server_id': serverId});
  }

  Future<void> upsertFoodEntryFromServer(Map<String, dynamic> data) async {
    final db = await database;
    final serverId = data['id'] as int?;
    if (serverId != null && await isDeletedLocally('food_entries', serverId)) {
      debugPrint('[DB] food server_id=$serverId удалён локально — пропуск');
      return;
    }
    final visible = data['visible'] == 0 ? 0 : 1;
    final filtered = Map<String, dynamic>.from(data);
    filtered.remove('device_id');
    filtered.remove('local_id');
    filtered['synced'] = 1;
    filtered['visible'] = visible;
    if (serverId != null) {
      final existing = await db.query('food_entries', where: 'server_id = ?', whereArgs: [serverId]);
      if (existing.isNotEmpty) {
        await db.update('food_entries', {...filtered, 'server_id': serverId}, where: 'id = ?', whereArgs: [existing.first['id']]);
        return;
      }
      filtered['server_id'] = serverId;
    }
    await db.insert('food_entries', filtered);
  }

  Future<int> insertFoodEntry(FoodEntry entry) async {
    final db = await database;
    final id = await db.insert('food_entries', {...entry.toMap(), 'visible': 1});
    notifyChanges();
    return id;
  }

  Future<List<FoodEntry>> getFoodEntries({String? date}) async {
    final db = await database;
    List<Map<String, dynamic>> maps;
    if (date != null) {
      maps = await db.query('food_entries',
          where: 'visible != 0 AND date_time LIKE ?', whereArgs: ['$date%'], orderBy: 'date_time DESC');
    } else {
      maps = await db.query('food_entries',
          where: 'visible != 0', orderBy: 'date_time DESC');
    }
    return maps.map((m) => FoodEntry.fromMap(m)).toList();
  }

  Future<void> deleteFoodEntry(int id) async {
    final db = await database;
    final entry = await db.query('food_entries', where: 'id = ?', whereArgs: [id]);
    if (entry.isEmpty) return;
    final serverId = entry.first['server_id'] as int?;
    if (serverId != null) await markForDeletion('food_entries', serverId);
    await db.update('food_entries', {'visible': 0, 'synced': 0},
        where: 'id = ?', whereArgs: [id]);
    notifyChanges();
  }

  Future<bool> recordExists(String table, int id) async {
    final db = await database;
    final result = await db.query(table, where: 'id = ?', whereArgs: [id]);
    return result.isNotEmpty;
  }

  Future<void> resetAllSynced() async {
    final db = await database;
    await db.update('sugar_records', {'synced': 0});
    await db.update('meal_entries', {'synced': 0});
    await db.update('meal_products', {'synced': 0});
    await db.update('food_entries', {'synced': 0});
    await db.update('medication_entries', {'synced': 0});
    await db.update('medication_products', {'synced': 0});
    await db.update('manual_products', {'synced': 0});
  }

  Future<void> removeSugarDuplicates() async {
    final db = await database;
    await _deduplicateSugar(db);
    notifyChanges();
  }

  Future<void> removeDuplicates() async {
    final db = await database;
    await _deduplicateSugar(db);
    await db.rawDelete('DELETE FROM meal_entries WHERE id NOT IN (SELECT MIN(id) FROM meal_entries WHERE visible != 0 GROUP BY date, meal_type)');
    await db.rawDelete('DELETE FROM meal_products WHERE id NOT IN (SELECT MIN(id) FROM meal_products GROUP BY meal_id, product_name, weight_g)');
    await db.rawDelete('DELETE FROM manual_products WHERE id NOT IN (SELECT MIN(id) FROM manual_products WHERE visible != 0 GROUP BY name)');
    await db.rawDelete('DELETE FROM medication_entries WHERE id NOT IN (SELECT MIN(id) FROM medication_entries WHERE visible != 0 GROUP BY date_time)');
    await db.rawDelete('DELETE FROM medication_products WHERE id NOT IN (SELECT MIN(id) FROM medication_products GROUP BY medication_id, product_name, amount, unit, dosage)');
    notifyChanges();
  }

  Future<void> close() async {
    final db = await database;
    db.close();
    _database = null;
  }
}
