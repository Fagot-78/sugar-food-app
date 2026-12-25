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

  Future<String?> _chooseDir() async {
    final dir = await FilePicker.platform.getDirectoryPath();
    return dir ?? '/storage/emulated/0/Download';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Бэкап и экспорт')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.picture_as_pdf, color: Colors.red.shade700),
                    const SizedBox(width: 8),
                    Text('Отчёт в PDF', style: theme.textTheme.titleMedium),
                  ]),
                  const SizedBox(height: 8),
                  const Text('Полный отчёт: сводка, графики и дневник за выбранный период.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Экспорт данных (JSON)', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('Создаёт JSON-файл со всеми данными, включая ГН продуктов.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('База продуктов', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('Копирует food_database.db в выбранную папку.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _isExporting ? null : _backupProductsDb,
                    icon: const Icon(Icons.dataset),
                    label: const Text('Бэкап базы продуктов (food_database.db)'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Импорт данных', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('Загружает данные из JSON-файла. Существующие записи не удаляются. Поле gn_per_100g восстанавливается автоматически.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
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
    final targetDir = await _chooseDir();
    if (targetDir == null) return;
    setState(() { _isExporting = true; _status = 'Экспорт...'; });
    try {
      await AppLogger.log('Начинаю экспорт бэкапа в $targetDir');
      final db = await _db.database;
      final allSugar = await db.query('sugar_records');
      final allMeals = await db.query('meal_entries');
      final allProducts = await db.query('meal_products');
      final allManual = await db.query('manual_products');
      final allMedEntries = await db.query('medication_entries');
      final allMedProducts = await db.query('medication_products');

      // Экспортируем ВСЕ записи без дедупликации, чтобы ничего не потерять.
      final sugarRecords = <Map<String, dynamic>>[];
      for (final record in allSugar) {
        if (record['visible'] == 0) continue;
        sugarRecords.add(record);
      }
      final mealEntries = <Map<String, dynamic>>[];
      for (final meal in allMeals) {
        if (meal['visible'] == 0) continue;
        mealEntries.add(meal);
      }
      final mealProducts = <Map<String, dynamic>>[];
      int productsWithGn = 0;
      for (final product in allProducts) {
        mealProducts.add(product);
        if (product['gn_per_100g'] != null) productsWithGn++;
      }
      final manualProducts = <Map<String, dynamic>>[];
      for (final product in allManual) {
        if (product['visible'] == 0) continue;
        manualProducts.add(product);
      }
      final medEntries = <Map<String, dynamic>>[];
      for (final entry in allMedEntries) {
        if (entry['visible'] == 0) continue;
        medEntries.add(entry);
      }
      final medProducts = <Map<String, dynamic>>[];
      for (final product in allMedProducts) {
        medProducts.add(product);
      }

      final backupData = {
        'version': '1.3',
        'export_date': DateTime.now().toIso8601String(),
        'sugar_records': sugarRecords,
        'meal_entries': mealEntries,
        'meal_products': mealProducts,
        'manual_products': manualProducts,
        'medication_entries': medEntries,
        'medication_products': medProducts,
        'stats': {
          'products_with_gn': productsWithGn,
          'products_total': mealProducts.length,
        },
      };
      final jsonString = const JsonEncoder.withIndent('  ').convert(backupData);
      final dirObj = Directory(targetDir);
      if (!await dirObj.exists()) throw Exception('Папка недоступна: $targetDir');
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupFile = File('$targetDir/sugar_tracker_backup_$timestamp.json');
      await backupFile.writeAsString(jsonString);
      setState(() {
        _isExporting = false;
        _lastBackupPath = backupFile.path;
        _status = '✓ Экспорт завершён:\n'
            'Сахар: ${sugarRecords.length}\n'
            'Приёмы пищи: ${mealEntries.length}\n'
            'Продукты: ${mealProducts.length} (с ГН: $productsWithGn)\n'
            'Ручные: ${manualProducts.length}\n'
            'Приёмы лекарств: ${medEntries.length}\n'
            'Лекарства: ${medProducts.length}';
      });
      await AppLogger.log('Экспорт завершён: ${backupFile.path} (с ГН: $productsWithGn/${mealProducts.length})', level: 'SUCCESS');
    } catch (e) {
      setState(() { _isExporting = false; _status = 'Ошибка экспорта: $e'; });
      await AppLogger.log('Ошибка экспорта: $e', level: 'ERROR');
    }
  }

  Future<void> _backupProductsDb() async {
    final targetDir = await _chooseDir();
    if (targetDir == null) return;
    try {
      await AppLogger.log('Начинаю бэкап food_database.db в $targetDir');
      final dir = await getApplicationDocumentsDirectory();
      final srcFile = File(join(dir.path, 'food_database.db'));
      if (!await srcFile.exists()) {
        setState(() => _status = 'food_database.db не найден (база не загружена)');
        return;
      }
      final dirObj = Directory(targetDir);
      if (!await dirObj.exists()) throw Exception('Папка недоступна: $targetDir');
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final dstFile = File(join(targetDir, 'food_database_backup_$timestamp.db'));
      await srcFile.copy(dstFile.path);
      final sizeMb = (await dstFile.length()) / (1024 * 1024);
      setState(() => _status = '✓ food_database.db скопирован\n'
          'Размер: ${sizeMb.toStringAsFixed(1)} МБ\n'
          'Путь: ${dstFile.path}');
      await AppLogger.log('Бэкап food_database.db: ${dstFile.path}', level: 'SUCCESS');
    } catch (e) {
      setState(() => _status = 'Ошибка бэкапа food_database.db: $e');
      await AppLogger.log('Ошибка бэкапа food_database.db: $e', level: 'ERROR');
    }
  }

  Future<void> _pickAndImport() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['json'], allowMultiple: false);
      if (result == null || result.files.isEmpty) {
        setState(() => _status = 'Импорт отменён'); return;
      }
      final filePath = result.files.single.path;
      if (filePath == null) {
        setState(() => _status = 'Ошибка: путь к файлу не получен'); return;
      }
      await _importBackup(filePath);
    } catch (e) {
      setState(() => _status = 'Ошибка выбора файла: $e');
      await AppLogger.log('Ошибка выбора файла: $e', level: 'ERROR');
    }
  }

  Future<void> _importBackup(String filePath) async {
    if (_isImporting) return;
    setState(() { _isImporting = true; _status = 'Импорт...'; });
    try {
      await AppLogger.log('Начинаю импорт из: $filePath');
      final file = File(filePath);
      if (!await file.exists()) throw Exception('Файл не найден: $filePath');
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      int importedSugar = 0, importedMeals = 0, importedProducts = 0;
      int importedManual = 0, importedMedEntries = 0, importedMedProducts = 0;
      int productsWithGn = 0;
      final db = await _db.database;

      Future<void> importList(String table, String key, void Function() inc) async {
        if (data[key] is List) {
          for (final raw in data[key] as List) {
            final map = Map<String, dynamic>.from(raw as Map);
            final id = map['id'] as int?;
            if (id != null && await _db.recordExists(table, id)) continue;
            final filtered = await _filterForTable(table, map);
            // Восстановленные записи помечаем как несинхронизированные:
            // при первой же синхронизации они уйдут на сервер, а сервер
            // сопоставит их по времени/составу и не создаст дублей.
            filtered['synced'] = 0;
            await db.insert(table, filtered);
            if (table == 'meal_products' && filtered['gn_per_100g'] != null) productsWithGn++;
            inc();
          }
        }
      }

      await importList('sugar_records', 'sugar_records', () => importedSugar++);
      await importList('meal_entries', 'meal_entries', () => importedMeals++);
      await importList('meal_products', 'meal_products', () => importedProducts++);
      await importList('manual_products', 'manual_products', () => importedManual++);
      await importList('medication_entries', 'medication_entries', () => importedMedEntries++);
      await importList('medication_products', 'medication_products', () => importedMedProducts++);
      setState(() {
        _isImporting = false;
        _status = '✓ Импорт завершён:\n'
            'Сахар: $importedSugar\n'
            'Приёмы пищи: $importedMeals\n'
            'Продукты: $importedProducts (с ГН: $productsWithGn)\n'
            'Ручные: $importedManual\n'
            'Приёмы лекарств: $importedMedEntries\n'
            'Лекарства: $importedMedProducts';
      });
      await AppLogger.log('Импорт завершён (с ГН: $productsWithGn/$importedProducts)', level: 'SUCCESS');
    } catch (e) {
      setState(() { _isImporting = false; _status = 'Ошибка импорта: $e'; });
      await AppLogger.log('Ошибка импорта: $e', level: 'ERROR');
    }
  }
}
