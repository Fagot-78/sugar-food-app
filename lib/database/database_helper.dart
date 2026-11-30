import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/sugar_record.dart';
import '../models/food_entry.dart';
import '../models/food_product.dart';
import '../models/meal_entry.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();
  static DatabaseHelper get instance => _instance;

  static Database? _database;
  static const String _dbName = 'sugar_tracker.db';

  Future<Database> get database async {
    if (_database?.isOpen == true) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: 6,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createSugarTable(db);
    await _createFoodTables(db);
    await _createMealTables(db);
    await _createManualProductTable(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _createFoodTables(db);
    if (oldVersion < 3) await _createMealTables(db);
    if (oldVersion < 4) await _createManualProductTable(db);
    if (oldVersion < 5) {
      try { await db.execute('ALTER TABLE sugar_records ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
      try { await db.execute('ALTER TABLE food_entries ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
    }
    // Миграция 5 -> 6: пересоздаём таблицу сахара под новую схему модели.
    // Старые записи сахара отсутствуют (вставка падала из-за рассинхрона схемы),
    // поэтому DROP+CREATE безопасен.
    if (oldVersion < 6) {
      await db.execute('DROP TABLE IF EXISTS sugar_records');
      await _createSugarTable(db);
    }
  }

  // Схема ТОЧНО соответствует SugarRecord.toMap()/fromMap()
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
        'created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  Future<void> _createFoodTables(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS sugar_diary_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, meal_type TEXT NOT NULL DEFAULT "snack", time TEXT, product_name TEXT NOT NULL, weight_g REAL, entry_data TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  Future<void> _createMealTables(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS meal_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, meal_type TEXT NOT NULL, created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS meal_products (id INTEGER PRIMARY KEY AUTOINCREMENT, meal_id INTEGER NOT NULL, product_name TEXT NOT NULL, weight_g REAL NOT NULL, kcal REAL, proteins REAL, fats REAL, carbs REAL, sugars REAL, FOREIGN KEY (meal_id) REFERENCES meal_entries(id) ON DELETE CASCADE)');
  }

  Future<void> _createManualProductTable(Database db) async {
    await db.execute(
        'CREATE TABLE IF NOT EXISTS manual_products (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kcal REAL DEFAULT 0, proteins REAL DEFAULT 0, fats REAL DEFAULT 0, carbs REAL DEFAULT 0, sugars REAL DEFAULT 0, created_at TEXT DEFAULT CURRENT_TIMESTAMP)');
  }

  // ---- Manual products ----

  Future<int> insertManualProduct(FoodProduct product) async {
    final db = await database;
    return db.insert('manual_products', {
      'name': product.name,
      'kcal': (product.calories100g ?? 0),
      'proteins': (product.proteins100g ?? 0),
      'fats': (product.fats100g ?? 0),
      'carbs': (product.carbs100g ?? 0),
      'sugars': (product.sugar100g ?? 0),
    });
  }

  Future<List<FoodProduct>> searchManualProducts(String query) async {
    final db = await database;
    final results = await db.query('manual_products',
        where: 'name LIKE ?', whereArgs: ['%$query%'], limit: 20);
    return results.map((m) => FoodProduct.fromJson(m)).toList();
  }

  // ---- Meal methods ----

  Future<int> insertMealEntry(MealEntry entry) async {
    final db = await database;
    final id = await db.insert('meal_entries', {
      'date': entry.dateTime.toIso8601String(),
      'meal_type': entry.mealType,
    });
    for (final product in entry.items) {
      await db.insert('meal_products', {
        'meal_id': id,
        'product_name': product.productName,
        'weight_g': product.weightG,
        'kcal': (product.calories100g ?? 0) * product.weightG / 100,
        'proteins': product.proteins100g,
        'fats': product.fats100g,
        'carbs': product.carbs100g,
        'sugars': product.sugar100g,
      });
    }
    return id;
  }

  Future<List<MealEntry>> getMealsByDate(String date) async {
    final db = await database;
    final meals = await db.query('meal_entries',
        where: 'date LIKE ?', whereArgs: ['$date%']);
    final result = <MealEntry>[];
    for (final meal in meals) {
      final products = await db.query('meal_products',
          where: 'meal_id = ?', whereArgs: [meal['id']]);
      result.add(MealEntry(
        id: meal['id'] as int?,
        dateTime: DateTime.parse(meal['date'] as String),
        mealType: meal['meal_type'] as String,
        items: products.map((p) => MealProductItem(
          productName: p['product_name'] as String,
          weightG: (p['weight_g'] as num).toDouble(),
          calories100g: (p['kcal'] as num?)?.toDouble(),
          proteins100g: (p['proteins'] as num?)?.toDouble(),
          fats100g: (p['fats'] as num?)?.toDouble(),
          carbs100g: (p['carbs'] as num?)?.toDouble(),
          sugar100g: (p['sugars'] as num?)?.toDouble(),
        )).toList(),
      ));
    }
    return result;
  }

  Future<List<MealEntry>> getMealEntriesForDate(DateTime date) async {
    final formatted =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return getMealsByDate(formatted);
  }

  Future<List<MealEntry>> getAllMealEntries() async {
    final db = await database;
    final meals = await db.query('meal_entries', orderBy: 'date DESC');
    final result = <MealEntry>[];
    for (final meal in meals) {
      final products = await db.query('meal_products',
          where: 'meal_id = ?', whereArgs: [meal['id']]);
      result.add(MealEntry(
        id: meal['id'] as int?,
        dateTime: DateTime.parse(meal['date'] as String),
        mealType: meal['meal_type'] as String,
        items: products.map((p) => MealProductItem(
          productName: p['product_name'] as String,
          weightG: (p['weight_g'] as num).toDouble(),
          calories100g: (p['kcal'] as num?)?.toDouble(),
          proteins100g: (p['proteins'] as num?)?.toDouble(),
          fats100g: (p['fats'] as num?)?.toDouble(),
          carbs100g: (p['carbs'] as num?)?.toDouble(),
          sugar100g: (p['sugars'] as num?)?.toDouble(),
        )).toList(),
      ));
    }
    return result;
  }

  Future<void> deleteMealEntry(int id) async {
    final db = await database;
    await db.delete('meal_products', where: 'meal_id = ?', whereArgs: [id]);
    await db.delete('meal_entries', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Sugar records ----

  Future<int> insertSugarRecord(SugarRecord record) async {
    final db = await database;
    return db.insert('sugar_records', record.toMap());
  }

  Future<List<SugarRecord>> getSugarRecords({String? date}) async {
    final db = await database;
    List<Map<String, dynamic>> maps;
    if (date != null) {
      maps = await db.query('sugar_records',
          where: 'date_time LIKE ?', whereArgs: ['$date%'], orderBy: 'date_time DESC');
    } else {
      maps = await db.query('sugar_records', orderBy: 'date_time DESC');
    }
    return maps.map((m) => SugarRecord.fromMap(m)).toList();
  }

  Future<int> updateSugarRecord(SugarRecord record) async {
    final db = await database;
    return await db.update('sugar_records', record.toMap(),
        where: 'id = ?', whereArgs: [record.id]);
  }

  Future<int> deleteSugarRecord(int id) async {
    final db = await database;
    return db.delete('sugar_records', where: 'id = ?', whereArgs: [id]);
  }

  Future<SugarRecord?> getLastSugarRecord() async {
    final db = await database;
    final maps = await db.query('sugar_records',
        orderBy: 'date_time DESC', limit: 1);
    if (maps.isEmpty) return null;
    return SugarRecord.fromMap(maps.first);
  }

  // ---- Sync methods ----

  Future<List<SugarRecord>> getAllUnsyncedSugarRecords() async {
    final db = await database;
    final maps = await db.query('sugar_records',
        where: 'synced = 0 OR synced IS NULL', orderBy: 'id ASC');
    return maps.map((m) => SugarRecord.fromMap(m)).toList();
  }

  Future<void> markSugarRecordSynced(int id) async {
    final db = await database;
    await db.update('sugar_records', {'synced': 1},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<List<FoodEntry>> getAllUnsyncedFoodEntries() async {
    final db = await database;
    final maps = await db.query('food_entries',
        where: 'synced = 0 OR synced IS NULL', orderBy: 'id ASC');
    return maps.map((m) => FoodEntry.fromMap(m)).toList();
  }

  Future<void> markFoodEntrySynced(int id) async {
    final db = await database;
    await db.update('food_entries', {'synced': 1},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> upsertSugarRecordFromServer(Map<String, dynamic> data) async {
    final db = await database;
    final id = data['id'];
    if (id != null) {
      final existing = await db.query('sugar_records',
          where: 'id = ?', whereArgs: [id]);
      if (existing.isNotEmpty) {
        await db.update('sugar_records', data,
            where: 'id = ?', whereArgs: [id]);
        return;
      }
    }
    await db.insert('sugar_records', data);
  }

  // ---- Food entries (legacy) ----

  Future<int> insertFoodEntry(FoodEntry entry) async {
    final db = await database;
    return db.insert('food_entries', entry.toMap());
  }

  Future<List<FoodEntry>> getFoodEntries({String? date}) async {
    final db = await database;
    List<Map<String, dynamic>> maps;
    if (date != null) {
      maps = await db.query('food_entries',
          where: 'date = ?', whereArgs: [date]);
    } else {
      maps = await db.query('food_entries', orderBy: 'timestamp DESC');
    }
    return maps.map((m) => FoodEntry.fromMap(m)).toList();
  }

  Future<int> deleteFoodEntry(int id) async {
    final db = await database;
    return db.delete('food_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> upsertFoodEntryFromServer(Map<String, dynamic> data) async {
    final db = await database;
    final existing = await db.query('food_entries',
        where: 'id = ?', whereArgs: [data['id']]);
    if (existing.isEmpty) {
      await db.insert('food_entries', data);
    } else {
      await db.update('food_entries', data,
          where: 'id = ?', whereArgs: [data['id']]);
    }
  }

  Future<void> close() async {
    final db = await database;
    db.close();
    _database = null;
  }
}
