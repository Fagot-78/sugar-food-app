import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';
import '../models/food_entry.dart';

class SyncService {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final String _baseUrl;
  final String _token;
  Timer? _timer;
  bool _isSyncing = false;

  SyncService({required String baseUrl, required String token})
      : _baseUrl = baseUrl,
        _token = token;

  Future<bool> get isServerReachable async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/health'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> startPeriodicSync() async {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => syncIfNeeded());
    // Initial sync
    await syncIfNeeded();
  }

  void stopSync() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> syncIfNeeded() async {
    if (_isSyncing) return;
    final reachable = await isServerReachable;
    if (!reachable) return;

    _isSyncing = true;
    try {
      await _syncSugarRecords();
      await _syncFoodEntries();
    } catch (e) {
      // Log sync error
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _syncSugarRecords() async {
    final unsynced = await _db.getAllUnsyncedSugarRecords();
    if (unsynced.isEmpty) return;

    for (final record in unsynced) {
      try {
        final response = await http
            .post(
              Uri.parse('$_baseUrl/api/sync/sugar'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $_token',
              },
              body: jsonEncode(record.toMap()),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          await _db.markSugarRecordSynced(record.id!);
        }
      } catch (_) {}
    }
  }

  Future<void> _syncFoodEntries() async {
    final unsynced = await _db.getAllUnsyncedFoodEntries();
    if (unsynced.isEmpty) return;

    for (final entry in unsynced) {
      try {
        final response = await http
            .post(
              Uri.parse('$_baseUrl/api/sync/food'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $_token',
              },
              body: jsonEncode(entry.toMap()),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          await _db.markFoodEntrySynced(entry.id!);
        }
      } catch (_) {}
    }
  }

  Future<void> pullFromServer() async {
    if (_isSyncing) return;
    _isSyncing = true;
    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/api/sync/pull?since=2020-01-01T00:00:00'),
            headers: {
              'Authorization': 'Bearer $_token',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final sugarRecords = data['sugar_records'] as List? ?? [];
        final foodEntries = data['food_entries'] as List? ?? [];

        for (final record in sugarRecords) {
          await _db.upsertSugarRecordFromServer(record);
        }
        for (final entry in foodEntries) {
          await _db.upsertFoodEntryFromServer(entry);
        }
      }
    } catch (_) {
    } finally {
      _isSyncing = false;
    }
  }
}
