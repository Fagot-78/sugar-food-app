import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart';
import '../database/database_helper.dart';
import '../utils/app_logger.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  bool _isExporting = false;
  bool _isImporting = false;
  String? _lastBackupPath;
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Бэкап данных')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Экспорт
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Экспорт данных', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'Создаёт JSON-файл со всеми данными (сахар, питание, ручные продукты) в папке Downloads.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _isExporting ? null : _exportBackup,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download),
                    label: Text(_isExporting ? 'Экспорт...' : 'Экспортировать'),
                  ),
                  if (_lastBackupPath != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Последний экспорт: $_lastBackupPath',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Бэкап products.db
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('База продуктов', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'Копирует products.db в папку Downloads. Нужно, если ты хочешь сохранить текущую версию базы продуктов.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _isExporting ? null : _backupProductsDb,
                    icon: const Icon(Icons.dataset),
                    label: const Text('Бэкап базы продуктов (products.db)'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Импорт
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Импорт данных', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'Загружает данные из JSON-файла. Существующие записи не удаляются, добавляются только новые.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _isImporting ? null : _pickAndImport,
                    icon: const Icon(Icons.upload),
                    label: const Text('Импортировать'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Статус
          if (_status.isNotEmpty)
            Card(
              color: _status.contains('Ошибка') ? Colors.red.shade50 : Colors.green.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_status),
              ),
            ),
        ],
      ),
    );
  }

  /// Получает список колонок таблицы через PRAGMA
  Future<Set<String>> _getTableColumns(String table) async {
    final db = await _db.database;
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((r) => r['name'] as String).toSet();
  }

  /// Фильтрует мапу, оставляя только колонки, существующие в таблице
  Future<Map<String, dynamic>> _filterForTable(
      String table, Map<String, dynamic> data) async {
    final columns = await _getTableColumns(table);
    return data..removeWhere((key, _) => !columns.contains(key));
  }

  Future<void> _exportBackup() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _status = 'Экспорт...';
    });
    try {
      await AppLogger.log('Начинаю экспорт бэкапа');
      final db = await _db.database;
      // Читаем все данные
      final allSugar = await db.query('sugar_records');
      final allMeals = await db.query('meal_entries');
      final allProducts = await db.query('meal_products');
      final allManual = await db.query('manual_products');
      // Дедупликация сахара по (date_time, value, context)
      final sugarSeen = <String>{};
      final sugarRecords = <Map<String, dynamic>>[];
      for (final record in allSugar) {
        final key = '${record['date_time']}|${record['value']}|${record['context']}';
        if (!sugarSeen.contains(key)) {
          sugarSeen.add(key);
          sugarRecords.add(record);
        }
      }
      // Дедупликация приёмов пищи по (date, meal_type)
      final mealSeen = <String>{};
      final mealEntries = <Map<String, dynamic>>[];
      for (final meal in allMeals) {
        final key = '${meal['date']}|${meal['meal_type']}';
        if (!mealSeen.contains(key)) {
          mealSeen.add(key);
          mealEntries.add(meal);
        }
      }
      // Дедупликация продуктов по (meal_id, product_name, weight_g)
      final productSeen = <String>{};
      final mealProducts = <Map<String, dynamic>>[];
      for (final product in allProducts) {
        final key = '${product['meal_id']}|${product['product_name']}|${product['weight_g']}';
        if (!productSeen.contains(key)) {
          productSeen.add(key);
          mealProducts.add(product);
        }
      }
      // Дедупликация ручных продуктов по name
      final manualSeen = <String>{};
      final manualProducts = <Map<String, dynamic>>[];
      for (final product in allManual) {
        final name = product['name'] as String?;
        if (name != null && !manualSeen.contains(name)) {
          manualSeen.add(name);
          manualProducts.add(product);
        }
      }
      final backupData = {
        'version': '1.0',
        'export_date': DateTime.now().toIso8601String(),
        'sugar_records': sugarRecords,
        'meal_entries': mealEntries,
        'meal_products': mealProducts,
        'manual_products': manualProducts,
      };
      final jsonString = const JsonEncoder.withIndent('  ').convert(backupData);
      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!await downloadsDir.exists()) {
        throw Exception('Папка Downloads недоступна');
      }
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupFile = File('${downloadsDir.path}/sugar_tracker_backup_$timestamp.json');
      await backupFile.writeAsString(jsonString);
      setState(() {
        _isExporting = false;
        _lastBackupPath = backupFile.path;
        _status = '✓ Экспорт завершён (с дедупликацией):\n'
            'Сахар: ${sugarRecords.length} (из ${allSugar.length})\n'
            'Приёмы пищи: ${mealEntries.length} (из ${allMeals.length})\n'
            'Продукты: ${mealProducts.length} (из ${allProducts.length})\n'
            'Ручные продукты: ${manualProducts.length} (из ${allManual.length})';
      });
      await AppLogger.log(
        'Экспорт завершён: ${backupFile.path} '
        '(сахар=${sugarRecords.length}/${allSugar.length}, '
        'приёмы=${mealEntries.length}/${allMeals.length}, '
        'продукты=${mealProducts.length}/${allProducts.length}, '
        'ручные=${manualProducts.length}/${allManual.length})',
        level: 'SUCCESS',
      );
    } catch (e) {
      setState(() {
        _isExporting = false;
        _status = 'Ошибка экспорта: $e';
      });
      await AppLogger.log('Ошибка экспорта: $e', level: 'ERROR');
    }
  }

  Future<void> _backupProductsDb() async {
    try {
      await AppLogger.log('Начинаю бэкап products.db');
      final dir = await getApplicationDocumentsDirectory();
      final srcFile = File(join(dir.path, 'products.db'));
      if (!await srcFile.exists()) {
        setState(() => _status = 'products.db не найден (база не загружена)');
        return;
      }
      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!await downloadsDir.exists()) {
        throw Exception('Папка Downloads недоступна');
      }
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final dstFile = File(join(downloadsDir.path, 'products_backup_$timestamp.db'));
      await srcFile.copy(dstFile.path);
      final sizeMb = (await dstFile.length()) / (1024 * 1024);
      setState(() => _status = '✓ products.db скопирован в Downloads\nРазмер: ${sizeMb.toStringAsFixed(1)} МБ\nПуть: ${dstFile.path}');
      await AppLogger.log('Бэкап products.db: ${dstFile.path} (${sizeMb.toStringAsFixed(1)} МБ)', level: 'SUCCESS');
    } catch (e) {
      setState(() => _status = 'Ошибка бэкапа products.db: $e');
      await AppLogger.log('Ошибка бэкапа products.db: $e', level: 'ERROR');
    }
  }

  Future<void> _pickAndImport() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) {
        setState(() => _status = 'Импорт отменён');
        return;
      }
      final filePath = result.files.single.path;
      if (filePath == null) {
        setState(() => _status = 'Ошибка: путь к файлу не получен');
        return;
      }
      await _importBackup(filePath);
    } catch (e) {
      setState(() => _status = 'Ошибка выбора файла: $e');
      await AppLogger.log('Ошибка выбора файла: $e', level: 'ERROR');
    }
  }

  Future<void> _importBackup(String filePath) async {
    if (_isImporting) return;
    setState(() {
      _isImporting = true;
      _status = 'Импорт...';
    });
    try {
      await AppLogger.log('Начинаю импорт из: $filePath');
      final file = File(filePath);
      if (!await file.exists()) {
        throw Exception('Файл не найден: $filePath');
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      int importedSugar = 0;
      int importedMeals = 0;
      int importedProducts = 0;
      int importedManual = 0;
      final db = await _db.database;
      // Импорт записей сахара
      if (data['sugar_records'] is List) {
        for (final raw in data['sugar_records'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          // Проверяем, существует ли запись с таким id
          if (id != null && await _db.recordExists('sugar_records', id)) {
            continue; // Пропускаем — уже есть
          }
          final filtered = await _filterForTable('sugar_records', map);
          await db.insert('sugar_records', filtered);
          importedSugar++;
        }
      }
      // Импорт приёмов пищи
      if (data['meal_entries'] is List) {
        for (final raw in data['meal_entries'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('meal_entries', id)) {
            continue;
          }
          final filtered = await _filterForTable('meal_entries', map);
          await db.insert('meal_entries', filtered);
          importedMeals++;
        }
      }
      // Импорт продуктов в приёмах
      if (data['meal_products'] is List) {
        for (final raw in data['meal_products'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('meal_products', id)) {
            continue;
          }
          final filtered = await _filterForTable('meal_products', map);
          await db.insert('meal_products', filtered);
          importedProducts++;
        }
      }
      // Импорт ручных продуктов
      if (data['manual_products'] is List) {
        for (final raw in data['manual_products'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('manual_products', id)) {
            continue;
          }
          final filtered = await _filterForTable('manual_products', map);
          await db.insert('manual_products', filtered);
          importedManual++;
        }
      }
      setState(() {
        _isImporting = false;
        _status = '✓ Импорт завершён:\n'
            'Сахар: $importedSugar\n'
            'Приёмы пищи: $importedMeals\n'
            'Продукты в приёмах: $importedProducts\n'
            'Ручные продукты: $importedManual';
      });
      await AppLogger.log(
        'Импорт завершён: сахар=$importedSugar, приёмы=$importedMeals, '
        'продукты=$importedProducts, ручные=$importedManual',
        level: 'SUCCESS',
      );
    } catch (e) {
      setState(() {
        _isImporting = false;
        _status = 'Ошибка импорта: $e';
      });
      await AppLogger.log('Ошибка импорта: $e', level: 'ERROR');
    }
  }
}
