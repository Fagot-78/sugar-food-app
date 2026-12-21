import 'package:flutter/material.dart';
import '../services/local_food_service.dart';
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
  final _localService = LocalFoodService();
  int? _dbSizeMb;
  bool _dbAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadDbInfo();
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
                      color: Colors.grey.shade600,
                    )),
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
                      color: Colors.grey.shade600,
                    )),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('Синхронизация'),
                  subtitle: const Text('Настройки синхронизации с сервером'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SyncScreen()),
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
                    MaterialPageRoute(builder: (_) => const BackupScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Внешний вид',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Colors.grey.shade600,
                    )),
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
                      color: Colors.grey.shade600,
                    )),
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
                        style:
                            TextStyle(fontSize: 12, color: Colors.black87),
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
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('Текущая: ${current.toString().split('.').last}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
        ],
      ),
    );
  }
}
