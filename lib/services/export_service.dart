import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';
import '../models/meal_entry.dart';
import '../models/medication_entry.dart';
import '../models/food_entry.dart';

class ExportService {
  final DatabaseHelper _db = DatabaseHelper.instance;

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
                  ]),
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
                      lastDate:
                          DateTime.now().add(const Duration(days: 1)),
                      initialDateRange: range);
                  if (picked != null) setStateDialog(() => range = picked);
                },
                child: const Text('Период'),
              ),
            if (!loading)
              OutlinedButton.icon(
                onPressed: () async {
                  final dir =
                      await FilePicker.platform.getDirectoryPath();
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

    // Настройки пользователя (диапазоны нормы)
    double minSugar = 4.0, maxSugar = 7.0, calorieGoal = 2500.0;
    try {
      final prefs = await SharedPreferences.getInstance();
      minSugar = prefs.getDouble('min_sugar') ?? 4.0;
      maxSugar = prefs.getDouble('max_sugar') ?? 7.0;
      calorieGoal = prefs.getDouble('calorie_max') ?? 2500.0;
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
    final maxDayOffset = (daysCount - 1).toDouble();

    String dateLabel(double x) {
      final d = periodStart.add(Duration(days: x.round()));
      return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
    }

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

    // === Сахар по дням: СЫРЫЕ замеры, как в SugarGraph ===
    final sugarRawSpots = <_Spot>[];
    for (final r in sugar) {
      final x = r.dateTime.difference(periodStart).inMilliseconds /
          (1000 * 60 * 60 * 24);
      sugarRawSpots.add(_Spot(x: x, y: r.value, label: ''));
    }

    // === Сахар по часам ===
    final hourSums = <int, double>{}, hourCounts = <int, int>{};
    for (final r in sugar) {
      final h = r.dateTime.hour;
      hourSums[h] = (hourSums[h] ?? 0) + r.value;
      hourCounts[h] = (hourCounts[h] ?? 0) + 1;
    }
    final hourlySpots = <_Spot>[];
    for (int h = 0; h < 24; h++) {
      if (hourCounts.containsKey(h)) {
        hourlySpots.add(_Spot(
            x: h.toDouble(), y: hourSums[h]! / hourCounts[h]!, label: _hh(h)));
      }
    }

    // === Сахар по типу замера ===
    final contextSums = <String, double>{};
    final contextCounts = <String, int>{};
    for (final r in sugar) {
      final c = r.context.isEmpty ? 'other' : r.context;
      contextSums[c] = (contextSums[c] ?? 0) + r.value;
      contextCounts[c] = (contextCounts[c] ?? 0) + 1;
    }
    final contextAvg = <String, double>{};
    for (final entry in contextSums.entries) {
      contextAvg[entry.key] = entry.value / contextCounts[entry.key]!;
    }

    // === Калории по дням ===
    final calorieByDay = <DateTime, double>{};
    for (final m in meals) {
      final d = DateTime(m.dateTime.year, m.dateTime.month, m.dateTime.day);
      calorieByDay[d] = (calorieByDay[d] ?? 0) + m.totalCalories;
    }
    for (final e in foodEntries) {
      final d = DateTime(e.dateTime.year, e.dateTime.month, e.dateTime.day);
      calorieByDay[d] = (calorieByDay[d] ?? 0) + e.calories;
    }
    final calDayKeys = calorieByDay.keys.toList()..sort();
    final calorieSpots = <_Spot>[];
    for (final d in calDayKeys) {
      final x = d.difference(periodStart).inDays.toDouble();
      calorieSpots.add(_Spot(x: x, y: calorieByDay[d]!, label: ''));
    }
    final daysWithMeals = calorieByDay.length;
    final daysWithinGoal =
        calorieByDay.values.where((v) => v <= calorieGoal).length;
    final avgCal = daysCount > 0
        ? calorieByDay.values.fold(0.0, (s, v) => s + v) / daysCount
        : 0.0;
    double totalProt = 0, totalFat = 0, totalCarb = 0;
    for (final m in meals) {
      totalProt += m.totalProteins;
      totalFat += m.totalFats;
      totalCarb += m.totalCarbs;
    }
    for (final e in foodEntries) {
      totalProt += e.proteins;
      totalFat += e.fats;
      totalCarb += e.carbs;
    }
    final avgProt = daysCount > 0 ? totalProt / daysCount : 0.0;
    final avgFat = daysCount > 0 ? totalFat / daysCount : 0.0;
    final avgCarb = daysCount > 0 ? totalCarb / daysCount : 0.0;

    final medMap = <String, String>{};
    for (final entry in medications) {
      for (final item in entry.items) {
        medMap[item.productName] =
            (item.dosage != null && item.dosage!.isNotEmpty)
                ? item.dosage!
                : '${item.amount} ${item.unit}';
      }
    }

    // Дневник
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

    // ==================== СТРАНИЦА 1: Сводка + Графики сахара ====================
    pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
            style: const pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.right),
        build: (context) => [
              pw.Text('Отчёт Чернова Сергея Витальевича',
                  style:
                      pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              pw.Text(
                  'Дата формирования: ${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.now())}'),
              pw.Text(
                  'Период: ${DateFormat('dd.MM.yyyy').format(start)} — ${DateFormat('dd.MM.yyyy').format(end)} ($daysCount дн.)'),
              pw.SizedBox(height: 10),
              pw.Divider(),
              pw.SizedBox(height: 10),
              pw.Text('Сахар',
                  style:
                      pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 6),
              _sugarStatsCard(avgSugar, minSugarVal, maxSugarVal, inNorm,
                  sugar.length, minSugar, maxSugar),
              pw.SizedBox(height: 10),
              if (medMap.isNotEmpty) ...[
                pw.Text('Принимаемые лекарства:',
                    style: pw.TextStyle(
                        fontSize: 11, fontWeight: pw.FontWeight.bold)),
                pw.Text(medMap.entries.map((e) => '${e.key} ${e.value}').join('; '),
                    style: const pw.TextStyle(fontSize: 10)),
              ],
              pw.SizedBox(height: 14),
              if (sugarRawSpots.isNotEmpty) ...[
                pw.Text('График уровня сахара',
                    style: pw.TextStyle(
                        fontSize: 13, fontWeight: pw.FontWeight.bold)),
                _chart(
                    spots: sugarRawSpots,
                    minX: 0,
                    maxX: maxDayOffset,
                    normMin: minSugar,
                    normMax: maxSugar,
                    lineColor: PdfColors.teal700,
                    coloredDots: true,
                    font: font,
                    xFmt: dateLabel),
                pw.SizedBox(height: 14),
              ],
              if (hourlySpots.isNotEmpty) ...[
                pw.Text('Сахар по часам суток',
                    style: pw.TextStyle(
                        fontSize: 13, fontWeight: pw.FontWeight.bold)),
                _chart(
                    spots: hourlySpots,
                    minX: 0,
                    maxX: 23,
                    normMin: minSugar,
                    normMax: maxSugar,
                    lineColor: PdfColors.purple700,
                    areaColor: PdfColors.purple100,
                    coloredDots: true,
                    font: font,
                    xFmt: (x) =>
                        '${x.round().toString().padLeft(2, '0')}:00',
                    xCount: 7),
                pw.SizedBox(height: 14),
              ],
              if (contextAvg.isNotEmpty) ...[
                pw.Text('Сахар по типу замера',
                    style: pw.TextStyle(
                        fontSize: 13, fontWeight: pw.FontWeight.bold)),
                _contextBarChart(contextAvg, contextCounts, font),
              ],
            ]));

    // ==================== СТРАНИЦА 2: Питание ====================
    pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
            style: const pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.right),
        build: (context) => [
              pw.Text('Питание',
                  style:
                      pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 8),
              _nutritionStatsCard(avgCal, avgProt, avgFat, avgCarb,
                  daysWithMeals, daysWithinGoal, calorieGoal),
              pw.SizedBox(height: 14),
              if (calorieSpots.isNotEmpty) ...[
                pw.Text('Калории по дням',
                    style: pw.TextStyle(
                        fontSize: 13, fontWeight: pw.FontWeight.bold)),
                _chart(
                    spots: calorieSpots,
                    minX: 0,
                    maxX: maxDayOffset,
                    lineColor: PdfColors.orange700,
                    areaColor: PdfColors.orange100,
                    font: font,
                    xFmt: dateLabel),
              ],
            ]));

    // ==================== СТРАНИЦЫ 3+: Дневник ====================
    pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}',
            style: const pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.right),
        build: (context) => [
              pw.Text('Дневник',
                  style:
                      pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 8),
              if (dayKeys.isEmpty)
                pw.Text('Нет записей за выбранный период')
              else
                ...dayKeys.expand((key) => _buildDay(byDay[key]!, key)),
            ]));

    return pdf.save();
  }

  // ===================== ОБЩИЙ ЛИНЕЙНЫЙ ГРАФИК =====================
  pw.Widget _chart({
    required List<_Spot> spots,
    required double minX,
    required double maxX,
    double? normMin,
    double? normMax,
    required PdfColor lineColor,
    PdfColor? areaColor,
    bool coloredDots = false,
    required pw.Font font,
    required String Function(double) xFmt,
    int xCount = 6,
  }) {
    if (spots.isEmpty) return pw.SizedBox.shrink();
    final ys = spots.map((s) => s.y).toList();
    double minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    if (normMin != null && normMin < minY) minY = normMin;
    if (normMax != null && normMax > maxY) maxY = normMax;
    final pad = ((maxY - minY).abs() < 1 ? 1.0 : (maxY - minY) * 0.15);
    minY = math.max(0, minY - pad);
    maxY += pad;
    final yRange = (maxY - minY) <= 0 ? 1.0 : (maxY - minY);
    final xSpan = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);
    const chartH = 180.0, chartW = 520.0;
    final (xFractions, xLabels) = _buildAxisLabels(minX, maxX, xCount, xFmt);

    return pw.SizedBox(
      height: chartH + 22,
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
          width: 35,
          height: chartH,
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              for (int i = 5; i >= 0; i--)
                pw.Text((minY + yRange * i / 5).toStringAsFixed(1),
                    style: const pw.TextStyle(fontSize: 8))
            ],
          ),
        ),
        pw.SizedBox(
          width: chartW,
          child: pw.Column(children: [
            pw.SizedBox(
              width: chartW,
              height: chartH,
              child: pw.CustomPaint(
                size: const PdfPoint(chartW, chartH),
                painter: (canvas, size) {
                  final left = 5.0, right = size.x - 5;
                  final bottom = 5.0, top = size.y - 5;
                  final cw = right - left, ch = top - bottom;
                  double py(double v) => bottom + (v - minY) / yRange * ch;
                  double px(double x) =>
                      left + ((x - minX) / xSpan).clamp(0.0, 1.0) * cw;

                  // Белый фон
                  canvas.setFillColor(PdfColors.white);
                  canvas.setStrokeColor(PdfColors.white);
                  canvas.setLineWidth(0);
                  canvas.drawRect(left, bottom, cw, ch);

                  // Зона нормы
                  if (normMin != null && normMax != null) {
                    canvas.setFillColor(PdfColors.green100);
                    canvas.setStrokeColor(PdfColors.green100);
                    canvas.setLineWidth(0);
                    canvas.drawRect(
                        left, py(normMin), cw, py(normMax) - py(normMin));
                  }

                  // Горизонтальная сетка
                  canvas.setStrokeColor(PdfColors.grey300);
                  canvas.setLineWidth(0.3);
                  for (int i = 0; i <= 5; i++) {
                    final y = py(minY + yRange * i / 5);
                    canvas.drawLine(left, y, right, y);
                  }

                  // Рамка (только линии, без заполнения!)
                  canvas.setStrokeColor(PdfColors.grey400);
                  canvas.setLineWidth(0.5);
                  canvas.drawLine(left, bottom, right, bottom);
                  canvas.drawLine(left, top, right, top);
                  canvas.drawLine(left, bottom, left, top);
                  canvas.drawLine(right, bottom, right, top);

                  // Область под линией
                  if (areaColor != null && spots.length > 1) {
                    canvas.setFillColor(areaColor);
                    canvas.setStrokeColor(areaColor);
                    canvas.setLineWidth(0);
                    canvas.moveTo(px(spots.first.x), bottom);
                    for (final s in spots) {
                      canvas.lineTo(px(s.x), py(s.y));
                    }
                    canvas.lineTo(px(spots.last.x), bottom);
                    canvas.closePath();
                    canvas.fillPath();
                  }

                  // Линия данных
                  if (spots.length > 1) {
                    canvas.setStrokeColor(lineColor);
                    canvas.setLineWidth(2.0);
                    canvas.moveTo(px(spots.first.x), py(spots.first.y));
                    for (final s in spots.skip(1)) {
                      canvas.lineTo(px(s.x), py(s.y));
                    }
                    canvas.strokePath();
                  }

                  // Точки
                  for (final s in spots) {
                    final ok = normMin == null ||
                        normMax == null ||
                        (s.y >= normMin && s.y <= normMax);
                    final c =
                        !coloredDots ? lineColor : (ok ? PdfColors.green700 : PdfColors.red700);
                    canvas.setFillColor(c);
                    canvas.setStrokeColor(c);
                    canvas.setLineWidth(0);
                    canvas.drawRect(px(s.x) - 2, py(s.y) - 2, 4, 4);
                  }
                },
              ),
            ),
            pw.SizedBox(height: 2),
            _renderXAxisLabels(xFractions, xLabels, chartW),
          ]),
        ),
      ]),
    );
  }

  // ===================== СТОЛБЧАТАЯ: САХАР ПО ТИПУ ЗАМЕРА =====================
  static const List<({String key, String label, PdfColor color})> _contextMeta = [
    (key: 'fasting', label: 'Натощак', color: PdfColors.blue700),
    (key: 'before_meal', label: 'До еды', color: PdfColors.green700),
    (key: 'after_meal', label: 'После еды', color: PdfColors.orange700),
    (key: 'bedtime', label: 'Перед сном', color: PdfColors.purple700),
    (key: 'other', label: 'Другое', color: PdfColors.grey700),
  ];

  pw.Widget _contextBarChart(
      Map<String, double> contextAvg, Map<String, int> contextCounts, pw.Font font) {
    final present =
        _contextMeta.where((m) => contextAvg.containsKey(m.key)).toList();
    if (present.isEmpty) return pw.SizedBox.shrink();

    final maxYValue =
        present.map((m) => contextAvg[m.key]!).reduce((a, b) => a > b ? a : b);
    final chartMaxY = math.max(maxYValue * 1.3, 8.0);
    const chartH = 200.0, chartW = 520.0;

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Среднее значение сахара в зависимости от контекста измерения',
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
      pw.SizedBox(height: 8),
      pw.SizedBox(
        height: chartH + 26,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(
            width: 35,
            height: chartH,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                for (int i = 5; i >= 0; i--)
                  pw.Text((chartMaxY * i / 5).toStringAsFixed(1),
                      style: const pw.TextStyle(fontSize: 8))
              ],
            ),
          ),
          pw.SizedBox(
            width: chartW,
            child: pw.Column(children: [
              pw.SizedBox(
                width: chartW,
                height: chartH,
                child: pw.CustomPaint(
                  size: const PdfPoint(chartW, chartH),
                  painter: (canvas, size) {
                    final left = 5.0, right = size.x - 5;
                    final bottom = 5.0, top = size.y - 5;
                    final cw = right - left, ch = top - bottom;
                    double py(double v) => bottom + v / chartMaxY * ch;
                    final slotW = cw / present.length;
                    final barW = math.min(60.0, slotW * 0.55);

                    // Белый фон
                    canvas.setFillColor(PdfColors.white);
                    canvas.setStrokeColor(PdfColors.white);
                    canvas.setLineWidth(0);
                    canvas.drawRect(left, bottom, cw, ch);

                    // Сетка
                    canvas.setStrokeColor(PdfColors.grey300);
                    canvas.setLineWidth(0.3);
                    for (int i = 0; i <= 5; i++) {
                      final y = py(chartMaxY * i / 5);
                      canvas.drawLine(left, y, right, y);
                    }

                    // Рамка линиями
                    canvas.setStrokeColor(PdfColors.grey400);
                    canvas.setLineWidth(0.5);
                    canvas.drawLine(left, bottom, right, bottom);
                    canvas.drawLine(left, top, right, top);
                    canvas.drawLine(left, bottom, left, top);
                    canvas.drawLine(right, bottom, right, top);

                    // Столбцы + подписи
                    for (int i = 0; i < present.length; i++) {
                      final meta = present[i];
                      final avg = contextAvg[meta.key]!;
                      final count = contextCounts[meta.key]!;
                      final cx = left + slotW * i + slotW / 2;
                      final barTop = py(avg);
                      final h = barTop - bottom; // ПОЛОЖИТЕЛЬНАЯ высота
                      if (h > 0) {
                        canvas.setFillColor(meta.color);
                        canvas.setStrokeColor(meta.color);
                        canvas.setLineWidth(0);
                        canvas.drawRect(cx - barW / 2, bottom, barW, h);
                      }
                      // Значение над столбцом
                      canvas.drawText(
                          pw.TextStyle(
                              font: font,
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: meta.color),
                          avg.toStringAsFixed(1),
                          cx - 20,
                          barTop + 3,
                          w: 40,
                          textAlign: pw.TextAlign.center);
                      canvas.drawText(
                          pw.TextStyle(
                              font: font,
                              fontSize: 7,
                              color: PdfColors.grey600),
                          'n=$count',
                          cx - 20,
                          barTop + 15,
                          w: 40,
                          textAlign: pw.TextAlign.center);
                    }
                  },
                ),
              ),
              // Подписи контекстов
              pw.SizedBox(
                height: 16,
                child: pw.Row(children: [
                  for (final m in present)
                    pw.Expanded(
                      child: pw.Center(
                        child: pw.Text(m.label,
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: m.color)),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
      pw.SizedBox(height: 6),
      pw.Wrap(
          spacing: 14,
          runSpacing: 4,
          children: present
              .map((m) =>
                  pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                    pw.Container(
                        width: 10,
                        height: 10,
                        color: m.color,
                        margin: const pw.EdgeInsets.only(right: 4)),
                    pw.Text(m.label, style: const pw.TextStyle(fontSize: 9)),
                  ]))
              .toList()),
    ]);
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

  pw.Widget _nutritionStatsCard(double avgCal, double avgProt, double avgFat,
      double avgCarb, int daysWithMeals, int daysWithinGoal, double calorieGoal) {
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
        ]),
        pw.SizedBox(height: 8),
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
          pw.Text('Дней в цели (${calorieGoal.round()} ккал)',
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

  pw.Widget _statColumn(String label, String value, PdfColor color) => pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(label,
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        pw.SizedBox(height: 2),
        pw.Text(value,
            style: pw.TextStyle(
                fontSize: 12, fontWeight: pw.FontWeight.bold, color: color)),
      ]);

  // ===================== ОСИ =====================
  (List<double>, List<String>) _buildAxisLabels(
      double minX, double maxX, int count, String Function(double) formatter) {
    final xSpan = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);
    final fractions = <double>[];
    final labels = <String>[];
    for (int i = 0; i < count; i++) {
      final frac = count <= 1 ? 0.5 : i / (count - 1);
      fractions.add(frac);
      labels.add(formatter(minX + xSpan * frac));
    }
    return (fractions, labels);
  }

  pw.Widget _renderXAxisLabels(
      List<double> fractions, List<String> labels, double chartW) {
    return pw.SizedBox(
      width: chartW,
      height: 16,
      child: pw.Stack(children: [
        for (int i = 0; i < labels.length; i++)
          pw.Positioned(
            left: i == 0
                ? 5
                : (i == labels.length - 1
                    ? chartW - 5 - 40
                    : 5 + (chartW - 10) * fractions[i] - 20),
            top: 0,
            child: pw.SizedBox(
              width: 40,
              child: pw.Text(
                labels[i],
                textAlign: i == 0
                    ? pw.TextAlign.left
                    : (i == labels.length - 1
                        ? pw.TextAlign.right
                        : pw.TextAlign.center),
                style: const pw.TextStyle(fontSize: 8),
              ),
            ),
          ),
      ]),
    );
  }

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
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))));
    final groups = <List<_Diary>>[];
    for (final e in entries) {
      if (groups.isNotEmpty && groups.last.first.cat == e.cat)
        groups.last.add(e);
      else
        groups.add([e]);
    }
    for (final g in groups) {
      final t0 = DateFormat('HH:mm').format(g.first.dt),
          t1 = DateFormat('HH:mm').format(g.last.dt);
      widgets.add(_groupBlock(g, g.length == 1 ? t0 : '$t0–$t1'));
      widgets.add(pw.SizedBox(height: 6));
    }
    double sSum = 0;
    int sCnt = 0;
    double cal = 0, prot = 0, fat = 0, carb = 0;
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
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Итог дня:',
                  style:
                      pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              if (sCnt > 0)
                pw.Text('Ср. сахар: ${(sSum / sCnt).toStringAsFixed(1)}',
                    style: const pw.TextStyle(fontSize: 9)),
              pw.Text('${cal.round()} ккал',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Б${prot.toStringAsFixed(0)} Ж${fat.toStringAsFixed(0)} У${carb.toStringAsFixed(0)}',
                  style: const pw.TextStyle(fontSize: 9))
            ])));
    widgets.add(pw.SizedBox(height: 12));
    return widgets;
  }

  pw.Widget _groupBlock(List<_Diary> g, String timeStr) {
    switch (g.first.cat) {
      case _DType.sugar:
        return pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
            headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blue800),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.all(3),
            headers: ['Замер сахара ($timeStr)', 'Контекст', 'Заметка'],
            data: g
                .map((e) => [
                      '${DateFormat('HH:mm').format(e.dt)} — ${e.sugar!.value.toStringAsFixed(1)} ${e.sugar!.unit}',
                      _contextLabel(e.sugar!.context),
                      e.sugar!.note ?? ''
                    ])
                .toList());
      case _DType.food:
        return pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
            headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.brown800),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.all(3),
            headers: ['Приём пищи', 'Время', 'Состав', 'Ккал', 'Б', 'Ж', 'У'],
            data: g.map((e) {
              if (e.meal != null) {
                final m = e.meal!;
                return [
                  m.mealType,
                  DateFormat('HH:mm').format(m.dateTime),
                  m.items
                      .map((p) => '${p.productName} ${p.weightG.round()}г')
                      .join(', '),
                  m.totalCalories.round().toString(),
                  m.totalProteins.toStringAsFixed(0),
                  m.totalFats.toStringAsFixed(0),
                  m.totalCarbs.toStringAsFixed(0)
                ];
              } else {
                final f = e.food!;
                return [
                  'Продукт',
                  DateFormat('HH:mm').format(f.dateTime),
                  '${f.product.name} ${f.grams.round()}г',
                  f.calories.round().toString(),
                  f.proteins.toStringAsFixed(0),
                  f.fats.toStringAsFixed(0),
                  f.carbs.toStringAsFixed(0)
                ];
              }
            }).toList());
      case _DType.med:
        return pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
            headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.all(3),
            headers: ['Лекарства ($timeStr)', 'Дозировка'],
            data: g
                .map((e) {
                  final i = e.medItem!;
                  return [
                    i.productName,
                    '${i.amount} ${i.unit}${(i.dosage != null && i.dosage!.isNotEmpty) ? ' · ${i.dosage}' : ''}'
                  ];
                })
                .toList());
    }
  }

  String _hh(int h) => '${h.toString().padLeft(2, '0')}:00';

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
          if (bytes.lengthInBytes > 1000 &&
              bytes[0] == 0x00 &&
              bytes[1] == 0x01) {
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

class _Spot {
  final double x, y;
  final String label;
  _Spot({required this.x, required this.y, required this.label});
}
