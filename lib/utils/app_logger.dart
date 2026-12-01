import 'dart:io';
import 'package:path_provider/path_provider.dart';

class AppLogger {
  static File? _logFile;
  static final List<String> _recentLogs = [];
  static const int maxRecentLogs = 100;

  static Future<File> _getLogFile() async {
    if (_logFile != null) return _logFile!;
    final dir = await getApplicationDocumentsDirectory();
    _logFile = File('${dir.path}/app_log.txt');
    return _logFile!;
  }

  static Future<void> log(String message, {String level = 'INFO'}) async {
    final timestamp = DateTime.now().toIso8601String();
    final entry = '[$timestamp] [$level] $message\n';

    _recentLogs.insert(0, entry.trim());
    if (_recentLogs.length > maxRecentLogs) {
      _recentLogs.removeRange(maxRecentLogs, _recentLogs.length);
    }

    try {
      final file = await _getLogFile();
      await file.writeAsString(entry, mode: FileMode.append);
    } catch (e) {
      print('Logger error: $e');
    }
  }

  static List<String> getRecentLogs() => List.unmodifiable(_recentLogs);

  static Future<String> readLogFile() async {
    try {
      final file = await _getLogFile();
      if (await file.exists()) {
        return await file.readAsString();
      }
      return 'Лог-файл не найден';
    } catch (e) {
      return 'Ошибка чтения лога: $e';
    }
  }

  static Future<void> clearLogs() async {
    _recentLogs.clear();
    try {
      final file = await _getLogFile();
      if (await file.exists()) {
        await file.writeAsString('');
      }
    } catch (e) {
      print('Logger clear error: $e');
    }
  }
}
