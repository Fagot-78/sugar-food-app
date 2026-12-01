import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../config.dart';
import '../models/sync_state.dart';

class SyncService {
  final String baseUrl;
  final String token;
  final DatabaseHelper _db = DatabaseHelper.instance;
  Timer? _timer;
  String? _deviceId;
  DateTime? _lastSyncAt;
  final List<SyncLogEntry> _logs = [];
  bool _isSyncing = false;

  // Callback для обновления UI
  Function(SyncState)? onStateChanged;

  SyncService({required this.baseUrl, required this.token});

  String get deviceId => _deviceId ?? 'unknown';
  bool get isSyncing => _isSyncing;
  List<SyncLogEntry> get logs => List.unmodifiable(_logs);

  Future<void> startPeriodicSync() async {
    await _ensureDeviceId();
    await _loadLastSyncAt();
    _log('Синхронизация запущена (каждые 15 минут)');
    _sync(); // Первая синхронизация сразу
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => _sync());
  }

  Future<void> stopSync() async {
    _timer?.cancel();
    _log('Синхронизация остановлена');
  }

  Future<void> syncNow() async {
    await _sync();
  }

  Future<void> _ensureDeviceId() async {
    if (_deviceId != null) return;
    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString('device_id');
    if (_deviceId == null) {
      _deviceId = _generateDeviceId();
      await prefs.setString('device_id', _deviceId!);
      _log('Создан device_id: $_deviceId');
    }
  }

  String _generateDeviceId() {
    // Простой уникальный ID на основе timestamp + random
    final now = DateTime.now().millisecondsSinceEpoch;
    return 'device_${now}_${now.hashCode.toRadixString(16)}';
  }

  Future<void> _loadLastSyncAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt('last_sync_at');
    if (ts != null) {
      _lastSyncAt = DateTime.fromMillisecondsSinceEpoch(ts);
    }
  }

  Future<void> _saveLastSyncAt(DateTime dt) async {
    _lastSyncAt = dt;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_sync_at', dt.millisecondsSinceEpoch);
  }

  void _log(String message, {bool isError = false}) {
    final entry = SyncLogEntry(
      timestamp: DateTime.now(),
      message: message,
      isError: isError,
    );
    _logs.insert(0, entry);
    // Храним только последние 100 записей
    if (_logs.length > 100) _logs.removeRange(100, _logs.length);
    _notifyState();
    print('[Sync] ${isError ? "ОШИБКА" : "INFO"}: $message');
  }

  void _notifyState() {
    // Асинхронно получаем счётчики pending
    _getPendingCounts().then((counts) {
      final state = SyncState(
        deviceId: _deviceId ?? 'unknown',
        lastSyncAt: _lastSyncAt,
        pendingSugarRecords: counts[0],
        pendingFoodEntries: counts[1],
        pendingManualProducts: counts[2],
        lastError: _logs.isNotEmpty && _logs.first.isError ? _logs.first.message : null,
        logs: _logs,
      );
      onStateChanged?.call(state);
    });
  }

  Future<List<int>> _getPendingCounts() async {
    try {
      final sugar = await _db.getAllUnsyncedSugarRecords();
      final food = await _db.getAllUnsyncedFoodEntries();
      // Для manual_products пока считаем все (нет флага synced)
      return [sugar.length, food.length, 0];
    } catch (_) {
      return [0, 0, 0];
    }
  }

  Future<void> _sync() async {
    if (_isSyncing) {
      _log('Синхронизация уже выполняется, пропускаем');
      return;
    }
    _isSyncing = true;
    _notifyState();

    try {
      // Проверяем связь с сервером
      final healthOk = await _checkHealth();
      if (!healthOk) {
        _log('Сервер недоступен, данные будут отправлены позже', isError: true);
        return;
      }

      _log('Начало синхронизации...');
      int errors = 0;

      // Каждая фаза изолирована: ошибка в одной не блокирует остальные
      Future<void> safe(String name, Future<void> Function() fn) async {
        try {
          await fn();
        } catch (e) {
          errors++;
          _log('$name: ошибка $e', isError: true);
        }
      }

      await safe('Push/Сахар', _pushSugarRecords);
      await safe('Push/Питание', _pushFoodEntries);
      await safe('Pull/Сахар', _pullSugarRecords);
      await safe('Pull/Питание', _pullFoodEntries);

      if (errors == 0) {
        _saveLastSyncAt(DateTime.now());
        _log('Синхронизация завершена успешно');
      } else {
        _log('Синхронизация завершена с ошибками ($errors)', isError: true);
      }
    } catch (e) {
      _log('Ошибка синхронизации: $e', isError: true);
    } finally {
      _isSyncing = false;
      _notifyState();
    }
  }

  Future<bool> _checkHealth() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/health'), headers: _headers)
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
        'X-Device-Id': _deviceId ?? '',
      };

  Future<void> _pushSugarRecords() async {
    final records = await _db.getAllUnsyncedSugarRecords();
    if (records.isEmpty) {
      _log('Сахар: нет изменений для отправки');
      return;
    }

    final payload = records.map((r) => r.toMap()).toList();
    final response = await http
        .post(
          Uri.parse('$baseUrl/api/sync/push/sugar'),
          headers: _headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      for (final r in records) {
        if (r.id != null) await _db.markSugarRecordSynced(r.id!);
      }
      _log('Сахар: отправлено ${records.length} записей');
    } else {
      _log('Сахар: ошибка отправки ${response.statusCode}', isError: true);
    }
  }

  Future<void> _pushFoodEntries() async {
    final entries = await _db.getAllUnsyncedFoodEntries();
    if (entries.isEmpty) {
      _log('Питание: нет изменений для отправки');
      return;
    }

    final payload = entries.map((e) => e.toMap()).toList();
    final response = await http
        .post(
          Uri.parse('$baseUrl/api/sync/push/food'),
          headers: _headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      for (final e in entries) {
        if (e.id != null) await _db.markFoodEntrySynced(e.id!);
      }
      _log('Питание: отправлено ${entries.length} записей');
    } else {
      _log('Питание: ошибка отправки ${response.statusCode}', isError: true);
    }
  }

  Future<void> _pullSugarRecords() async {
    final since = _lastSyncAt?.toIso8601String() ?? '';
    final response = await http
        .get(
          Uri.parse('$baseUrl/api/sync/pull/sugar?since=$since'),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Сахар: получено ${data.length} записей с сервера');
      for (final item in data) {
        await _db.upsertSugarRecordFromServer(item as Map<String, dynamic>);
      }
    } else {
      _log('Сахар: ошибка получения ${response.statusCode}', isError: true);
    }
  }

  Future<void> _pullFoodEntries() async {
    final since = _lastSyncAt?.toIso8601String() ?? '';
    final response = await http
        .get(
          Uri.parse('$baseUrl/api/sync/pull/food?since=$since'),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Питание: получено ${data.length} записей с сервера');
      for (final item in data) {
        await _db.upsertFoodEntryFromServer(item as Map<String, dynamic>);
      }
    } else {
      _log('Питание: ошибка получения ${response.statusCode}', isError: true);
    }
  }

  // ---- Бэкап ----

  Future<String?> exportBackup() async {
    try {
      final db = await _db.database;
      await db.close();

      final dir = await getApplicationDocumentsDirectory();
      final dbFile = File(path.join(dir.path, 'sugar_tracker.db'));

      if (!await dbFile.exists()) {
        _log('Бэкап: файл базы не найден', isError: true);
        return null;
      }

      // Копируем в Downloads
      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!await downloadsDir.exists()) {
        _log('Бэкап: папка Downloads недоступна', isError: true);
        return null;
      }

      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupFile = File(path.join(downloadsDir.path, 'sugar_tracker_backup_$timestamp.db'));
      await dbFile.copy(backupFile.path);

      _log('Бэкап сохранён: ${backupFile.path}');
      return backupFile.path;
    } catch (e) {
      _log('Ошибка бэкапа: $e', isError: true);
      return null;
    }
  }

  Future<bool> importBackup(String filePath) async {
    try {
      final sourceFile = File(filePath);
      if (!await sourceFile.exists()) {
        _log('Импорт: файл не найден', isError: true);
        return false;
      }

      final dir = await getApplicationDocumentsDirectory();
      final dbFile = File(path.join(dir.path, 'sugar_tracker.db'));

      await _db.close();
      await sourceFile.copy(dbFile.path);

      _log('Бэкап восстановлен из $filePath');
      return true;
    } catch (e) {
      _log('Ошибка импорта: $e', isError: true);
      return false;
    }
  }
}
