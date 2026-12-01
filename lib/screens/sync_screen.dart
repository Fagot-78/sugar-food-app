import 'package:flutter/material.dart';
import '../services/sync_service.dart';
import '../models/sync_state.dart';
import '../config.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  SyncService? _syncService;
  SyncState? _state;

  @override
  void initState() {
    super.initState();
    _initSync();
  }

  void _initSync() {
    _syncService = SyncService(
      baseUrl: AppConfig.serverBaseUrl,
      token: AppConfig.syncToken,
    );
    _syncService!.onStateChanged = (state) {
      if (mounted) {
        setState(() {
          _state = state;
        });
      }
    };
    _syncService!.startPeriodicSync();
  }

  @override
  void dispose() {
    _syncService?.stopSync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Синхронизация')),
      body: _state == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Статус
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Статус', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              _syncService?.isSyncing == true
                                  ? Icons.sync
                                  : Icons.cloud_done,
                              color: _syncService?.isSyncing == true
                                  ? Colors.blue
                                  : Colors.green,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _syncService?.isSyncing == true
                                        ? 'Синхронизация...'
                                        : 'Готово',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (_state!.lastSyncAt != null)
                                    Text(
                                      'Последняя: ${_formatDateTime(_state!.lastSyncAt!)}',
                                      style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 12),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Очередь
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Очередь синхронизации',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        _buildQueueRow('Записи сахара',
                            _state!.pendingSugarRecords),
                        _buildQueueRow(
                            'Записи питания', _state!.pendingFoodEntries),
                        _buildQueueRow('Ручные продукты',
                            _state!.pendingManualProducts),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Кнопка синхронизации
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _syncService?.isSyncing == true
                            ? null
                            : () => _syncService!.syncNow(),
                        icon: const Icon(Icons.sync),
                        label: const Text('Синхронизировать сейчас'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Лог
                Text('Лог синхронизации', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _state!.logs.isEmpty
                        ? const Text('Нет записей')
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _state!.logs.take(20).map((log) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      log.isError
                                          ? Icons.error
                                          : Icons.check_circle,
                                      color: log.isError
                                          ? Colors.red
                                          : Colors.green,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _formatTime(log.timestamp),
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade600),
                                          ),
                                          Text(
                                            log.message,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: log.isError
                                                  ? Colors.red
                                                  : null,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildQueueRow(String label, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: count > 0 ? Colors.orange.shade100 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: count > 0 ? Colors.orange.shade900 : Colors.grey.shade600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }
}
