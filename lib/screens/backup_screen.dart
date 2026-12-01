import 'package:flutter/material.dart';
import '../services/sync_service.dart';
import '../config.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  SyncService? _syncService;
  bool _isExporting = false;
  String? _lastBackupPath;

  @override
  void initState() {
    super.initState();
    _syncService = SyncService(
      baseUrl: AppConfig.serverBaseUrl,
      token: AppConfig.syncToken,
    );
  }

  Future<void> _exportBackup() async {
    if (_isExporting) return;

    setState(() => _isExporting = true);

    final path = await _syncService?.exportBackup();

    if (mounted) {
      setState(() {
        _isExporting = false;
        _lastBackupPath = path;
      });

      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Бэкап сохранён: $path')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ошибка создания бэкапа')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Бэкап данных')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Локальный бэкап', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  const Text(
                    'Создаёт копию базы данных в папке Downloads на телефоне.',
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
                    label: Text(_isExporting ? 'Создание...' : 'Создать бэкап'),
                  ),
                  if (_lastBackupPath != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Последний бэкап: $_lastBackupPath',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Colors.blue.shade50,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Colors.blue),
                  SizedBox(height: 8),
                  Text(
                    'Облачный бэкап на сервере находится в разработке. '
                    'Используйте локальный бэкап для сохранения данных.',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
