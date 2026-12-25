import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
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
  Function(SyncState)? onStateChanged;

  SyncService({required this.baseUrl, required this.token});

  String get deviceId => _deviceId ?? 'unknown';
  bool get isSyncing => _isSyncing;
  List<SyncLogEntry> get logs => List.unmodifiable(_logs);

  Future<void> startPeriodicSync() async {
    await _ensureDeviceId();
    await _loadLastSyncAt();
    _log('Синхронизация запущена (каждые 15 минут)');
    _sync();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => _sync());
  }

  Future<void> stopSync() async { _timer?.cancel(); _log('Синхронизация остановлена'); }
  Future<void> syncNow() async { await _sync(); }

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
    final now = DateTime.now().millisecondsSinceEpoch;
    return 'device_${now}_${now.hashCode.toRadixString(16)}';
  }

  Future<void> _loadLastSyncAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt('last_sync_at');
    if (ts != null) _lastSyncAt = DateTime.fromMillisecondsSinceEpoch(ts);
  }

  Future<void> _saveLastSyncAt(DateTime dt) async {
    _lastSyncAt = dt;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_sync_at', dt.millisecondsSinceEpoch);
  }

  void _log(String message, {bool isError = false}) {
    final entry = SyncLogEntry(timestamp: DateTime.now(), message: message, isError: isError);
    _logs.insert(0, entry);
    if (_logs.length > 100) _logs.removeRange(100, _logs.length);
    _notifyState();
    print('[Sync] ${isError ? "ОШИБКА" : "INFO"}: $message');
  }

  void _notifyState() {
    _getPendingCounts().then((counts) {
      final state = SyncState(
        deviceId: _deviceId ?? 'unknown',
        lastSyncAt: _lastSyncAt,
        pendingSugarRecords: counts[0],
        pendingFoodEntries: counts[1],
        pendingManualProducts: counts[2],
        pendingDeletions: counts[3],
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
      final manual = await _db.getAllUnsyncedManualProducts();
      final deletions = await _db.getPendingDeletionsCount();
      return [sugar.length, food.length, manual.length, deletions];
    } catch (_) { return [0, 0, 0, 0]; }
  }

  Future<void> _sync() async {
    if (_isSyncing) { _log('Синхронизация уже выполняется, пропускаем'); return; }
    _isSyncing = true;
    _notifyState();
    try {
      final healthOk = await _checkHealth();
      if (!healthOk) { _log('Сервер недоступен, данные будут отправлены позже', isError: true); return; }
      _log('Начало синхронизации...');
      int errors = 0;
      Future<void> safe(String name, Future<void> Function() fn) async {
        try { await fn(); } catch (e) { errors++; _log('$name: ошибка $e', isError: true); }
      }
      await safe('Push/Сахар', _pushSugarRecords);
      await safe('Push/Питание (разовое)', _pushFoodEntries);
      await safe('Push/Питание (приёмы)', _pushMealEntries);
      await safe('Push/Питание (продукты)', _pushMealProducts);
      await safe('Push/Ручные продукты', _pushManualProducts);
      await safe('Push/Лекарства (приёмы)', _pushMedicationEntries);
      await safe('Push/Лекарства (продукты)', _pushMedicationProducts);
      await safe('Push/Удаления', _pushDeletions);
      await safe('Pull/Сахар', _pullSugarRecords);
      await safe('Pull/Питание (разовое)', _pullFoodEntries);
      await safe('Pull/Питание (приёмы)', _pullMealEntries);
      await safe('Pull/Питание (продукты)', _pullMealProducts);
      await safe('Pull/Ручные продукты', _pullManualProducts);
      await safe('Pull/Лекарства (приёмы)', _pullMedicationEntries);
      await safe('Pull/Лекарства (продукты)', _pullMedicationProducts);
      if (errors == 0) { _saveLastSyncAt(DateTime.now()); _log('Синхронизация завершена успешно'); }
      else { _log('Синхронизация завершена с ошибками ($errors)', isError: true); }
    } catch (e) { _log('Ошибка синхронизации: $e', isError: true); }
    finally { _isSyncing = false; _notifyState(); }
  }

  Future<bool> _checkHealth() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/health'), headers: _headers).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) { return false; }
  }

  Map<String, String> get _headers => {'Content-Type': 'application/json', 'Authorization': 'Bearer $token', 'X-Device-Id': _deviceId ?? ''};

  Future<void> _pushSugarRecords() async {
    final records = await _db.getAllUnsyncedSugarRecords();
    if (records.isEmpty) { _log('Сахар: нет изменений для отправки'); return; }
    final payload = records.map((r) => {'local_id': r.id, 'date_time': r.dateTime.toIso8601String(), 'value': r.value, 'unit': r.unit, 'context': r.context, 'note': r.note, 'updated_at': r.updatedAt.toIso8601String()}).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/sugar'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      for (final r in records) {
        final serverId = mapping[r.id.toString()];
        await _db.markSugarRecordSynced(r.id!, serverId: serverId is int ? serverId : null);
      }
      _log('Сахар: отправлено ${records.length} записей');
    } else { _log('Сахар: ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushMealEntries() async {
    final entries = await _db.getAllUnsyncedMealEntries();
    if (entries.isEmpty) { _log('Питание (приёмы): нет изменений для отправки'); return; }
    final nowIso = DateTime.now().toIso8601String();
    final payload = entries.map((e) => {'local_id': e['id'], 'date': e['date'], 'meal_type': e['meal_type'], 'created_at': e['created_at'], 'updated_at': e['updated_at'] ?? nowIso}).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/meal_entries'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      final errors = (result['errors'] as int?) ?? 0;
      for (final e in entries) {
        final localId = e['id'] as int;
        final serverId = mapping[localId.toString()];
        if (serverId is int) await _db.markMealEntrySynced(localId, serverId: serverId);
      }
      if (errors > 0) _log('Питание (приёмы): отправлено ${mapping.length} из ${entries.length}, ошибок $errors', isError: true);
      else _log('Питание (приёмы): отправлено ${mapping.length}');
    } else { _log('Питание (приёмы): ошибка отправки ${response.statusCode}', isError: true); }
  }

  /// Возвращает server_id приёма пищи по его локальному id (или null).
  Future<int?> _mealServerId(int localMealId) async {
    try {
      final db = await _db.database;
      final r = await db.query('meal_entries', columns: ['server_id'],
          where: 'id = ?', whereArgs: [localMealId], limit: 1);
      if (r.isEmpty) return null;
      return r.first['server_id'] as int?;
    } catch (_) { return null; }
  }

  Future<int?> _medicationServerId(int localMedId) async {
    try {
      final db = await _db.database;
      final r = await db.query('medication_entries', columns: ['server_id'],
          where: 'id = ?', whereArgs: [localMedId], limit: 1);
      if (r.isEmpty) return null;
      return r.first['server_id'] as int?;
    } catch (_) { return null; }
  }

  Future<void> _pushMealProducts() async {
    final products = await _db.getAllUnsyncedMealProducts();
    if (products.isEmpty) { _log('Питание (продукты): нет изменений для отправки'); return; }
    final nowIso = DateTime.now().toIso8601String();
    // meal_server_id передаём, чтобы сервер привязал продукт к приёму даже после
    // восстановления из бэкапа (когда локальные id не совпадают с серверными).
    final payload = <Map<String, dynamic>>[];
    for (final p in products) {
      final mealServerId = await _mealServerId(p['meal_id'] as int);
      payload.add({
        'local_id': p['id'],
        'meal_local_id': p['meal_id'],
        'meal_server_id': mealServerId,
        'product_name': p['product_name'],
        'weight_g': p['weight_g'],
        'kcal': p['kcal'],
        'proteins': p['proteins'],
        'fats': p['fats'],
        'carbs': p['carbs'],
        'sugars': p['sugars'],
        'gn_per_100g': p['gn_per_100g'],
        'updated_at': p['updated_at'] ?? nowIso
      });
    }
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/meal_products'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      final errors = (result['errors'] as int?) ?? 0;
      for (final p in products) {
        final localId = p['id'] as int;
        final serverId = mapping[localId.toString()];
        if (serverId is int) await _db.markMealProductSynced(localId, serverId: serverId);
      }
      if (errors > 0) _log('Питание (продукты): отправлено ${mapping.length} из ${products.length}, ошибок $errors', isError: true);
      else _log('Питание (продукты): отправлено ${mapping.length}');
    } else { _log('Питание (продукты): ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushManualProducts() async {
    final products = await _db.getAllUnsyncedManualProducts();
    if (products.isEmpty) { _log('Ручные продукты: нет изменений для отправки'); return; }
    final payload = products.map((p) => {'local_id': p['id'], 'name': p['name'], 'kcal': p['kcal'], 'proteins': p['proteins'], 'fats': p['fats'], 'carbs': p['carbs'], 'sugars': p['sugars'], 'gi': p['gi'], 'created_at': p['created_at']}).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/manual_products'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      for (final p in products) {
        final localId = p['id'] as int;
        final serverId = mapping[localId.toString()];
        await _db.markManualProductSynced(localId, serverId: serverId is int ? serverId : null);
      }
      _log('Ручные продукты: отправлено ${products.length}');
    } else { _log('Ручные продукты: ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushMedicationEntries() async {
    final entries = await _db.getAllUnsyncedMedicationEntries();
    if (entries.isEmpty) { _log('Лекарства (приёмы): нет изменений для отправки'); return; }
    final nowIso = DateTime.now().toIso8601String();
    final payload = entries.map((e) => {'local_id': e['id'], 'date_time': e['date_time'], 'created_at': e['created_at'], 'updated_at': e['updated_at'] ?? nowIso}).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/medication_entries'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      for (final e in entries) {
        final localId = e['id'] as int;
        final serverId = mapping[localId.toString()];
        if (serverId is int) await _db.markMedicationEntrySynced(localId, serverId: serverId);
      }
      _log('Лекарства (приёмы): отправлено ${entries.length}');
    } else { _log('Лекарства (приёмы): ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushMedicationProducts() async {
    final products = await _db.getAllUnsyncedMedicationProducts();
    if (products.isEmpty) { _log('Лекарства (продукты): нет изменений для отправки'); return; }
    final nowIso = DateTime.now().toIso8601String();
    // Передаём полный набор полей (вариант, доза в мг и т.д.) и server_id приёма.
    final payload = <Map<String, dynamic>>[];
    for (final p in products) {
      final medServerId = await _medicationServerId(p['medication_id'] as int);
      payload.add({
        'local_id': p['id'],
        'medication_local_id': p['medication_id'],
        'medication_server_id': medServerId,
        'product_name': p['product_name'],
        'mnn': p['mnn'],
        'dosage_form': p['dosage_form'],
        'amount': p['amount'],
        'unit': p['unit'],
        'dosage': p['dosage'],
        'variant_id': p['variant_id'],
        'dose_text': p['dose_text'],
        'mg_total': p['mg_total'],
        'base_unit': p['base_unit'],
        'pack_size': p['pack_size'],
        'updated_at': p['updated_at'] ?? nowIso
      });
    }
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/medication_products'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      for (final p in products) {
        final localId = p['id'] as int;
        final serverId = mapping[localId.toString()];
        if (serverId is int) await _db.markMedicationProductSynced(localId, serverId: serverId);
      }
      _log('Лекарства (продукты): отправлено ${products.length}');
    } else { _log('Лекарства (продукты): ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushFoodEntries() async {
    final entries = await _db.getAllUnsyncedFoodEntries();
    if (entries.isEmpty) { _log('Питание (разовое): нет изменений для отправки'); return; }
    final nowIso = DateTime.now().toIso8601String();
    final payload = entries.map((e) { final m = e.toMap(); return {'local_id': m['id'], 'date_time': m['date_time'], 'product_json': m['product_json'], 'grams': m['grams'], 'updated_at': m['updated_at'] ?? nowIso}; }).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/push/food'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final mapping = (result['mapping'] as Map<String, dynamic>?) ?? const {};
      final errors = (result['errors'] as int?) ?? 0;
      for (final e in entries) {
        final localId = e.id!;
        final serverId = mapping[localId.toString()];
        if (serverId is int) { await _db.markFoodEntrySynced(localId); await _db.setFoodEntryServerId(localId, serverId); }
      }
      if (errors > 0) _log('Питание (разовое): отправлено ${mapping.length} из ${entries.length}, ошибок $errors', isError: true);
      else _log('Питание (разовое): отправлено ${mapping.length}');
    } else { _log('Питание (разовое): ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pushDeletions() async {
    final deletions = await _db.getPendingDeletions();
    if (deletions.isEmpty) { _log('Удаления: нет pending'); return; }
    final payload = deletions.map((d) => {'table_name': d['table_name'], 'local_id': d['server_id']}).toList();
    final response = await http.post(Uri.parse('$baseUrl/api/sync/delete'), headers: _headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final ids = deletions.map((d) => d['id'] as int).toList();
      await _db.clearPendingDeletions(ids);
      _log('Удаления: отправлено ${deletions.length}');
    } else { _log('Удаления: ошибка отправки ${response.statusCode}', isError: true); }
  }

  Future<void> _pullSugarRecords() async {
    final since = _lastSyncAt?.toIso8601String() ?? '';
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/sugar?since=$since'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Сахар: получено ${data.length}');
      for (final item in data) { await _db.upsertSugarRecordFromServer(item as Map<String, dynamic>); }
    } else { _log('Сахар: ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullMealEntries() async {
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/meal_entries'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Питание (приёмы): получено ${data.length}');
      for (final item in data) { await _db.upsertMealEntryFromServer(item as Map<String, dynamic>, myDeviceId: _deviceId); }
    } else { _log('Питание (приёмы): ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullMealProducts() async {
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/meal_products'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Питание (продукты): получено ${data.length}');
      for (final item in data) { await _db.upsertMealProductFromServer(item as Map<String, dynamic>, myDeviceId: _deviceId); }
    } else { _log('Питание (продукты): ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullManualProducts() async {
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/manual_products'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Ручные продукты: получено ${data.length}');
      for (final item in data) { await _db.upsertManualProductFromServer(item as Map<String, dynamic>); }
    } else { _log('Ручные продукты: ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullMedicationEntries() async {
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/medication_entries'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Лекарства (приёмы): получено ${data.length}');
      for (final item in data) { await _db.upsertMedicationEntryFromServer(item as Map<String, dynamic>, myDeviceId: _deviceId); }
    } else { _log('Лекарства (приёмы): ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullMedicationProducts() async {
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/medication_products'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Лекарства (продукты): получено ${data.length}');
      for (final item in data) { await _db.upsertMedicationProductFromServer(item as Map<String, dynamic>, myDeviceId: _deviceId); }
    } else { _log('Лекарства (продукты): ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<void> _pullFoodEntries() async {
    final since = _lastSyncAt?.toIso8601String() ?? '';
    final response = await http.get(Uri.parse('$baseUrl/api/sync/pull/food?since=$since'), headers: _headers).timeout(const Duration(seconds: 30));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      _log('Питание (разовое): получено ${data.length}');
      for (final item in data) { await _db.upsertFoodEntryFromServer(item as Map<String, dynamic>); }
    } else { _log('Питание (разовое): ошибка получения ${response.statusCode}', isError: true); }
  }

  Future<String?> exportBackup() async {
    try {
      final db = await _db.database;
      await db.close();
      final dir = await getApplicationDocumentsDirectory();
      final dbFile = File(path.join(dir.path, 'sugar_tracker.db'));
      if (!await dbFile.exists()) { _log('Бэкап: файл базы не найден', isError: true); return null; }
      final downloadsDir = Directory('/storage/emulated/0/Download');
      if (!await downloadsDir.exists()) { _log('Бэкап: папка Downloads недоступна', isError: true); return null; }
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupFile = File(path.join(downloadsDir.path, 'sugar_tracker_backup_$timestamp.db'));
      await dbFile.copy(backupFile.path);
      _log('Бэкап сохранён: ${backupFile.path}');
      return backupFile.path;
    } catch (e) { _log('Ошибка бэкапа: $e', isError: true); return null; }
  }

  Future<bool> importBackup(String filePath) async {
    try {
      final sourceFile = File(filePath);
      if (!await sourceFile.exists()) { _log('Импорт: файл не найден', isError: true); return false; }
      final dir = await getApplicationDocumentsDirectory();
      final dbFile = File(path.join(dir.path, 'sugar_tracker.db'));
      await _db.close();
      await sourceFile.copy(dbFile.path);
      _log('Бэкап восстановлен из $filePath');
      return true;
    } catch (e) { _log('Ошибка импорта: $e', isError: true); return false; }
  }
}
