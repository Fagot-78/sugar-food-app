import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';
import '../models/meal_entry.dart';
import '../models/medication_entry.dart';
import '../models/food_entry.dart';

// ===================== ЦВЕТА ИЗ ПРИЛОЖЕНИЯ =====================
const PdfColor _kSugarLine = PdfColor.fromInt(0xFF006A60); // theme.primary (teal seed)
const PdfColor _kDotOk = PdfColor.fromInt(0xFF4CAF50); // Colors.green
const PdfColor _kDotBad = PdfColor.fromInt(0xFFF44336); // Colors.red
const PdfColor _kGrid = PdfColor.fromInt(0xFFBDBDBD); // сетка линейных графиков
const PdfColor _kGridBar = PdfColor.fromInt(0xFFEEEEEE); // grey.shade200 (бар-чарт)
const PdfColor _kHourly = PdfColor.fromInt(0xFF8E24AA); // purple.shade600
const PdfColor _kCalorie = PdfColor.fromInt(0xFFFF9800); // Colors.orange
const PdfColor _kGnLine = PdfColor.fromInt(0xFF00796B); // teal.shade700

class ExportService {
  final DatabaseHelper _db = DatabaseHelper.instance;

  // ===================== ШКАЛЫ ГН =====================
  /// Приём пищи: ≤10 низкая, 11–19 средняя, ≥20 высокая
  PdfColor _gnMealColor(double gn) {
    if (gn <= 10) return PdfColors.green700;
    if (gn <= 19) return PdfColors.orange700;
    return PdfColors.red700;
  }

  String _gnMealLabel(double gn) {
    if (gn <= 10) return 'низкая';
    if (gn <= 19) return 'средняя';
    return 'высокая';
  }

  /// День: ≤80 низкая, 81–119 средняя, ≥120 высокая
  PdfColor _gnDayColor(double gn) {
    if (gn <= 80) return PdfColors.green700;
    if (gn <= 119) return PdfColors.orange700;
    return PdfColors.red700;
  }

  String _gnDayLabel(double gn) {
    if (gn <= 80) return 'низкая';
    if (gn <= 119) return 'средняя';
    return 'высокая';
  }

  /// Альфа-смешивание с белым (фон страницы) — для заливок под линией
  PdfColor _tint(PdfColor c, double a) => PdfColor(
        c.red + (1 - c.red) * (1 - a),
        c.green + (1 - c.green) * (1 - a),
        c.blue + (1 - c.blue) * (1 - a),
      );

  Future<void> showPdfExportDialog(BuildContext context) async {
    final now = DateTime.now();
    DateTimeRange range = DateTimeRange(
        start: now.subtract(const Duration(days: 7)), end: now);
    String? saveDir;
    bool loading = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Экспорт отчёта в PDF'),
          content: loading
              ? const SizedBox(
                  height: 80,
                  child: Column(children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Генерация отчёта...')
                  ]))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Период отчёта:'),
                    const SizedBox(height: 4),
                    Text(
                        '${DateFormat('dd.MM.yyyy').format(range.start)} — ${DateFormat('dd.MM.yyyy').format(range.end)}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    const Text('Папка сохранения:'),
                    const SizedBox(height: 4),
                    Text(saveDir ?? 'Downloads (по умолчанию)',
                        style: TextStyle(
                            fontSize: 12,
                            color: saveDir != null
                                ? Colors.teal
                                : Colors.grey.shade600))
                  ],
                ),
          actions: [
            if (!loading)
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Отмена')),
            if (!loading)
              FilledButton(
                onPressed: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange: range,
                  );
                  if (picked != null) setStateDialog(() => range = picked);
                },
                child: const Text('Период'),
              ),
            if (!loading)
              OutlinedButton.icon(
                onPressed: () async {
                  final dir = await FilePicker.platform.getDirectoryPath();
                  if (dir != null) setStateDialog(() => saveDir = dir);
                },
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Папка'),
              ),
            if (!loading)
              FilledButton.icon(
                onPressed: () async {
                  setStateDialog(() => loading = true);
                  try {
                    final path = await generateAndSavePdf(
                        range.start,
                        DateTime(range.end.year, range.end.month,
                            range.end.day, 23, 59, 59),
                        dir: saveDir);
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Отчёт сохранён: $path')));
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setStateDialog(() => loading = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Ошибка: $e')));
                    }
                  }
                },
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Создать PDF'),
              ),
          ],
        ),
      ),
    );
  }

  Future<String> generateAndSavePdf(DateTime start, DateTime end,
      {String? dir}) async {
    final pdfData = await generatePdf(start, end);
    String targetDir = dir ?? '/storage/emulated/0/Download';
    if (targetDir.startsWith('content://') ||
        targetDir.startsWith('file://')) {
      targetDir = '/storage/emulated/0/Download';
    }
    if (!(await Directory(targetDir).exists())) {
      targetDir = '/storage/emulated/0/Download';
    }
    final ts = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await File('$targetDir/otchet_chernova_$ts.pdf').writeAsBytes(pdfData);
    return 'Папка "${targetDir.split('/').lastWhere((s) => s.isNotEmpty, orElse: () => targetDir)}" · otchet_chernova_$ts.pdf';
  }

  Future<Uint8List> generatePdf(DateTime start, DateTime end) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final theme = pw.ThemeData.withFont(base: font, bold: font);

    double minSugar = 4.0, maxSugar = 7.0, calorieGoal = 2500.0;
    double minCalorieGoal = 1500.0;
    try {
      final prefs = await SharedPreferences.getInstance();
      minSugar = prefs.getDouble('min_sugar') ?? 4.0;
      maxSugar = prefs.getDouble('max_sugar') ?? 7.0;
      calorieGoal = prefs.getDouble('calorie_max') ?? 2500.0;
      minCalorieGoal = prefs.getDouble('calorie_min') ?? 1500.0;
    } catch (_) {}

    final allSugar = await _db.getSugarRecords();
    final allMeals = await _db.getAllMealEntries();
    final allMed = await _db.getAllMedicationEntries();
    final allFood = await _db.getFoodEntries();

    final sugar = allSugar
        .where((r) => !r.dateTime.isBefore(start) && !r.dateTime.isAfter(end))
        .toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final meals = allMeals
        .where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end))
        .toList();
    final medications = allMed
        .where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end))
        .toList();
    final foodEntries = allFood
        .where((e) => !e.dateTime.isBefore(start) && !e.dateTime.isAfter(end))
        .toList();

    final periodStart = DateTime(start.year, start.month, start.day);
    final periodEnd = DateTime(end.year, end.month, end.day);
    final daysCount = periodEnd.difference(periodStart).inDays + 1;
    final periodDays =
        end.difference(start).inDays <= 0 ? 1.0 : end.difference(start).inDays.toDouble();

    // ---------- Сахар: сводка ----------
    final avgSugar = sugar.isNotEmpty
        ? sugar.map((r) => r.value).reduce((a, b) => a + b) / sugar.length
        : 0.0;
    final minSugarVal = sugar.isNotEmpty
        ? sugar.map((r) => r.value).reduce((a, b) => a < b ? a : b)
        : 0.0;
    final maxSugarVal = sugar.isNotEmpty
        ? sugar.map((r) => r.value).reduce((a, b) => a > b ? a : b)
        : 0.0;
    final inNorm =
        sugar.where((r) => r.value >= minSugar && r.value <= maxSugar).length;

    // ---------- Сахар по часам ----------
    final hourSums = <int, double>{};
    final hourCounts = <int, int>{};
    for (final r in sugar) {
      final h = r.dateTime.hour;
      hourSums[h] = (hourSums[h] ?? 0) + r.value;
      hourCounts[h] = (hourCounts[h] ?? 0) + 1;
    }
    final hourly = <_Pt>[];
    for (int h = 0; h < 24; h++) {
      if (hourCounts.containsKey(h)) {
        hourly.add(_Pt(h.toDouble(), hourSums[h]! / hourCounts[h]!));
      }
    }

    // ---------- Сахар по типу замера ----------
    final ctxSums = <String, double>{};
    final ctxCounts = <String, int>{};
    for (final r in sugar) {
      final c = r.context.isEmpty ? 'other' : r.context;
      ctxSums[c] = (ctxSums[c] ?? 0) + r.value;
      ctxCounts[c] = (ctxCounts[c] ?? 0) + 1;
    }
    final bars = <_BarItem>[];
    for (final m in _contextMeta) {
      if (ctxCounts.containsKey(m.key)) {
        bars.add(_BarItem(
          label: m.label,
          value: ctxSums[m.key]! / ctxCounts[m.key]!,
          count: ctxCounts[m.key]!,
          color: m.color,
        ));
      }
    }

    // ---------- Питание: по дням (как в SummaryScreen — по приёмам пищи) ----------
    final mealsByDay = <DateTime, List<MealEntry>>{};
    for (final m in meals) {
      final d = DateTime(m.dateTime.year, m.dateTime.month, m.dateTime.day);
      mealsByDay.putIfAbsent(d, () => []).add(m);
    }
    final calByDay = <DateTime, double>{};
    final gnByDay = <DateTime, double>{};
    double totalCal = 0, totalProt = 0, totalFat = 0, totalCarb = 0, totalGn = 0;
    int daysWithinGoal = 0;
    for (final e in mealsByDay.entries) {
      final dc = e.value.fold(0.0, (s, m) => s + m.totalCalories);
      calByDay[e.key] = dc;
      gnByDay[e.key] = e.value.fold(0.0, (s, m) => s + m.totalGn);
      totalCal += dc;
      totalProt += e.value.fold(0.0, (s, m) => s + m.totalProteins);
      totalFat += e.value.fold(0.0, (s, m) => s + m.totalFats);
      totalCarb += e.value.fold(0.0, (s, m) => s + m.totalCarbs);
      totalGn += gnByDay[e.key]!;
      if (dc >= minCalorieGoal && dc <= calorieGoal) daysWithinGoal++;
    }
    final daysWithMeals = mealsByDay.length;
    final avgCal = daysWithMeals > 0 ? totalCal / daysWithMeals : 0.0;
    final avgProt = daysWithMeals > 0 ? totalProt / daysWithMeals : 0.0;
    final avgFat = daysWithMeals > 0 ? totalFat / daysWithMeals : 0.0;
    final avgCarb = daysWithMeals > 0 ? totalCarb / daysWithMeals : 0.0;
    final avgGn = daysWithMeals > 0 ? totalGn / daysWithMeals : 0.0;

    final sortedDays = calByDay.keys.toList()..sort();
    final calSpots = <_Pt>[];
    final gnSpots = <_Pt>[];
    for (final d in sortedDays) {
      final x = d.difference(periodStart).inDays.toDouble();
      calSpots.add(_Pt(x, calByDay[d]!));
      gnSpots.add(_Pt(x, gnByDay[d] ?? 0));
    }

    final medMap = <String, String>{};
    for (final entry in medications) {
      for (final item in entry.items) {
        medMap[item.productName] =
            (item.dosage != null && item.dosage!.isNotEmpty)
                ? item.dosage!
                : '${item.amount} ${item.unit}';
      }
    }

    // ---------- Дневник ----------
    final diaryEntries = <_Diary>[];
    for (final r in sugar) {
      diaryEntries.add(_Diary(_DType.sugar, r.dateTime, sugar: r));
    }
    for (final m in meals) {
      diaryEntries.add(_Diary(_DType.food, m.dateTime, meal: m));
    }
    for (final e in foodEntries) {
      diaryEntries.add(_Diary(_DType.food, e.dateTime, food: e));
    }
    for (final med in medications) {
      for (final item in med.items) {
        diaryEntries.add(_Diary(_DType.med, med.dateTime, medItem: item));
      }
    }
    diaryEntries.sort((a, b) => a.dt.compareTo(b.dt));
    final byDay = <String, List<_Diary>>{};
    for (final e in diaryEntries) {
      byDay.putIfAbsent(DateFormat('yyyy-MM-dd').format(e.dt), () => []).add(e);
    }
    final dayKeys = byDay.keys.toList()..sort();

    // ==================== СТРАНИЦА 1: САХАР ====================
    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
          style: const pw.TextStyle(fontSize: 8),
          textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Отчёт Чернова Сергея Витальевича',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(
            'Дата формирования: ${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.now())}'),
        pw.Text(
            'Период: ${DateFormat('dd.MM.yyyy').format(start)} — ${DateFormat('dd.MM.yyyy').format(end)} ($daysCount дн.)'),
        pw.SizedBox(height: 10),
        pw.Divider(),
        pw.SizedBox(height: 10),
        pw.Text('Сахар',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        _sugarStatsCard(avgSugar, minSugarVal, maxSugarVal, inNorm,
            sugar.length, minSugar, maxSugar),
        pw.SizedBox(height: 10),
        if (medMap.isNotEmpty) ...[
          pw.Text('Принимаемые лекарства:',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text(medMap.entries.map((e) => '${e.key} ${e.value}').join('; '),
              style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 10),
        ],
        if (sugar.isNotEmpty) ...[
          _sugarChart(sugar, minSugar, maxSugar),
          pw.SizedBox(height: 18),
        ],
        if (hourly.isNotEmpty) ...[
          _hourlyChart(hourly, minSugar, maxSugar),
          pw.SizedBox(height: 18),
        ],
        if (bars.isNotEmpty) _contextChart(bars),
      ],
    ));

    // ==================== СТРАНИЦА 2: ПИТАНИЕ ====================
    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
          style: const pw.TextStyle(fontSize: 8),
          textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Питание',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        _nutritionStatsCard(avgCal, avgProt, avgFat, avgCarb, avgGn,
            daysWithMeals, daysWithinGoal, calorieGoal, minCalorieGoal),
        pw.SizedBox(height: 16),
        if (calSpots.isNotEmpty) ...[
          _calorieChart(calSpots, periodDays, periodStart, minCalorieGoal, calorieGoal),
          pw.SizedBox(height: 18),
        ],
        if (gnSpots.isNotEmpty) _gnChart(gnSpots, periodDays, periodStart),
      ],
    ));

    // ==================== СТРАНИЦЫ 3+: ДНЕВНИК ====================
    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
          style: const pw.TextStyle(fontSize: 8),
          textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Дневник',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        if (dayKeys.isEmpty)
          pw.Text('Нет записей за выбранный период')
        else
          ...dayKeys.expand((key) => _buildDay(byDay[key]!, key)),
      ],
    ));

    return pdf.save();
  }

  // ===================== 1. ГРАФИК УРОВНЯ САХАРА (SugarGraph) =====================
  pw.Widget _sugarChart(List<SugarRecord> sorted, double lo, double hi) {
    const dayMs = 1000 * 60 * 60 * 24;
    final first = sorted.first.dateTime;
    final last = sorted.last.dateTime;
    final spanDays = last.difference(first).inMilliseconds / dayMs;
    final maxDays = spanDays <= 0 ? 1.0 : spanDays;

    final pts = sorted
        .map((r) => _Pt(
            r.dateTime.difference(first).inMilliseconds / dayMs, r.value))
        .toList();

    final values = sorted.map((r) => r.value).toList();
    final vMin = values.reduce((a, b) => a < b ? a : b);
    final vMax = values.reduce((a, b) => a > b ? a : b);
    final pad = ((vMax - vMin).abs() < 1 ? 1.0 : (vMax - vMin) * 0.15);
    final loBound = vMin < lo ? vMin : lo;
    final hiBound = vMax > hi ? vMax : hi;
    final minY = (loBound - pad) < 0 ? 0.0 : (loBound - pad).floorToDouble();
    final maxY = (hiBound + pad).ceilToDouble();

    final xLabels = <MapEntry<double, String>>[];
    for (int i = 0; i <= 6; i++) {
      final xv = maxDays * i / 6;
      final d = first.add(Duration(milliseconds: (xv * dayMs).toInt()));
      xLabels.add(MapEntry(xv, '${d.day}/${d.month}'));
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('График уровня сахара',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      _lineChart(
        data: pts,
        minX: 0,
        maxX: maxDays,
        minY: minY,
        maxY: maxY,
        lineColor: _kSugarLine,
        lineWidth: 2,
        curved: false,
        dotColor: (y) => (y >= lo && y <= hi) ? _kDotOk : _kDotBad,
        dotRadius: 4,
        dotStroke: 1,
        yLabelFmt: (v) => v.toStringAsFixed(1),
        xLabels: xLabels,
        height: 220,
        hLines: [
          (y: lo, color: PdfColors.green700),
          (y: hi, color: PdfColors.red700),
        ],
      ),
    ]);
  }

  // ===================== 2. САХАР ПО ЧАСАМ СУТОК =====================
  pw.Widget _hourlyChart(List<_Pt> pts, double lo, double hi) {
    final ys = pts.map((p) => p.y).toList();
    final vMin = ys.reduce((a, b) => a < b ? a : b);
    final vMax = ys.reduce((a, b) => a > b ? a : b);
    final loBound = vMin < lo ? vMin : lo;
    final hiBound = vMax > hi ? vMax : hi;
    final pad = ((hiBound - loBound).abs() < 1 ? 1.0 : (hiBound - loBound) * 0.2);
    final minY = (loBound - pad) < 0 ? 0.0 : (loBound - pad);
    final maxY = hiBound + pad;

    final xLabels = <MapEntry<double, String>>[];
    for (int h = 0; h <= 21; h += 3) {
      xLabels.add(MapEntry(h.toDouble(), '${h.toString().padLeft(2, '0')}:00'));
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Сахар по часам суток',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 3),
      pw.Text('Среднее значение сахара в каждый час за выбранный период',
          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      pw.SizedBox(height: 8),
      _lineChart(
        data: pts,
        minX: 0,
        maxX: 23,
        minY: minY,
        maxY: maxY,
        lineColor: _kHourly,
        areaColor: _tint(_kHourly, 0.08),
        lineWidth: 3,
        curved: true,
        smoothK: 0.25,
        showVerticalGrid: true,
        verticalStep: 3,
        dotColor: (y) => (y >= lo && y <= hi) ? _kDotOk : _kDotBad,
        dotRadius: 4,
        dotStroke: 1,
        yLabelFmt: (v) => v.toStringAsFixed(1),
        xLabels: xLabels,
        height: 220,
        hLines: [
          (y: lo, color: PdfColors.green700),
          (y: hi, color: PdfColors.red700),
        ],
      ),
    ]);
  }

  // ===================== 3. САХАР ПО ТИПУ ЗАМЕРА (бар-чарт) =====================
  static const List<({String key, String label, PdfColor color})> _contextMeta = [
    (key: 'fasting', label: 'Натощак', color: PdfColor.fromInt(0xFF1E88E5)),
    (key: 'before_meal', label: 'До еды', color: PdfColor.fromInt(0xFF43A047)),
    (key: 'after_meal', label: 'После еды', color: PdfColor.fromInt(0xFFFB8C00)),
    (key: 'bedtime', label: 'Перед сном', color: PdfColor.fromInt(0xFF8E24AA)),
    (key: 'other', label: 'Другое', color: PdfColor.fromInt(0xFF757575)),
  ];

  pw.Widget _contextChart(List<_BarItem> items) {
    final maxVal = items.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    final maxY = (maxVal * 1.25) < 8.0 ? 8.0 : (maxVal * 1.25);
    const chartH = 240.0, chartW = 520.0;

    final grid = <double>[];
    for (double v = 0; v <= maxY; v += 1) {
      grid.add(v);
    }

    final yLabels = <pw.Widget>[];
    for (final v in grid) {
      if (v == 0) continue;
      double top = chartH - (v / maxY) * chartH - 5;
      if (top < 0) top = 0;
      if (top > chartH - 10) top = chartH - 10;
      yLabels.add(pw.Positioned(
        left: 0,
        top: top,
        child: pw.SizedBox(
          width: 32,
          child: pw.Text(v.toStringAsFixed(0),
              textAlign: pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 9)),
        ),
      ));
    }

    final slotW = chartW / items.length;
    const barW = 28.0;
    final valueLabels = <pw.Widget>[];
    for (int i = 0; i < items.length; i++) {
      final it = items[i];
      final cx = slotW * i + slotW / 2;
      double top = chartH - (it.value / maxY) * chartH - 12;
      if (top < 0) top = 0;
      valueLabels.add(pw.Positioned(
        left: cx - 22,
        top: top,
        child: pw.SizedBox(
          width: 44,
          child: pw.Text(it.value.toStringAsFixed(2),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  fontSize: 9, fontWeight: pw.FontWeight.bold, color: it.color)),
        ),
      ));
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Сахар по типу замера',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 3),
      pw.Text('Среднее значение сахара в зависимости от контекста измерения',
          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      pw.SizedBox(height: 8),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
            width: 35, height: chartH, child: pw.Stack(children: yLabels)),
        pw.SizedBox(
          width: chartW,
          child: pw.Column(children: [
            pw.SizedBox(
              width: chartW,
              height: chartH,
              child: pw.Stack(children: [
                pw.CustomPaint(
                  size: const PdfPoint(chartW, chartH),
                  painter: (canvas, size) {
                    final w = size.x, h = size.y;
                    double py(double v) => (v / maxY) * h;

                    // Сетка: сплошная, очень светлая (как grey.shade200 / width 1)
                    canvas.setStrokeColor(_kGridBar);
                    canvas.setLineWidth(1);
                    for (final v in grid) {
                      if (v == 0) continue;
                      final y = py(v);
                      canvas.moveTo(0, y);
                      canvas.lineTo(w, y);
                    }
                    canvas.strokePath();

                    // Столбцы со скруглённым верхом
                    for (int i = 0; i < items.length; i++) {
                      final it = items[i];
                      final cx = slotW * i + slotW / 2;
                      final top = py(it.value);
                      const r = 6.0;
                      canvas.setFillColor(it.color);
                      if (top > r) {
                        canvas.drawRect(cx - barW / 2, 0, barW, top - r);
                        canvas.fillPath();
                        canvas.drawEllipse(cx, top - r, barW / 2, r);
                        canvas.fillPath();
                      } else if (top > 0) {
                        canvas.drawRect(cx - barW / 2, 0, barW, top);
                        canvas.fillPath();
                      }
                    }
                  },
                ),
                ...valueLabels,
              ]),
            ),
            pw.SizedBox(height: 4),
            pw.SizedBox(
              width: chartW,
              child: pw.Row(children: [
                for (final it in items)
                  pw.Expanded(
                    child: pw.Column(children: [
                      pw.Text(it.label,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: it.color)),
                      pw.Text('n=${it.count}',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                              fontSize: 7, color: PdfColors.grey600)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
      ]),
      pw.SizedBox(height: 8),
      pw.Wrap(
        spacing: 14,
        runSpacing: 4,
        children: items
            .map((it) => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                  pw.Container(
                      width: 10,
                      height: 10,
                      color: it.color,
                      margin: const pw.EdgeInsets.only(right: 4)),
                  pw.Text(it.label, style: const pw.TextStyle(fontSize: 9)),
                ]))
            .toList(),
      ),
    ]);
  }

  // ===================== 4. КАЛОРИИ ПО ДНЯМ =====================
  pw.Widget _calorieChart(List<_Pt> pts, double periodDays, DateTime periodStart,
      double minCalorieGoal, double calorieGoal) {
    final yMax = pts.map((p) => p.y).reduce((a, b) => a > b ? a : b);
    final maxY = (yMax > calorieGoal ? yMax : calorieGoal) * 1.15;
    final step = (periodDays / 6).ceilToDouble() < 1.0 ? 1.0 : (periodDays / 6).ceilToDouble();

    final xLabels = <MapEntry<double, String>>[];
    for (double x = 0; x <= periodDays; x += step) {
      final d = periodStart.add(Duration(days: x.round()));
      xLabels.add(MapEntry(x, '${d.day}.${d.month}'));
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Калории по дням',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      _lineChart(
        data: pts,
        minX: 0,
        maxX: periodDays,
        minY: 0,
        maxY: maxY <= 0 ? 1 : maxY,
        lineColor: _kCalorie,
        areaColor: _tint(_kCalorie, 0.1),
        lineWidth: 2,
        curved: true,
        smoothK: 0.35,
        showDots: pts.length < 30,
        dotRadius: 3.5,
        dotStroke: 0,
        dotColor: (_) => _kCalorie,
        yLabelFmt: (v) => v.round().toString(),
        xLabels: xLabels,
        height: 200,
        hLines: [
          (y: minCalorieGoal, color: PdfColors.green700),
          (y: calorieGoal, color: PdfColors.red700),
        ],
      ),
    ]);
  }

  // ===================== 5. ГЛИКЕМИЧЕСКАЯ НАГРУЗКА ПО ДНЯМ =====================
  pw.Widget _gnChart(List<_Pt> pts, double periodDays, DateTime periodStart) {
    final yMax = pts.map((p) => p.y).reduce((a, b) => a > b ? a : b);
    final maxY = (yMax * 1.15) < 20.0 ? 20.0 : (yMax * 1.15);
    final step = (periodDays / 6).ceilToDouble() < 1.0 ? 1.0 : (periodDays / 6).ceilToDouble();

    final xLabels = <MapEntry<double, String>>[];
    for (double x = 0; x <= periodDays; x += step) {
      final d = periodStart.add(Duration(days: x.round()));
      xLabels.add(MapEntry(x, '${d.day}.${d.month}'));
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Гликемическая нагрузка по дням',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 3),
      pw.Text(
          'Суммарная ГН приёмов пищи за день. Цвет точки: зелёный ≤80 · оранжевый 81–119 · красный ≥120',
          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      pw.SizedBox(height: 8),
      _lineChart(
        data: pts,
        minX: 0,
        maxX: periodDays,
        minY: 0,
        maxY: maxY,
        lineColor: _kGnLine,
        areaColor: _tint(_kGnLine, 0.08),
        lineWidth: 2,
        curved: true,
        smoothK: 0.35,
        dotColor: _gnDayColor,
        dotRadius: 5,
        dotStroke: 1.5,
        yLabelFmt: (v) => v.round().toString(),
        xLabels: xLabels,
        height: 200,
      ),
    ]);
  }

  // ===================== УНИВЕРСАЛЬНЫЙ ЛИНЕЙНЫЙ ГРАФИК =====================
  pw.Widget _lineChart({
    required List<_Pt> data,
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
    required PdfColor lineColor,
    PdfColor? areaColor,
    double lineWidth = 2,
    bool curved = false,
    double smoothK = 0.35,
    bool showVerticalGrid = false,
    double verticalStep = 3,
    bool showDots = true,
    double dotRadius = 4,
    double dotStroke = 1,
    PdfColor Function(double y)? dotColor,
    required String Function(double) yLabelFmt,
    required List<MapEntry<double, String>> xLabels,
    double height = 200,
    List<({double y, PdfColor color})>? hLines,
  }) {
    if (data.isEmpty) return pw.SizedBox.shrink();
    const chartW = 520.0;
    final chartH = height;
    final yRange = (maxY - minY) <= 0 ? 1.0 : (maxY - minY);
    final xRange = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);

    final step = _niceStep(yRange);
    final hGrid = <double>[];
    for (double v = (minY / step).ceil() * step; v <= maxY; v += step) {
      hGrid.add(v);
    }
    final vGrid = <double>[];
    if (showVerticalGrid) {
      for (double v = (minX / verticalStep).ceil() * verticalStep;
          v <= maxX;
          v += verticalStep) {
        vGrid.add(v);
      }
    }

    final labelValues = <double>{minY, ...hGrid, maxY}.toList()..sort();
    final yLabels = <pw.Widget>[];
    for (final v in labelValues) {
      double top = chartH - ((v - minY) / yRange) * chartH - 5;
      if (top < 0) top = 0;
      if (top > chartH - 10) top = chartH - 10;
      yLabels.add(pw.Positioned(
        left: 0,
        top: top,
        child: pw.SizedBox(
          width: 32,
          child: pw.Text(yLabelFmt(v),
              textAlign: pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 9)),
        ),
      ));
    }

    final xLabelWidgets = <pw.Widget>[];
    for (final e in xLabels) {
      final pos = ((e.key - minX) / xRange) * chartW;
      double left = pos - 18;
      pw.TextAlign align = pw.TextAlign.center;
      if (left < 0) {
        left = 0;
        align = pw.TextAlign.left;
      }
      if (left > chartW - 36) {
        left = chartW - 36;
        align = pw.TextAlign.right;
      }
      xLabelWidgets.add(pw.Positioned(
        left: left,
        top: 0,
        child: pw.SizedBox(
          width: 36,
          child: pw.Text(e.value,
              textAlign: align, style: const pw.TextStyle(fontSize: 8)),
        ),
      ));
    }

    final line = curved ? _smooth(data, smoothK) : data;

    return pw.SizedBox(
      height: chartH + 18,
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
            width: 35, height: chartH, child: pw.Stack(children: yLabels)),
        pw.SizedBox(
          width: chartW,
          child: pw.Column(children: [
            pw.SizedBox(
              width: chartW,
              height: chartH,
              child: pw.CustomPaint(
                size: PdfPoint(chartW, chartH),
                painter: (canvas, size) {
                  final w = size.x, h = size.y;
                  // PDF canvas: начало координат — ЛЕВЫЙ НИЖНИЙ угол
                  double px(double x) => ((x - minX) / xRange) * w;
                  double py(double v) => ((v - minY) / yRange) * h;

                  // 1) Сетка — серый пунктир, отдельный strokePath
                  canvas.setStrokeColor(_kGrid);
                  canvas.setLineWidth(0.6);
                  for (final v in hGrid) {
                    final y = py(v);
                    double x = 0;
                    while (x < w) {
                      final x2 = (x + 5) > w ? w : (x + 5);
                      canvas.moveTo(x, y);
                      canvas.lineTo(x2, y);
                      x += 9;
                    }
                  }
                  for (final v in vGrid) {
                    final x = px(v);
                    double y = 0;
                    while (y < h) {
                      final y2 = (y + 5) > h ? h : (y + 5);
                      canvas.moveTo(x, y);
                      canvas.lineTo(x, y2);
                      y += 9;
                    }
                  }
                  canvas.strokePath();

                  // 1.5) Горизонтальные линии границ нормы (пунктир)
                  if (hLines != null) {
                    for (final hl in hLines) {
                      final y = py(hl.y);
                      canvas.setStrokeColor(hl.color);
                      canvas.setLineWidth(1.0);
                      double x = 0;
                      while (x < w) {
                        final x2 = (x + 5) > w ? w : (x + 5);
                        canvas.moveTo(x, y);
                        canvas.lineTo(x2, y);
                        x += 9;
                      }
                      canvas.strokePath();
                    }
                  }

                  // 2) Заливка под линией
                  if (areaColor != null && line.length > 1) {
                    canvas.setFillColor(areaColor);
                    canvas.moveTo(px(line.first.x), py(minY));
                    for (final p in line) {
                      canvas.lineTo(px(p.x), py(p.y));
                    }
                    canvas.lineTo(px(line.last.x), py(minY));
                    canvas.closePath();
                    canvas.fillPath();
                  }

                  // 3) Линия
                  if (line.length > 1) {
                    canvas.setStrokeColor(lineColor);
                    canvas.setLineWidth(lineWidth);
                    canvas.moveTo(px(line.first.x), py(line.first.y));
                    for (final p in line.skip(1)) {
                      canvas.lineTo(px(p.x), py(p.y));
                    }
                    canvas.strokePath();
                  }

                  // 4) Точки (по исходным данным, не по сглаженным)
                  if (showDots) {
                    for (final p in data) {
                      final c = dotColor != null ? dotColor(p.y) : lineColor;
                      final cx = px(p.x), cy = py(p.y);
                      canvas.setFillColor(c);
                      canvas.drawEllipse(cx, cy, dotRadius, dotRadius);
                      canvas.fillPath();
                      if (dotStroke > 0) {
                        canvas.setStrokeColor(PdfColors.white);
                        canvas.setLineWidth(dotStroke);
                        canvas.drawEllipse(cx, cy, dotRadius, dotRadius);
                        canvas.strokePath();
                      }
                    }
                  }
                },
              ),
            ),
            pw.SizedBox(height: 2),
            pw.SizedBox(
              width: chartW,
              height: 14,
              child: pw.Stack(children: xLabelWidgets),
            ),
          ]),
        ),
      ]),
    );
  }

  /// Сглаживание Catmull-Rom → полилиния (аналог isCurved: true)
  List<_Pt> _smooth(List<_Pt> pts, double k, {int steps = 16}) {
    if (pts.length < 3) return pts;
    final out = <_Pt>[_Pt(pts.first.x, pts.first.y)];
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = i > 0 ? pts[i - 1] : pts[i];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : pts[i + 1];
      final m1x = k * (p2.x - p0.x), m1y = k * (p2.y - p0.y);
      final m2x = k * (p3.x - p1.x), m2y = k * (p3.y - p1.y);
      for (int s = 1; s <= steps; s++) {
        final t = s / steps;
        final t2 = t * t, t3 = t2 * t;
        final h00 = 2 * t3 - 3 * t2 + 1;
        final h10 = t3 - 2 * t2 + t;
        final h01 = -2 * t3 + 3 * t2;
        final h11 = t3 - t2;
        out.add(_Pt(
          h00 * p1.x + h10 * m1x + h01 * p2.x + h11 * m2x,
          h00 * p1.y + h10 * m1y + h01 * p2.y + h11 * m2y,
        ));
      }
    }
    return out;
  }

  double _niceStep(double range) {
    final raw = range / 5;
    const steps = [0.5, 1.0, 2.0, 2.5, 5.0, 10.0, 20.0, 25.0, 50.0, 100.0,
      200.0, 250.0, 500.0, 1000.0, 2000.0, 5000.0];
    for (final s in steps) {
      if (s >= raw) return s;
    }
    return 10000.0;
  }

  // ===================== КАРТОЧКИ =====================
  pw.Widget _sugarStatsCard(double avg, double min, double max, int inNorm,
      int total, double minRange, double maxRange) {
    final normalPercent = total > 0 ? (inNorm / total * 100).round() : 0;
    final avgColor = avg < minRange
        ? PdfColors.blue700
        : (avg > maxRange ? PdfColors.red700 : PdfColors.green700);
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Среднее',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.Text(avg.toStringAsFixed(1),
              style: pw.TextStyle(
                  fontSize: 16, fontWeight: pw.FontWeight.bold, color: avgColor)),
        ]),
        pw.SizedBox(height: 8),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
          _statColumn('Мин', min.toStringAsFixed(1), PdfColors.blue700),
          _statColumn('Макс', max.toStringAsFixed(1), PdfColors.orange700),
          _statColumn('В норме', '$normalPercent%', PdfColors.green700),
        ]),
        pw.SizedBox(height: 6),
        pw.Text(
            '$inNorm из $total измерений в диапазоне ${minRange.toStringAsFixed(1)}–${maxRange.toStringAsFixed(1)}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      ]),
    );
  }

  pw.Widget _nutritionStatsCard(
      double avgCal,
      double avgProt,
      double avgFat,
      double avgCarb,
      double avgGn,
      int daysWithMeals,
      int daysWithinGoal,
      double calorieGoal,
      double minCalorieGoal) {
    final goalPercent =
        daysWithMeals > 0 ? (daysWithinGoal / daysWithMeals * 100).round() : 0;
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Среднее в день',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.Text('${avgCal.round()}',
              style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.orange700)),
        ]),
        pw.SizedBox(height: 8),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
          _statColumn('Белки', avgProt.toStringAsFixed(1), PdfColors.red700),
          _statColumn('Жиры', avgFat.toStringAsFixed(1), PdfColors.blue700),
          _statColumn('Углеводы', avgCarb.toStringAsFixed(1), PdfColors.brown700),
          _statColumn('ГН/день', avgGn.toStringAsFixed(0), _gnDayColor(avgGn),
              subtitle: _gnDayLabel(avgGn)),
        ]),
        pw.SizedBox(height: 4),
        pw.Text('Шкала ГН за день: ≤80 низкая · 81–119 средняя · ≥120 высокая',
            style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
        pw.SizedBox(height: 6),
        pw.Divider(),
        pw.SizedBox(height: 6),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Дней с записями',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.Text('$daysWithMeals',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ]),
        pw.SizedBox(height: 4),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Дней в цели (${minCalorieGoal.round()}–${calorieGoal.round()} ккал)',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.Text('$goalPercent%',
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: goalPercent >= 70
                      ? PdfColors.green700
                      : PdfColors.orange700)),
        ]),
      ]),
    );
  }

  pw.Widget _statColumn(String label, String value, PdfColor color,
          {String? subtitle}) =>
      pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text(label,
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        pw.SizedBox(height: 2),
        pw.Text(value,
            style: pw.TextStyle(
                fontSize: 12, fontWeight: pw.FontWeight.bold, color: color)),
        if (subtitle != null)
          pw.Text(subtitle, style: pw.TextStyle(fontSize: 7, color: color)),
      ]);

  // ===================== ДНЕВНИК =====================
  List<pw.Widget> _buildDay(List<_Diary> entries, String dateKey) {
    final date = DateTime.parse(dateKey);
    final widgets = <pw.Widget>[];
    widgets.add(pw.Container(
      margin: const pw.EdgeInsets.only(top: 12, bottom: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: pw.BoxDecoration(
          color: PdfColors.grey200, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(DateFormat('dd.MM.yyyy EEEE', 'ru').format(date),
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
    ));

    final groups = <List<_Diary>>[];
    for (final e in entries) {
      if (groups.isNotEmpty && groups.last.first.cat == e.cat)
        groups.last.add(e);
      else
        groups.add([e]);
    }
    for (final g in groups) {
      widgets.add(_groupBlock(g));
      widgets.add(pw.SizedBox(height: 6));
    }

    double sSum = 0;
    int sCnt = 0;
    double cal = 0, prot = 0, fat = 0, carb = 0, gn = 0;
    for (final e in entries) {
      if (e.cat == _DType.sugar) {
        sSum += e.sugar!.value;
        sCnt++;
      }
      if (e.cat == _DType.food) {
        if (e.meal != null) {
          cal += e.meal!.totalCalories;
          prot += e.meal!.totalProteins;
          fat += e.meal!.totalFats;
          carb += e.meal!.totalCarbs;
          gn += e.meal!.totalGn;
        } else if (e.food != null) {
          cal += e.food!.calories;
          prot += e.food!.proteins;
          fat += e.food!.fats;
          carb += e.food!.carbs;
        }
      }
    }

    widgets.add(pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
          color: PdfColors.green50,
          border: pw.Border.all(color: PdfColors.green200),
          borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Итог дня:',
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        if (sCnt > 0)
          pw.Text('Ср. сахар: ${(sSum / sCnt).toStringAsFixed(1)}',
              style: const pw.TextStyle(fontSize: 9)),
        pw.Text('${cal.round()} ккал', style: const pw.TextStyle(fontSize: 9)),
        pw.Text(
            'Б${prot.toStringAsFixed(0)} Ж${fat.toStringAsFixed(0)} У${carb.toStringAsFixed(0)}',
            style: const pw.TextStyle(fontSize: 9)),
        pw.Text('ГН ${gn.toStringAsFixed(0)} · ${_gnDayLabel(gn)}',
            style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _gnDayColor(gn))),
      ]),
    ));
    widgets.add(pw.SizedBox(height: 12));
    return widgets;
  }

  /// Все таблицы: первая колонка — Время.
  /// В таблице приёмов пищи добавлена колонка ГН (цвет по шкале приёма).
  pw.Widget _groupBlock(List<_Diary> g) {
    switch (g.first.cat) {
      case _DType.sugar:
        return _table(
          headerColor: PdfColors.blue800,
          headers: const ['Время', 'Сахар', 'Контекст', 'Заметка'],
          widths: const {
            0: pw.FixedColumnWidth(38),
            1: pw.FixedColumnWidth(72),
            2: pw.FlexColumnWidth(1.2),
            3: pw.FlexColumnWidth(2),
          },
          rows: g
              .map((e) => [
                    _cell(DateFormat('HH:mm').format(e.dt)),
                    _cell(
                        '${e.sugar!.value.toStringAsFixed(1)} ${e.sugar!.unit}'),
                    _cell(_contextLabel(e.sugar!.context)),
                    _cell(e.sugar!.note ?? ''),
                  ])
              .toList(),
        );
      case _DType.food:
        return _table(
          headerColor: PdfColors.brown800,
          headers: const ['Время', 'Приём пищи', 'Состав', 'Ккал', 'Б', 'Ж', 'У', 'ГН'],
          widths: const {
            0: pw.FixedColumnWidth(38),
            1: pw.FlexColumnWidth(1.2),
            2: pw.FlexColumnWidth(3.6),
            3: pw.FixedColumnWidth(34),
            4: pw.FixedColumnWidth(22),
            5: pw.FixedColumnWidth(22),
            6: pw.FixedColumnWidth(22),
            7: pw.FixedColumnWidth(28),
          },
          rows: g.map((e) {
            if (e.meal != null) {
              final m = e.meal!;
              final gn = m.totalGn;
              return [
                _cell(DateFormat('HH:mm').format(m.dateTime)),
                _cell(m.mealType),
                _cell(m.items
                    .map((p) => '${p.productName} ${p.weightG.round()}г')
                    .join(', ')),
                _cell(m.totalCalories.round().toString()),
                _cell(m.totalProteins.toStringAsFixed(0)),
                _cell(m.totalFats.toStringAsFixed(0)),
                _cell(m.totalCarbs.toStringAsFixed(0)),
                _cell(gn.toStringAsFixed(0),
                    color: _gnMealColor(gn), bold: true),
              ];
            } else {
              final f = e.food!;
              return [
                _cell(DateFormat('HH:mm').format(f.dateTime)),
                _cell('Продукт'),
                _cell('${f.product.name} ${f.grams.round()}г'),
                _cell(f.calories.round().toString()),
                _cell(f.proteins.toStringAsFixed(0)),
                _cell(f.fats.toStringAsFixed(0)),
                _cell(f.carbs.toStringAsFixed(0)),
                _cell('—', color: PdfColors.grey600),
              ];
            }
          }).toList(),
        );
      case _DType.med:
        return _table(
          headerColor: PdfColors.teal800,
          headers: const ['Время', 'Препарат', 'Дозировка'],
          widths: const {
            0: pw.FixedColumnWidth(38),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(1.3),
          },
          rows: g.map((e) {
            final i = e.medItem!;
            return [
              _cell(DateFormat('HH:mm').format(e.dt)),
              _cell(i.productName),
              _cell(
                  '${i.amount} ${i.unit}${(i.dosage != null && i.dosage!.isNotEmpty) ? ' · ${i.dosage}' : ''}'),
            ];
          }).toList(),
        );
    }
  }

  pw.Widget _cell(String text, {PdfColor? color, bool bold = false}) => pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );

  pw.Widget _table({
    required List<String> headers,
    required List<List<pw.Widget>> rows,
    required Map<int, pw.TableColumnWidth> widths,
    required PdfColor headerColor,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
      columnWidths: widths,
      children: [
        pw.TableRow(
          children: headers
              .map((h) => pw.Padding(
                    padding: const pw.EdgeInsets.all(3),
                    child: pw.Text(h,
                        style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: headerColor)),
                  ))
              .toList(),
        ),
        ...rows.map((r) => pw.TableRow(
              children: r
                  .map((w) => pw.Padding(
                      padding: const pw.EdgeInsets.all(3), child: w))
                  .toList(),
            )),
      ],
    );
  }

  String _contextLabel(String c) {
    switch (c) {
      case 'fasting':
        return 'Натощак';
      case 'before_meal':
        return 'До еды';
      case 'after_meal':
        return 'После еды';
      case 'bedtime':
        return 'Перед сном';
      default:
        return c;
    }
  }

  Future<pw.Font> _loadFont() async {
    for (final path in [
      '/system/fonts/Roboto-Regular.ttf',
      '/system/fonts/NotoSans-Regular.ttf',
      '/system/fonts/DroidSans.ttf'
    ]) {
      try {
        final f = File(path);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          if (bytes.lengthInBytes > 1000 && bytes[0] == 0x00 && bytes[1] == 0x01) {
            return pw.Font.ttf(bytes.buffer.asByteData());
          }
        }
      } catch (_) {}
    }
    try {
      final fd = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      if (fd.lengthInBytes > 1000 &&
          fd.getUint8(0) == 0x00 &&
          fd.getUint8(1) == 0x01) {
        return pw.Font.ttf(fd);
      }
    } catch (_) {}
    throw Exception('Шрифт с кириллицей не найден');
  }
}

enum _DType { sugar, food, med }

class _Diary {
  final _DType cat;
  final DateTime dt;
  final SugarRecord? sugar;
  final MealEntry? meal;
  final FoodEntry? food;
  final MedicationProductItem? medItem;
  _Diary(this.cat, this.dt, {this.sugar, this.meal, this.food, this.medItem});
}

class _Pt {
  final double x, y;
  const _Pt(this.x, this.y);
}

class _BarItem {
  final String label;
  final double value;
  final int count;
  final PdfColor color;
  const _BarItem({
    required this.label,
    required this.value,
    required this.count,
    required this.color,
  });
}
