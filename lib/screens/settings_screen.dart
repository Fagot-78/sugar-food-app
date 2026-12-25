import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/local_food_service.dart';
import '../utils/theme_manager.dart';
import 'diagnostics_screen.dart';
import 'sync_screen.dart';
import 'backup_screen.dart';
import 'log_viewer_screen.dart';
import 'glucometer_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _localService = LocalFoodService();
  int? _dbSizeMb;
  bool _dbAvailable = false;
  double _minSugar = 4.0;
  double _maxSugar = 7.0;
  double _minCalories = 1500;
  double _maxCalories = 2500;

  @override
  void initState() {
    super.initState();
    _loadDbInfo();
    _loadRanges();
  }

  Future<void> _loadRanges() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _minSugar = prefs.getDouble('min_sugar') ?? 4.0;
      _maxSugar = prefs.getDouble('max_sugar') ?? 7.0;
      _minCalories = prefs.getDouble('calorie_min') ?? 1500.0;
      _maxCalories = prefs.getDouble('calorie_max') ?? 2500.0;
    });
  }

  Future<void> _saveSugarRange() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('min_sugar', _minSugar);
    await prefs.setDouble('max_sugar', _maxSugar);
  }

  Future<void> _saveCalorieRange() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('calorie_min', _minCalories);
    await prefs.setDouble('calorie_max', _maxCalories);
  }

  Future<void> _loadDbInfo() async {
    final available = await _localService.isDbAvailable();
    final size = await _localService.getDatabaseSizeMb();
    if (mounted) {
      setState(() {
        _dbAvailable = available;
        _dbSizeMb = size;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        children: [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('База продуктов',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ListTile(
              leading: const Icon(Icons.storage, color: Colors.green),
              title: const Text('Статус базы продуктов'),
              subtitle: Text(_dbAvailable
                  ? 'Установлена: ${_dbSizeMb ?? '?'} МБ (встроена в APK)'
                  : 'База не найдена. Перезапустите приложение.'),
              trailing: Icon(
                _dbAvailable ? Icons.check_circle : Icons.error_outline,
                color: _dbAvailable ? Colors.green : Colors.red,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Данные',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('Синхронизация'),
                  subtitle:
                      const Text('Настройки синхронизации с сервером'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const SyncScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup),
                  title: const Text('Резервная копия'),
                  subtitle: const Text('Экспорт/импорт данных'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const BackupScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.monitor_heart),
                  title: const Text('Глюкометр'),
                  subtitle:
                      const Text('Accu-Chek Instant по Bluetooth'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const GlucometerScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Целевой диапазон сахара',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
                            const Text('От',
                                style: TextStyle(fontSize: 12)),
                            Text('${_minSugar.toStringAsFixed(1)} ммоль/л',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('До',
                                style: TextStyle(fontSize: 12)),
                            Text('${_maxSugar.toStringAsFixed(1)} ммоль/л',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                    onChangeEnd: (_) => _saveSugarRange(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Норма калорий (диапазон)',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
                            const Text('От',
                                style: TextStyle(fontSize: 12)),
                            Text('${_minCalories.round()} ккал',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('До',
                                style: TextStyle(fontSize: 12)),
                            Text('${_maxCalories.round()} ккал',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                    onChangeEnd: (_) => _saveCalorieRange(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Внешний вид',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ListTile(
              leading: const Icon(Icons.brightness_6),
              title: const Text('Тема оформления'),
              subtitle: const Text('Светлая / тёмная / системная'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showThemeDialog(context),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Система',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.grey.shade600)),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.bug_report),
                  title: const Text('Диагностика'),
                  subtitle: const Text('Статистика и отладка'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const DiagnosticsScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.article),
                  title: const Text('Просмотр логов'),
                  subtitle: const Text('Журнал работы приложения'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const LogViewerScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              color: Colors.amber,
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.black87),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Приложение не является медицинским изделием '
                        'и не заменяет консультацию врача.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _showThemeDialog(BuildContext context) async {
    final current = ThemeManager.instance.themeMode;
    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Тема оформления'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              ThemeManager.instance.setThemeMode(ThemeMode.system);
              Navigator.pop(ctx);
            },
            child: const Text('Системная'),
          ),
          SimpleDialogOption(
            onPressed: () {
              ThemeManager.instance.setThemeMode(ThemeMode.light);
              Navigator.pop(ctx);
            },
            child: const Text('Светлая'),
          ),
          SimpleDialogOption(
            onPressed: () {
              ThemeManager.instance.setThemeMode(ThemeMode.dark);
              Navigator.pop(ctx);
            },
            child: const Text('Тёмная'),
          ),
          if (current != null)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                  'Текущая: ${current.toString().split('.').last}',
                  style: const TextStyle(
                      fontSize: 12, color: Colors.grey)),
            ),
        ],
      ),
    );
  }
}
