import 'package:flutter/material.dart';
import '../services/glucose/glucose_ble_service.dart';
import '../services/sync_service.dart';
import '../config.dart';

class GlucometerScreen extends StatefulWidget {
  const GlucometerScreen({super.key});
  @override
  State<GlucometerScreen> createState() => _GlucometerScreenState();
}

class _GlucometerScreenState extends State<GlucometerScreen> {
  final _ble = GlucoseBleService.instance;
  SyncService? _sync;

  @override
  void initState() {
    super.initState();
    _sync = SyncService(
        baseUrl: AppConfig.serverBaseUrl, token: AppConfig.syncToken);
  }

  @override
  void dispose() {
    _sync?.stopSync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Глюкометр')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ValueListenableBuilder<GlucoseStatus>(
            valueListenable: _ble.status,
            builder: (_, st, __) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(_icon(st), color: _color(st)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(_label(st),
                          style: theme.textTheme.titleMedium)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _ble.scanAndConnect,
                icon: const Icon(Icons.bluetooth),
                label: const Text('Подключить'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _ble.requestHistory,
                icon: const Icon(Icons.download),
                label: const Text('История'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _sync!.syncNow(),
                icon: const Icon(Icons.cloud_upload),
                label: const Text('На сервер'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextButton.icon(
                onPressed: _ble.disconnect,
                icon: const Icon(Icons.bluetooth_disabled),
                label: const Text('Отключить'),
              ),
            ),
          ]),
          const SizedBox(height: 24),
          Text('Журнал', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder<List<String>>(
            valueListenable: _ble.log,
            builder: (_, lines, __) => Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: lines.isEmpty
                    ? const Text('Пусто')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: lines
                            .map((l) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Text(l,
                                      style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12)),
                                ))
                            .toList(),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _icon(GlucoseStatus s) {
    switch (s) {
      case GlucoseStatus.connected:
        return Icons.link;
      case GlucoseStatus.scanning:
      case GlucoseStatus.connecting:
        return Icons.sync;
      case GlucoseStatus.notFound:
        return Icons.search_off;
      case GlucoseStatus.error:
        return Icons.error_outline;
      default:
        return Icons.bluetooth_searching;
    }
  }

  Color _color(GlucoseStatus s) {
    switch (s) {
      case GlucoseStatus.connected:
        return Colors.green;
      case GlucoseStatus.scanning:
      case GlucoseStatus.connecting:
        return Colors.blue;
      case GlucoseStatus.notFound:
      case GlucoseStatus.error:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _label(GlucoseStatus s) {
    switch (s) {
      case GlucoseStatus.idle:
        return 'Не подключено';
      case GlucoseStatus.scanning:
        return 'Поиск...';
      case GlucoseStatus.connecting:
        return 'Подключение...';
      case GlucoseStatus.connected:
        return 'Подключено';
      case GlucoseStatus.notFound:
        return 'Глюкометр не найден';
      case GlucoseStatus.error:
        return 'Ошибка';
    }
  }
}
