import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../services/local_food_service.dart';
import '../services/export_service.dart';
import '../config.dart';
import '../utils/theme_manager.dart';
import 'diagnostics_screen.dart';
import 'sync_screen.dart';
import 'backup_screen.dart';
import 'log_viewer_screen.dart';
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}
class _SettingsScreenState extends State<SettingsScreen> {
  double _minSugar = 4.0;
  double _maxSugar = 7.0;
  double _minCalories = 1500;
  double _maxCalories = 2500;
  double _caloriePerMeal = 800;
  String _sugarUnit = 'mmol/L';
  final LocalFoodService _localFoodService = LocalFoodService();
  final ExportService _exportService = ExportService();
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  int? _dbSizeMb;
  bool _dbAvailable = false;
  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkDatabaseStatus();
  }
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _minSugar = prefs.getDouble('min_sugar') ?? 4.0;
      _maxSugar = prefs.getDouble('max_sugar') ?? 7.0;
      _minCalories = prefs.getDouble('calorie_min') ?? 1500.0;
      _maxCalories = prefs.getDouble('calorie_max') ?? 2500.0;
      _caloriePerMeal = prefs.getDouble('calorie_per_meal') ?? 800.0;
      _sugarUnit = prefs.getString('sugar_unit') ?? 'mmol/L';
    });
  }
  Future<void> _saveSugar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('min_sugar', _minSugar);
    await prefs.setDouble('max_sugar', _maxSugar);
  }
  Future<void> _saveCalories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('calorie_min', _minCalories);
    await prefs.setDouble('calorie_max', _maxCalories);
  }
  Future<void> _saveCaloriePerMeal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('calorie_per_meal', _caloriePerMeal);
  }
  Future<void> _saveUnit() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sugar_unit', _sugarUnit);
  }
  Future<void> _checkDatabaseStatus() async {
    final available = await _localFoodService.isDbAvailable();
    int? size;
    if (available) size = await _localFoodService.getDatabaseSizeMb();
    if (mounted) {
      setState(() {
        _dbAvailable = available;
        _dbSizeMb = size;
      });
    }
  }
  Future<void> _downloadDatabase() async {
    if (_isDownloading) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Загрузить базу продуктов?'),
        content: const Text(
          'Будет скачан файл ~200 МБ с локального сервера. '
          'Убедитесь, что вы подключены к той же сети.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Загрузить'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });
    try {
      await _localFoodService.downloadDatabase(onProgress: (progress) {
        if (mounted) setState(() => _downloadProgress = progress);
      });
      final size = await _localFoodService.getDatabaseSizeMb();
      if (mounted) {
        setState(() {
          _dbAvailable = true;
          _dbSizeMb = size;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('База загружена! Размер: ${size ?? 0} МБ')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка загрузки: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Синхронизация', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_sync),
                  title: const Text('Синхронизация данных'),
                  subtitle: Text('Сервер: ${AppConfig.serverBaseUrl}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SyncScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup),
                  title: const Text('Бэкап данных'),
                  subtitle: const Text('Локальное резервное копирование'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const BackupScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('Отчёт', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                  title: const Text('Отчёт в PDF'),
                  subtitle: const Text('Сводка, графики и дневник за период'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _exportService.showPdfExportDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.copy_all),
                  title: const Text('Удалить дубликаты'),
                  subtitle: const Text('Очистить повторяющиеся записи сахара и питания'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Удалить дубликаты?'),
                        content: const Text(
                          'Будут удалены повторяющиеся записи сахара '
                          '(одинаковые дата+время+значение+контекст). '
                          'Лекарства и питание не затрагиваются.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Отмена'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Удалить'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await DatabaseHelper.instance.removeSugarDuplicates();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Дубликаты сахара удалены')),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('Целевой диапазон сахара', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('От', style: theme.textTheme.bodySmall),
                            Text('${_minSugar.toStringAsFixed(1)} $_sugarUnit',
                                style: theme.textTheme.titleLarge),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('До', style: theme.textTheme.bodySmall),
                            Text('${_maxSugar.toStringAsFixed(1)} $_sugarUnit',
                                style: theme.textTheme.titleLarge),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  RangeSlider(
                    values: RangeValues(_minSugar, _maxSugar),
                    min: 2.0,
                    max: 15.0,
                    divisions: 52,
                    labels: RangeLabels(
                      _minSugar.toStringAsFixed(1),
                      _maxSugar.toStringAsFixed(1),
                    ),
                    onChanged: (values) => setState(() {
                      _minSugar = values.start;
                      _maxSugar = values.end;
                    }),
                    onChangeEnd: (_) => _saveSugar(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Норма калорий за день', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('От', style: theme.textTheme.bodySmall),
                            Text('${_minCalories.round()} ккал',
                                style: theme.textTheme.titleLarge),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('До', style: theme.textTheme.bodySmall),
                            Text('${_maxCalories.round()} ккал',
                                style: theme.textTheme.titleLarge),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  RangeSlider(
                    values: RangeValues(_minCalories, _maxCalories),
                    min: 500,
                    max: 5000,
                    divisions: 45,
                    labels: RangeLabels(
                      _minCalories.round().toString(),
                      _maxCalories.round().toString(),
                    ),
                    onChanged: (values) => setState(() {
                      _minCalories = values.start;
                      _maxCalories = values.end;
                    }),
                    onChangeEnd: (_) => _saveCalories(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Норма калорий на один приём',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Максимум за один приём: ${_caloriePerMeal.round()} ккал',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Полоска у приёма пищи зелёная в норме, янтарная при превышении, красная при сильном превышении.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 16),
                  Slider(
                    value: _caloriePerMeal,
                    min: 200,
                    max: 2000,
                    divisions: 36,
                    label: '${_caloriePerMeal.round()} ккал',
                    onChanged: (v) => setState(() => _caloriePerMeal = v),
                    onChangeEnd: (v) => _saveCaloriePerMeal(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Единицы измерения', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('mmol/L'),
              subtitle: Text(_sugarUnit == 'mmol/L'
                  ? 'Текущая единица'
                  : 'Нажмите чтобы переключить'),
              value: _sugarUnit == 'mmol/L',
              onChanged: (v) {
                setState(() => _sugarUnit = v ? 'mmol/L' : 'mg/dL');
                _saveUnit();
              },
            ),
          ),
          const SizedBox(height: 24),
          Text('Оформление', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: ListenableBuilder(
              listenable: ThemeManager.instance,
              builder: (context, _) {
                final isDark = ThemeManager.instance.isDark;
                return SwitchListTile(
                  title: const Text('Тёмная тема'),
                  value: isDark,
                  onChanged: (v) => ThemeManager.instance
                      .setThemeMode(v ? ThemeMode.dark : ThemeMode.light),
                  secondary:
                      Icon(isDark ? Icons.dark_mode : Icons.light_mode),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          Text('Данные', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Загрузить базу продуктов'),
                  subtitle: _dbAvailable
                      ? Text('Установлена: $_dbSizeMb МБ')
                      : const Text('Скачать с локального сервера'),
                  trailing: _isDownloading
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            value: _downloadProgress > 0
                                ? _downloadProgress
                                : null,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _isDownloading ? null : _downloadDatabase,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bug_report),
                  title: const Text('Диагностика'),
                  subtitle: const Text('Проверить состояние базы данных'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const DiagnosticsScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.list_alt),
                  title: const Text('Просмотр логов'),
                  subtitle: const Text('Журнал работы приложения'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const LogViewerScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sync_problem),
                  title: const Text('Повторная синхронизация'),
                  subtitle: const Text(
                      'Сбросить synced и отправить все данные на сервер'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Повторная синхронизация?'),
                        content: const Text(
                          'Все данные будут отправлены на сервер заново. '
                          'Убедитесь, что сервер очищен и готов к приёму данных.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Отмена'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Сбросить и синхронизировать'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await DatabaseHelper.instance.resetAllSynced();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Synced сброшен. Запустите синхронизацию.')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Card(
            color: Colors.amber.shade50,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.amber),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Приложение не является медицинским изделием '
                      'и не заменяет консультацию врача.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
