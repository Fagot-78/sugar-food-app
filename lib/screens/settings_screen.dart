import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../services/local_food_service.dart';
import '../config.dart';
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
  double _calorieGoal = 2000;
  String _sugarUnit = 'mmol/L';
  bool _darkTheme = false;

  final LocalFoodService _localFoodService = LocalFoodService();
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  int? _dbSizeMb;
  bool _dbAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkDatabaseStatus();
  }

  Future<void> _checkDatabaseStatus() async {
    final available = await _localFoodService.isDbAvailable();
    int? size;
    if (available) {
      size = await _localFoodService.getDatabaseSizeMb();
    }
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
          'Будет скачан файл ~258 МБ с локального сервера. '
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
      await _localFoodService.downloadDatabase(
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _downloadProgress = progress;
            });
          }
        },
      );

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
      if (mounted) {
        setState(() {
          _isDownloading = false;
        });
      }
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
          // Синхронизация и бэкап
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

          // Целевой диапазон сахара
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
                            Text(
                              '${_minSugar.toStringAsFixed(1)} $_sugarUnit',
                              style: theme.textTheme.titleLarge,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('До', style: theme.textTheme.bodySmall),
                            Text(
                              '${_maxSugar.toStringAsFixed(1)} $_sugarUnit',
                              style: theme.textTheme.titleLarge,
                            ),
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
                      '${_minSugar.toStringAsFixed(1)}',
                      '${_maxSugar.toStringAsFixed(1)}',
                    ),
                    onChanged: (values) {
                      setState(() {
                        _minSugar = values.start;
                        _maxSugar = values.end;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Норма калорий
          Text('Норма калорий', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              title: Text('${_calorieGoal.toInt()} ккал в день'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () => _adjustCalories(-100),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => _adjustCalories(100),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Единицы измерения
          Text('Единицы измерения', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('mmol/L'),
              subtitle: Text(
                _sugarUnit == 'mmol/L'
                    ? 'Текущая единица'
                    : 'Нажмите чтобы переключить',
              ),
              value: _sugarUnit == 'mmol/L',
              onChanged: (v) {
                setState(() {
                  _sugarUnit = v ? 'mmol/L' : 'mg/dL';
                });
              },
            ),
          ),
          const SizedBox(height: 24),

          // Оформление
          Text('Оформление', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('Тёмная тема'),
              value: _darkTheme,
              onChanged: (v) {
                setState(() => _darkTheme = v);
              },
              secondary: Icon(
                _darkTheme ? Icons.dark_mode : Icons.light_mode,
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Данные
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
                  subtitle: const Text('Сбросить synced и отправить все данные на сервер'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Повторная синхронизация?'),
                        content: const Text(
                          'Все данные будут отправлены на сервер заново.\n\n'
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
                        const SnackBar(content: Text('Synced сброшен. Запустите синхронизацию.')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),

          // Дисклеймер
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

  void _adjustCalories(int delta) {
    setState(() {
      _calorieGoal = (_calorieGoal + delta).clamp(500, 5000);
    });
  }
}
