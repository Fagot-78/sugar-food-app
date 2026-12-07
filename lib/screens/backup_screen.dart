import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart';
import '../database/database_helper.dart';
import '../utils/app_logger.dart';
import '../services/export_service.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final ExportService _exportService = ExportService();
  bool _isExporting = false;
  bool _isImporting = false;
  String? _lastBackupPath;
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Бэкап и экспорт')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Экспорт отчёта в PDF
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.picture_as_pdf, color: Colors.red.shade700),
                      const SizedBox(width: 8),
                      Text('Отчёт в PDF', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Полный отчёт: сводка, графики сахара и калорий, дневник за выбранный период.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _exportService.showPdfExportDialog(context),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Создать отчёт PDF'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Экспорт JSON
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Экспорт данных (JSON)', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'Создаёт JSON-файл со всеми данными в папке Downloads.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _isExporting ? null : _exportBackup,
                    icon: _isExporting
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.download),
                    label: Text(_isExporting ? 'Экспорт...' : 'Экспортировать JSON'),
                  ),
                  if (_lastBackupPath != null) ...[
                    const SizedBox(height: 12),
                    Text('Последний экспорт: $_lastBackupPath',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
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
                    'Копирует products.db в папку Downloads.',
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
                    'Загружает данные из JSON-файла. Существующие записи не удаляются.',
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
          if (_status.isNotEmpty)
            Card(
              color: _status.contains('Ошибка') ? Colors.red.shade50 : Colors.green.shade50,
              child: Padding(padding: const EdgeInsets.all(16), child: Text(_status)),
            ),
        ],
      ),
    );
  }

  Future<Set<String>> _getTableColumns(String table) async {
    final db = await _db.database;
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((r) => r['name'] as String).toSet();
  }

  Future<Map<String, dynamic>> _filterForTable(String table, Map<String, dynamic> data) async {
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

      final allSugar = await db.query('sugar_records');
      final allMeals = await db.query('meal_entries');
      final allProducts = await db.query('meal_products');
      final allManual = await db.query('manual_products');
      final allMedEntries = await db.query('medication_entries');
      final allMedProducts = await db.query('medication_products');

      final sugarSeen = <String>{};
      final sugarRecords = <Map<String, dynamic>>[];
      for (final record in allSugar) {
        final key = '${record['date_time']}|${record['value']}|${record['context']}';
        if (!sugarSeen.contains(key)) {
          sugarSeen.add(key);
          sugarRecords.add(record);
        }
      }

      final mealSeen = <String>{};
      final mealEntries = <Map<String, dynamic>>[];
      for (final meal in allMeals) {
        final key = '${meal['date']}|${meal['meal_type']}';
        if (!mealSeen.contains(key)) {
          mealSeen.add(key);
          mealEntries.add(meal);
        }
      }

      final productSeen = <String>{};
      final mealProducts = <Map<String, dynamic>>[];
      for (final product in allProducts) {
        final key = '${product['meal_id']}|${product['product_name']}|${product['weight_g']}';
        if (!productSeen.contains(key)) {
          productSeen.add(key);
          mealProducts.add(product);
        }
      }

      final manualSeen = <String>{};
      final manualProducts = <Map<String, dynamic>>[];
      for (final product in allManual) {
        final name = product['name'] as String?;
        if (name != null && !manualSeen.contains(name)) {
          manualSeen.add(name);
          manualProducts.add(product);
        }
      }

      final medEntrySeen = <String>{};
      final medEntries = <Map<String, dynamic>>[];
      for (final entry in allMedEntries) {
        final key = '${entry['date_time']}';
        if (!medEntrySeen.contains(key)) {
          medEntrySeen.add(key);
          medEntries.add(entry);
        }
      }

      final medProductSeen = <String>{};
      final medProducts = <Map<String, dynamic>>[];
      for (final product in allMedProducts) {
        final key = '${product['medication_id']}|${product['product_name']}|${product['amount']}|${product['unit']}|${product['dosage']}';
        if (!medProductSeen.contains(key)) {
          medProductSeen.add(key);
          medProducts.add(product);
        }
      }

      final backupData = {
        'version': '1.2',
        'export_date': DateTime.now().toIso8601String(),
        'sugar_records': sugarRecords,
        'meal_entries': mealEntries,
        'meal_products': mealProducts,
        'manual_products': manualProducts,
        'medication_entries': medEntries,
        'medication_products': medProducts,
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
        _status = '✓ Экспорт завершён:\n'
            'Сахар: ${sugarRecords.length}\n'
            'Приёмы пищи: ${mealEntries.length}\n'
            'Продукты: ${mealProducts.length}\n'
            'Ручные продукты: ${manualProducts.length}\n'
            'Приёмы лекарств: ${medEntries.length}\n'
            'Лекарства: ${medProducts.length}';
      });

      await AppLogger.log('Экспорт завершён: ${backupFile.path}', level: 'SUCCESS');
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
      setState(() => _status = '✓ products.db скопирован в Downloads\n'
          'Размер: ${sizeMb.toStringAsFixed(1)} МБ\n'
          'Путь: ${dstFile.path}');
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

      int importedSugar = 0, importedMeals = 0, importedProducts = 0;
      int importedManual = 0, importedMedEntries = 0, importedMedProducts = 0;
      final db = await _db.database;

      if (data['sugar_records'] is List) {
        for (final raw in data['sugar_records'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('sugar_records', id)) continue;
          final filtered = await _filterForTable('sugar_records', map);
          await db.insert('sugar_records', filtered);
          importedSugar++;
        }
      }
      if (data['meal_entries'] is List) {
        for (final raw in data['meal_entries'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('meal_entries', id)) continue;
          final filtered = await _filterForTable('meal_entries', map);
          await db.insert('meal_entries', filtered);
          importedMeals++;
        }
      }
      if (data['meal_products'] is List) {
        for (final raw in data['meal_products'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('meal_products', id)) continue;
          final filtered = await _filterForTable('meal_products', map);
          await db.insert('meal_products', filtered);
          importedProducts++;
        }
      }
      if (data['manual_products'] is List) {
        for (final raw in data['manual_products'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('manual_products', id)) continue;
          final filtered = await _filterForTable('manual_products', map);
          await db.insert('manual_products', filtered);
          importedManual++;
        }
      }
      if (data['medication_entries'] is List) {
        for (final raw in data['medication_entries'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('medication_entries', id)) continue;
          final filtered = await _filterForTable('medication_entries', map);
          await db.insert('medication_entries', filtered);
          importedMedEntries++;
        }
      }
      if (data['medication_products'] is List) {
        for (final raw in data['medication_products'] as List) {
          final map = Map<String, dynamic>.from(raw as Map);
          final id = map['id'] as int?;
          if (id != null && await _db.recordExists('medication_products', id)) continue;
          final filtered = await _filterForTable('medication_products', map);
          await db.insert('medication_products', filtered);
          importedMedProducts++;
        }
      }

      setState(() {
        _isImporting = false;
        _status = '✓ Импорт завершён:\n'
            'Сахар: $importedSugar\n'
            'Приёмы пищи: $importedMeals\n'
            'Продукты: $importedProducts\n'
            'Ручные продукты: $importedManual\n'
            'Приёмы лекарств: $importedMedEntries\n'
            'Лекарства: $importedMedProducts';
      });

      await AppLogger.log('Импорт завершён', level: 'SUCCESS');
    } catch (e) {
      setState(() {
        _isImporting = false;
        _status = 'Ошибка импорта: $e';
      });
      await AppLogger.log('Ошибка импорта: $e', level: 'ERROR');
    }
  }
}
