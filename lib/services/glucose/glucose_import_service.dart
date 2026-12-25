import 'package:shared_preferences/shared_preferences.dart';
import '../../database/database_helper.dart';
import '../../models/sugar_record.dart';
import '../../utils/app_logger.dart';
import 'glucose_parser.dart';

class GlucoseImportService {
  static final instance = GlucoseImportService._();
  GlucoseImportService._();
  final DatabaseHelper _db = DatabaseHelper.instance;

  /// Возвращает true, если запись реально добавлена (не дубль).
  Future<bool> importPacket(GlucosePacket p) async {
    final dtIso = p.time.toIso8601String();
    final val = double.parse(p.valueMmol.toStringAsFixed(1));
    final db = await _db.database;
    final dup = await db.query(
      'sugar_records',
      where: 'visible != 0 AND date_time = ? AND value = ?',
      whereArgs: [dtIso, val],
      limit: 1,
    );
    if (dup.isNotEmpty) return false;

    await _db.insertSugarRecord(SugarRecord(
      dateTime: p.time,
      value: val,
      unit: 'mmol/L',
      context: 'other',
      note: 'meter',
    ));
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('glucometer_last_seq') ?? 0;
    if (p.sequence > last) {
      await prefs.setInt('glucometer_last_seq', p.sequence);
    }
    await AppLogger.log(
      'Глюкометр: +$val ммоль/л от $dtIso (seq=${p.sequence})',
      level: 'SUCCESS',
    );
    return true;
  }
}
