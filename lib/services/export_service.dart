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
              ? const SizedBox(height: 80, child: Column(children: [
                  CircularProgressIndicator(), SizedBox(height: 16),
                  Text('Генерация отчёта...')]))
              : Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Период отчёта:'), const SizedBox(height: 4),
                    Text('${DateFormat('dd.MM.yyyy').format(range.start)} — ${DateFormat('dd.MM.yyyy').format(range.end)}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12), const Text('Папка сохранения:'),
                    const SizedBox(height: 4),
                    Text(saveDir ?? 'Downloads (по умолчанию)',
                        style: TextStyle(fontSize: 12,
                            color: saveDir != null ? Colors.teal : Colors.grey.shade600))]),
          actions: [
            if (!loading) TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            if (!loading) FilledButton(onPressed: () async {
              final picked = await showDateRangePicker(context: context,
                  firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: range);
              if (picked != null) setStateDialog(() => range = picked);
            }, child: const Text('Период')),
            if (!loading) OutlinedButton.icon(onPressed: () async {
              final dir = await FilePicker.platform.getDirectoryPath();
              if (dir != null) setStateDialog(() => saveDir = dir);
            }, icon: const Icon(Icons.folder_open, size: 18), label: const Text('Папка')),
            if (!loading) FilledButton.icon(onPressed: () async {
              setStateDialog(() => loading = true);
              try {
                final path = await generateAndSavePdf(range.start,
                    DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59), dir: saveDir);
                if (context.mounted) { Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Отчёт сохранён: $path'))); }
              } catch (e) { if (context.mounted) { setStateDialog(() => loading = false);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e'))); } }
            }, icon: const Icon(Icons.picture_as_pdf), label: const Text('Создать PDF')),
          ],
        ),
      ),
    );
  }

  Future<String> generateAndSavePdf(DateTime start, DateTime end, {String? dir}) async {
    final pdfData = await generatePdf(start, end);
    String targetDir = dir ?? '/storage/emulated/0/Download';
    if (targetDir.startsWith('content://') || targetDir.startsWith('file://')) targetDir = '/storage/emulated/0/Download';
    if (!(await Directory(targetDir).exists())) targetDir = '/storage/emulated/0/Download';
    final ts = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await File('$targetDir/otchet_chernova_$ts.pdf').writeAsBytes(pdfData);
    return 'Папка "${targetDir.split('/').lastWhere((s) => s.isNotEmpty, orElse: () => targetDir)}" · otchet_chernova_$ts.pdf';
  }

  Future<Uint8List> generatePdf(DateTime start, DateTime end) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final theme = pw.ThemeData.withFont(base: font, bold: font);

    final allSugar = await _db.getSugarRecords();
    final allMeals = await _db.getAllMealEntries();
    final allMed = await _db.getAllMedicationEntries();
    final allFood = await _db.getFoodEntries();

    final sugar = allSugar.where((r) => !r.dateTime.isBefore(start) && !r.dateTime.isAfter(end)).toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final meals = allMeals.where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end)).toList();
    final medications = allMed.where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end)).toList();
    final foodEntries = allFood.where((e) => !e.dateTime.isBefore(start) && !e.dateTime.isAfter(end)).toList();

    // Опорные точки периода (для X-оси графиков)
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

    double totalCal = 0, totalProt = 0, totalFat = 0, totalCarb = 0;
    for (final m in meals) { totalCal += m.totalCalories; totalProt += m.totalProteins; totalFat += m.totalFats; totalCarb += m.totalCarbs; }
    for (final e in foodEntries) { totalCal += e.calories; totalProt += e.proteins; totalFat += e.fats; totalCarb += e.carbs; }
    final avgCal = daysCount > 0 ? totalCal / daysCount : 0.0;
    final avgProt = daysCount > 0 ? totalProt / daysCount : 0.0;
    final avgFat = daysCount > 0 ? totalFat / daysCount : 0.0;
    final avgCarb = daysCount > 0 ? totalCarb / daysCount : 0.0;

    final medMap = <String, String>{};
    for (final entry in medications) {
      for (final item in entry.items) {
        medMap[item.productName] = (item.dosage != null && item.dosage!.isNotEmpty)
            ? item.dosage!
            : '${item.amount} ${item.unit}';
      }
    }

    // === Сахар по дням ===
    final sugarByDay = <DateTime, List<double>>{};
    for (final r in sugar) {
      final d = DateTime(r.dateTime.year, r.dateTime.month, r.dateTime.day);
      sugarByDay.putIfAbsent(d, () => []).add(r.value);
    }
    final sugarDayKeys = sugarByDay.keys.toList()..sort();
    final sugarDaySpots = <_Spot>[];
    for (final d in sugarDayKeys) {
      final v = sugarByDay[d]!;
      final avg = v.reduce((a, b) => a + b) / v.length;
      final x = d.difference(periodStart).inDays.toDouble();
      sugarDaySpots.add(_Spot(x: x, y: avg, label: '${d.day}.${d.month}'));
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
        hourlySpots.add(_Spot(x: h.toDouble(), y: hourSums[h]! / hourCounts[h]!, label: _hh(h)));
      }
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
      calorieSpots.add(_Spot(x: x, y: calorieByDay[d]!, label: '${d.day}.${d.month}'));
    }

    // === КБЖУ по дням ===
    final macroByDay = <DateTime, _Macro>{};
    for (final m in meals) {
      final d = DateTime(m.dateTime.year, m.dateTime.month, m.dateTime.day);
      final ex = macroByDay[d] ?? _Macro(0, 0, 0);
      macroByDay[d] = _Macro(ex.prot + m.totalProteins, ex.fat + m.totalFats, ex.carb + m.totalCarbs);
    }
    for (final e in foodEntries) {
      final d = DateTime(e.dateTime.year, e.dateTime.month, e.dateTime.day);
      final ex = macroByDay[d] ?? _Macro(0, 0, 0);
      macroByDay[d] = _Macro(ex.prot + e.proteins, ex.fat + e.fats, ex.carb + e.carbs);
    }
    final macroDayKeys = macroByDay.keys.toList()..sort();
    final macroSpots = <_MacroSpot>[];
    for (final d in macroDayKeys) {
      final m = macroByDay[d]!;
      final x = d.difference(periodStart).inDays.toDouble();
      macroSpots.add(_MacroSpot(x: x, prot: m.prot, fat: m.fat, carb: m.carb, label: '${d.day}.${d.month}'));
    }

    final inNorm = sugar.where((r) => r.value >= 4.0 && r.value <= 10.0).length;
    final aboveNorm = sugar.length - inNorm;

    // Дневник
    final diaryEntries = <_Diary>[];
    for (final r in sugar) diaryEntries.add(_Diary(_DType.sugar, r.dateTime, sugar: r));
    for (final m in meals) diaryEntries.add(_Diary(_DType.food, m.dateTime, meal: m));
    for (final e in foodEntries) diaryEntries.add(_Diary(_DType.food, e.dateTime, food: e));
    for (final med in medications) {
      for (final item in med.items) {
        diaryEntries.add(_Diary(_DType.med, med.dateTime, medItem: item));
      }
    }
    diaryEntries.sort((a, b) => a.dt.compareTo(b.dt));
    final byDay = <String, List<_Diary>>{};
    for (final e in diaryEntries) byDay.putIfAbsent(DateFormat('yyyy-MM-dd').format(e.dt), () => []).add(e);
    final dayKeys = byDay.keys.toList()..sort();

    // ==================== СТРАНИЦА 1: Сводка + Графики сахара ====================
    pdf.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}', style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Отчёт Чернова Сергея Витальевича', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text('Дата формирования: ${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.now())}'),
        pw.Text('Период: ${DateFormat('dd.MM.yyyy').format(start)} — ${DateFormat('dd.MM.yyyy').format(end)} ($daysCount дн.)'),
        pw.SizedBox(height: 10), pw.Divider(), pw.SizedBox(height: 10),

        pw.Container(padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: pw.BoxDecoration(color: PdfColors.green100, borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Text('✅ Версия 3.0: исправлены пропадающие столбцы и наложение КБЖУ',
            style: pw.TextStyle(fontSize: 9, color: PdfColors.green800))),
        pw.SizedBox(height: 10),

        pw.Text('Сводка', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)), pw.SizedBox(height: 6),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          _statBox('Средний сахар', '${avgSugar.toStringAsFixed(1)} ммоль/л'),
          _statBox('Ккал/день', '${avgCal.round()}'),
          _statBox('Белки/день', '${avgProt.toStringAsFixed(1)} г'),
          _statBox('Жиры/день', '${avgFat.toStringAsFixed(1)} г'),
          _statBox('Углеводы/день', '${avgCarb.toStringAsFixed(1)} г'),
        ]),
        pw.SizedBox(height: 10),
        if (medMap.isNotEmpty) ...[
          pw.Text('Принимаемые лекарства:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text(medMap.entries.map((e) => '${e.key} ${e.value}').join('; '), style: const pw.TextStyle(fontSize: 10)),
        ],
        pw.SizedBox(height: 14),

        if (sugarDaySpots.isNotEmpty) ...[
          pw.Text('График уровня сахара (среднее по дням)', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          _lineChart(sugarDaySpots, 4.0, 10.0, PdfColors.blue700,
            minX: 0, maxX: maxDayOffset, xLabelFormatter: dateLabel),
          pw.SizedBox(height: 14),
        ],

        if (hourlySpots.isNotEmpty) ...[
          pw.Text('Сахар по часам суток (среднее за период)', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          _lineChart(hourlySpots, 4.0, 10.0, PdfColors.purple700,
            minX: 0, maxX: 24,
            xLabelFormatter: (x) => '${x.round().toString().padLeft(2, '0')}',
            xLabelCount: 7),
          pw.SizedBox(height: 14),
        ],

        if (sugar.isNotEmpty) ...[
          pw.Text('Распределение измерений', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          _normDistributionChart(sugar.length, inNorm, aboveNorm),
        ],
      ]));

    // ==================== СТРАНИЦА 2: Питание ====================
    pdf.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}', style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Питание', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)), pw.SizedBox(height: 8),

        if (calorieSpots.isNotEmpty) ...[
          pw.Text('Калории по дням', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          _barChartWithGoal(calorieSpots, avgCal, PdfColors.orange700,
            minX: 0, maxX: maxDayOffset, xLabelFormatter: dateLabel),
          pw.SizedBox(height: 14),
        ],

        if (macroSpots.isNotEmpty) ...[
          pw.Text('КБЖУ по дням', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          _stackedBarChart(macroSpots,
            minX: 0, maxX: maxDayOffset, xLabelFormatter: dateLabel),
        ],
      ]));

    // ==================== СТРАНИЦЫ 3+: Дневник ====================
    pdf.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), theme: theme,
      footer: (ctx) => pw.Text('Стр. ${ctx.pageNumber}', style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.right),
      build: (context) => [
        pw.Text('Дневник', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)), pw.SizedBox(height: 8),
        if (dayKeys.isEmpty) pw.Text('Нет записей за выбранный период')
        else ...dayKeys.expand((key) => _buildDay(byDay[key]!, key)),
      ]));

    return pdf.save();
  }

  // ===================== HELPERS: ОСИ КООРДИНАТ =====================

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

  pw.Widget _renderXAxisLabels(List<double> fractions, List<String> labels, double chartW) {
    return pw.SizedBox(
      width: chartW, height: 16,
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

  // ===================== LINE CHART =====================
  pw.Widget _lineChart(
    List<_Spot> spots,
    double normMin,
    double normMax,
    PdfColor color, {
    required double minX,
    required double maxX,
    required String Function(double x) xLabelFormatter,
    int xLabelCount = 6,
  }) {
    if (spots.isEmpty) return pw.SizedBox.shrink();

    final ys = spots.map((s) => s.y).toList();
    double minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    if (normMax > maxY) maxY = normMax;
    if (normMin < minY) minY = normMin;
    final pad = ((maxY - minY) < 2 ? 2.0 : (maxY - minY) * 0.15);
    minY = math.max(0, minY - pad);
    maxY += pad;
    final yRange = (maxY - minY) <= 0 ? 1.0 : (maxY - minY);
    final yLabels = <String>[for (int i = 5; i >= 0; i--) (minY + yRange * i / 5).toStringAsFixed(1)];

    final xSpan = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);
    final (xFractions, xLabels) = _buildAxisLabels(minX, maxX, xLabelCount, xLabelFormatter);

    const chartH = 180.0;
    const chartW = 520.0;

    return pw.SizedBox(
      height: chartH + 22,
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 35, height: chartH,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: yLabels.map((l) => pw.Text(l, style: const pw.TextStyle(fontSize: 8))).toList(),
            ),
          ),
          pw.SizedBox(
            width: chartW,
            child: pw.Column(children: [
              pw.SizedBox(
                width: chartW, height: chartH,
                child: pw.CustomPaint(
                  size: const PdfPoint(chartW, chartH),
                  painter: (PdfGraphics canvas, PdfPoint size) {
                    final left = 5.0, right = size.x - 5, bottom = 5.0, top = size.y - 5;
                    final cw = right - left, ch = top - bottom;
                    double py(double v) => bottom + (v - minY) / yRange * ch;
                    double px(double x) => xSpan <= 0
                        ? (left + right) / 2
                        : left + ((x - minX) / xSpan).clamp(0.0, 1.0) * cw;

                    // Белый фон
                    canvas.setFillColor(PdfColors.white);
                    canvas.setStrokeColor(PdfColors.white);
                    canvas.setLineWidth(0);
                    canvas.drawRect(left, bottom, cw, ch);

                    // Зона нормы
                    canvas.setFillColor(PdfColors.green100);
                    canvas.setStrokeColor(PdfColors.green100);
                    canvas.setLineWidth(0);
                    canvas.drawRect(left, py(normMin), cw, py(normMax) - py(normMin));

                    // Сетка
                    canvas.setStrokeColor(PdfColors.grey300);
                    canvas.setLineWidth(0.3);
                    for (int i = 0; i <= 5; i++) {
                      final y = py(minY + yRange * i / 5);
                      canvas.drawLine(left, y, right, y);
                    }

                    // Рамка
                    canvas.setStrokeColor(PdfColors.grey400);
                    canvas.setLineWidth(0.5);
                    canvas.drawLine(left, bottom, right, bottom);
                    canvas.drawLine(left, top, right, top);
                    canvas.drawLine(left, bottom, left, top);
                    canvas.drawLine(right, bottom, right, top);

                    // Линия данных
                    if (spots.length > 1) {
                      canvas.setStrokeColor(color);
                      canvas.setLineWidth(2.0);
                      canvas.moveTo(px(spots[0].x), py(spots[0].y));
                      for (final s in spots.skip(1)) {
                        canvas.lineTo(px(s.x), py(s.y));
                      }
                      canvas.strokePath();
                    }

                    // Точки
                    canvas.setFillColor(color);
                    canvas.setStrokeColor(color);
                    canvas.setLineWidth(0);
                    for (final s in spots) {
                      final x = px(s.x), y = py(s.y);
                      canvas.drawRect(x - 2, y - 2, 4, 4);
                    }
                  },
                ),
              ),
              pw.SizedBox(height: 2),
              _renderXAxisLabels(xFractions, xLabels, chartW),
            ]),
          ),
        ],
      ),
    );
  }

  // ===================== BAR CHART =====================
  pw.Widget _barChartWithGoal(
    List<_Spot> spots,
    double goal,
    PdfColor color, {
    required double minX,
    required double maxX,
    required String Function(double x) xLabelFormatter,
    int xLabelCount = 6,
  }) {
    if (spots.isEmpty) return pw.SizedBox.shrink();

    final ys = spots.map((s) => s.y).toList();
    double maxY = ys.reduce(math.max);
    if (goal > maxY) maxY = goal;
    maxY *= 1.15;
    if (maxY <= 0) maxY = 1.0;
    final yRange = maxY;
    final yLabels = <String>[for (int i = 5; i >= 0; i--) (yRange * i / 5).round().toString()];

    final xSpan = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);
    final (xFractions, xLabels) = _buildAxisLabels(minX, maxX, xLabelCount, xLabelFormatter);

    double minGap = double.infinity;
    for (int i = 1; i < spots.length; i++) {
      minGap = math.min(minGap, spots[i].x - spots[i - 1].x);
    }
    if (!minGap.isFinite || minGap <= 0) minGap = xSpan;

    const chartH = 180.0;
    const chartW = 520.0;

    return pw.SizedBox(
      height: chartH + 50,
      child: pw.Column(children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(
            width: 35, height: chartH,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: yLabels.map((l) => pw.Text(l, style: const pw.TextStyle(fontSize: 8))).toList(),
            ),
          ),
          pw.SizedBox(
            width: chartW, height: chartH,
            child: pw.CustomPaint(
              size: const PdfPoint(chartW, chartH),
              painter: (PdfGraphics canvas, PdfPoint size) {
                final left = 5.0, right = size.x - 5, bottom = 5.0, top = size.y - 5;
                final cw = right - left, ch = top - bottom;
                double py(double v) => bottom + v / yRange * ch;
                double px(double x) => xSpan <= 0
                    ? (left + right) / 2
                    : left + ((x - minX) / xSpan).clamp(0.0, 1.0) * cw;

                final rawBw = (minGap / xSpan) * cw * 0.7;
                final barW = math.max(1.0, math.min(rawBw, cw * 0.15));

                // Белый фон
                canvas.setFillColor(PdfColors.white);
                canvas.setStrokeColor(PdfColors.white);
                canvas.setLineWidth(0);
                canvas.drawRect(left, bottom, cw, ch);

                // Сетка
                canvas.setStrokeColor(PdfColors.grey300);
                canvas.setLineWidth(0.3);
                for (int i = 0; i <= 5; i++) {
                  final y = py(yRange * i / 5);
                  canvas.drawLine(left, y, right, y);
                }

                // Рамка
                canvas.setStrokeColor(PdfColors.grey400);
                canvas.setLineWidth(0.5);
                canvas.drawLine(left, bottom, right, bottom);
                canvas.drawLine(left, top, right, top);
                canvas.drawLine(left, bottom, left, top);
                canvas.drawLine(right, bottom, right, top);

                // Столбцы
                for (final s in spots) {
                  final cx = px(s.x);
                  final barTop = py(s.y);
                  if (barTop > bottom) {
                    canvas.setFillColor(color);
                    canvas.setStrokeColor(color); // КРИТИЧНО ДЛЯ ОТРИСОВКИ
                    canvas.setLineWidth(0);
                    canvas.drawRect(cx - barW / 2, bottom, barW, barTop - bottom);
                  }
                }

                // Пунктирная линия среднего
                canvas.setStrokeColor(PdfColors.red400);
                canvas.setLineWidth(1.0);
                final gy = py(goal);
                for (double x = left; x < right; x += 8) {
                  canvas.drawLine(x, gy, math.min(x + 4, right), gy);
                }
              },
            ),
          ),
        ]),
        pw.SizedBox(height: 2),
        pw.SizedBox(
          width: chartW + 35,
          child: pw.Text('ср. ${goal.round()} ккал',
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(fontSize: 8, color: PdfColors.red400)),
        ),
        pw.SizedBox(height: 2),
        pw.Row(children: [
          pw.SizedBox(width: 35, height: 16),
          _renderXAxisLabels(xFractions, xLabels, chartW),
        ]),
      ]),
    );
  }

  // ===================== STACKED BAR (КБЖУ) =====================
  pw.Widget _stackedBarChart(
    List<_MacroSpot> spots, {
    required double minX,
    required double maxX,
    required String Function(double x) xLabelFormatter,
    int xLabelCount = 6,
  }) {
    if (spots.isEmpty) return pw.SizedBox.shrink();

    final totals = spots.map((s) => s.prot + s.fat + s.carb).toList();
    double maxY = totals.reduce(math.max) * 1.15;
    if (maxY <= 0) maxY = 1.0;
    final yRange = maxY;
    final yLabels = <String>[for (int i = 5; i >= 0; i--) (yRange * i / 5).round().toString()];

    final xSpan = (maxX - minX) <= 0 ? 1.0 : (maxX - minX);
    final (xFractions, xLabels) = _buildAxisLabels(minX, maxX, xLabelCount, xLabelFormatter);

    double minGap = double.infinity;
    for (int i = 1; i < spots.length; i++) {
      minGap = math.min(minGap, spots[i].x - spots[i - 1].x);
    }
    if (!minGap.isFinite || minGap <= 0) minGap = xSpan;

    const chartH = 180.0;
    const chartW = 520.0;

    return pw.SizedBox(
      height: chartH + 50,
      child: pw.Column(children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(
            width: 35, height: chartH,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: yLabels.map((l) => pw.Text(l, style: const pw.TextStyle(fontSize: 8))).toList(),
            ),
          ),
          pw.SizedBox(
            width: chartW, height: chartH,
            child: pw.CustomPaint(
              size: const PdfPoint(chartW, chartH),
              painter: (PdfGraphics canvas, PdfPoint size) {
                final left = 5.0, right = size.x - 5, bottom = 5.0, top = size.y - 5;
                final cw = right - left, ch = top - bottom;
                double py(double v) => bottom + v / yRange * ch;
                double px(double x) => xSpan <= 0
                    ? (left + right) / 2
                    : left + ((x - minX) / xSpan).clamp(0.0, 1.0) * cw;

                final rawBw = (minGap / xSpan) * cw * 0.7;
                final barW = math.max(1.0, math.min(rawBw, cw * 0.15));

                // Белый фон
                canvas.setFillColor(PdfColors.white);
                canvas.setStrokeColor(PdfColors.white);
                canvas.setLineWidth(0);
                canvas.drawRect(left, bottom, cw, ch);

                // Сетка
                canvas.setStrokeColor(PdfColors.grey300);
                canvas.setLineWidth(0.3);
                for (int i = 0; i <= 5; i++) {
                  final y = py(yRange * i / 5);
                  canvas.drawLine(left, y, right, y);
                }

                // Рамка
                canvas.setStrokeColor(PdfColors.grey400);
                canvas.setLineWidth(0.5);
                canvas.drawLine(left, bottom, right, bottom);
                canvas.drawLine(left, top, right, top);
                canvas.drawLine(left, bottom, left, top);
                canvas.drawLine(right, bottom, right, top);

                // Столбцы: снизу вверх Белки → Жиры → Углеводы
                for (final s in spots) {
                  final cx = px(s.x);
                  var y = bottom;
                  final pH = s.prot / yRange * ch;
                  final fH = s.fat / yRange * ch;
                  final cH = s.carb / yRange * ch;
                  
                  if (pH > 0) {
                    canvas.setFillColor(PdfColors.red400);
                    canvas.setStrokeColor(PdfColors.red400); // КРИТИЧНО
                    canvas.setLineWidth(0);
                    canvas.drawRect(cx - barW / 2, y, barW, pH);
                  }
                  y += pH;
                  if (fH > 0) {
                    canvas.setFillColor(PdfColors.blue700);
                    canvas.setStrokeColor(PdfColors.blue700); // КРИТИЧНО
                    canvas.setLineWidth(0);
                    canvas.drawRect(cx - barW / 2, y, barW, fH);
                  }
                  y += fH;
                  if (cH > 0) {
                    canvas.setFillColor(PdfColors.amber700);
                    canvas.setStrokeColor(PdfColors.amber700); // КРИТИЧНО
                    canvas.setLineWidth(0);
                    canvas.drawRect(cx - barW / 2, y, barW, cH);
                  }
                }
              },
            ),
          ),
        ]),
        pw.SizedBox(height: 6),
        pw.SizedBox(
          height: 14,
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            _legendItem(PdfColors.red400, 'Белки'), pw.SizedBox(width: 16),
            _legendItem(PdfColors.blue700, 'Жиры'), pw.SizedBox(width: 16),
            _legendItem(PdfColors.amber700, 'Углеводы'),
          ]),
        ),
        pw.SizedBox(height: 2),
        pw.Row(children: [
          pw.SizedBox(width: 35, height: 16),
          _renderXAxisLabels(xFractions, xLabels, chartW),
        ]),
      ]),
    );
  }

  pw.Widget _legendItem(PdfColor color, String label) => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
    pw.Container(width: 10, height: 10, color: color), pw.SizedBox(width: 4),
    pw.Text(label, style: const pw.TextStyle(fontSize: 8))]);

  pw.Widget _normDistributionChart(int total, int inNorm, int aboveNorm) {
    if (total == 0) return pw.SizedBox.shrink();
    final pct = (inNorm / total * 100).round();
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.SizedBox(height: 40, child: pw.Row(children: [
        pw.Expanded(flex: inNorm > 0 ? inNorm : 1, child: pw.Container(color: PdfColors.green200, alignment: pw.Alignment.center,
            child: pw.Text('в норме', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white)))),
        pw.Expanded(flex: aboveNorm > 0 ? aboveNorm : 1, child: pw.Container(color: PdfColors.red400, alignment: pw.Alignment.center,
            child: pw.Text('выше нормы', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white)))),
      ])),
      pw.SizedBox(height: 4),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('$inNorm из $total ($pct%)', style: const pw.TextStyle(fontSize: 9)),
        pw.Text('$aboveNorm из $total (${100-pct}%)', style: const pw.TextStyle(fontSize: 9))]),
      pw.SizedBox(height: 12),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
        _metricCard('Всего\nизмерений', '$total', PdfColors.grey700),
        _metricCard('В норме', '$inNorm\n($pct%)', PdfColors.green700),
        _metricCard('Отклонения', '$aboveNorm\n(${100-pct}%)', PdfColors.red700)]),
    ]);
  }

  pw.Widget _metricCard(String label, String value, PdfColor color) => pw.Container(width: 100,
    padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Column(children: [
      pw.Text(label, style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.center),
      pw.SizedBox(height: 4),
      pw.Text(value, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: color), textAlign: pw.TextAlign.center)]));

  List<pw.Widget> _buildDay(List<_Diary> entries, String dateKey) {
    final date = DateTime.parse(dateKey);
    final widgets = <pw.Widget>[];
    widgets.add(pw.Container(margin: const pw.EdgeInsets.only(top: 12, bottom: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: pw.BoxDecoration(color: PdfColors.grey200, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(DateFormat('dd.MM.yyyy EEEE', 'ru').format(date), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))));
    final groups = <List<_Diary>>[];
    for (final e in entries) { if (groups.isNotEmpty && groups.last.first.cat == e.cat) groups.last.add(e); else groups.add([e]); }
    for (final g in groups) {
      final t0 = DateFormat('HH:mm').format(g.first.dt), t1 = DateFormat('HH:mm').format(g.last.dt);
      widgets.add(_groupBlock(g, g.length == 1 ? t0 : '$t0–$t1')); widgets.add(pw.SizedBox(height: 6)); }
    double sSum = 0; int sCnt = 0; double cal = 0, prot = 0, fat = 0, carb = 0;
    for (final e in entries) {
      if (e.cat == _DType.sugar) { sSum += e.sugar!.value; sCnt++; }
      if (e.cat == _DType.food) { if (e.meal != null) { cal += e.meal!.totalCalories; prot += e.meal!.totalProteins; fat += e.meal!.totalFats; carb += e.meal!.totalCarbs; }
      else if (e.food != null) { cal += e.food!.calories; prot += e.food!.proteins; fat += e.food!.fats; carb += e.food!.carbs; } }}
    widgets.add(pw.Container(padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(color: PdfColors.green50, border: pw.Border.all(color: PdfColors.green200), borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Итог дня:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        if (sCnt > 0) pw.Text('Ср. сахар: ${(sSum/sCnt).toStringAsFixed(1)}', style: const pw.TextStyle(fontSize: 9)),
        pw.Text('${cal.round()} ккал', style: const pw.TextStyle(fontSize: 9)),
        pw.Text('Б${prot.toStringAsFixed(0)} Ж${fat.toStringAsFixed(0)} У${carb.toStringAsFixed(0)}', style: const pw.TextStyle(fontSize: 9))])));
    widgets.add(pw.SizedBox(height: 12));
    return widgets;
  }

  pw.Widget _groupBlock(List<_Diary> g, String timeStr) {
    switch (g.first.cat) {
      case _DType.sugar: return pw.TableHelper.fromTextArray(border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
          cellStyle: const pw.TextStyle(fontSize: 8), cellPadding: const pw.EdgeInsets.all(3),
          headers: ['Замер сахара ($timeStr)', 'Контекст', 'Заметка'],
          data: g.map((e) => ['${DateFormat('HH:mm').format(e.dt)} — ${e.sugar!.value.toStringAsFixed(1)} ${e.sugar!.unit}', _contextLabel(e.sugar!.context), e.sugar!.note ?? '']).toList());
      case _DType.food: return pw.TableHelper.fromTextArray(border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.brown800),
          cellStyle: const pw.TextStyle(fontSize: 8), cellPadding: const pw.EdgeInsets.all(3),
          headers: ['Приём пищи', 'Время', 'Состав', 'Ккал', 'Б', 'Ж', 'У'],
          data: g.map((e) { if (e.meal != null) { final m = e.meal!;
            return [m.mealType, DateFormat('HH:mm').format(m.dateTime), m.items.map((p) => '${p.productName} ${p.weightG.round()}г').join(', '),
              m.totalCalories.round().toString(), m.totalProteins.toStringAsFixed(0), m.totalFats.toStringAsFixed(0), m.totalCarbs.toStringAsFixed(0)];
          } else { final f = e.food!; return ['Продукт', DateFormat('HH:mm').format(f.dateTime), '${f.product.name} ${f.grams.round()}г',
            f.calories.round().toString(), f.proteins.toStringAsFixed(0), f.fats.toStringAsFixed(0), f.carbs.toStringAsFixed(0)]; } }).toList());
      case _DType.med: return pw.TableHelper.fromTextArray(border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800),
          cellStyle: const pw.TextStyle(fontSize: 8), cellPadding: const pw.EdgeInsets.all(3),
          headers: ['Лекарства ($timeStr)', 'Дозировка'],
          data: g.map((e) { final i = e.medItem!; return [i.productName, '${i.amount} ${i.unit}${(i.dosage != null && i.dosage!.isNotEmpty) ? ' · ${i.dosage}' : ''}']; }).toList());
    }
  }

  String _hh(int h) => '${h.toString().padLeft(2, '0')}:00';
  String _contextLabel(String c) { switch (c) { case 'fasting': return 'Натощак'; case 'before_meal': return 'До еды';
    case 'after_meal': return 'После еды'; case 'bedtime': return 'Перед сном'; default: return c; } }
  pw.Widget _statBox(String label, String value) => pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
    pw.Text(label, style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))]);

  Future<pw.Font> _loadFont() async {
    for (final path in ['/system/fonts/Roboto-Regular.ttf', '/system/fonts/NotoSans-Regular.ttf', '/system/fonts/DroidSans.ttf']) {
      try { final f = File(path); if (await f.exists()) { final bytes = await f.readAsBytes();
        if (bytes.lengthInBytes > 1000 && bytes[0] == 0x00 && bytes[1] == 0x01) return pw.Font.ttf(bytes.buffer.asByteData()); }} catch (_) {} }
    try { final fd = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      if (fd.lengthInBytes > 1000 && fd.getUint8(0) == 0x00 && fd.getUint8(1) == 0x01) return pw.Font.ttf(fd); } catch (_) {}
    throw Exception('Шрифт с кириллицей не найден');
  }
}

enum _DType { sugar, food, med }
class _Diary { final _DType cat; final DateTime dt; final SugarRecord? sugar; final MealEntry? meal; final FoodEntry? food; final MedicationProductItem? medItem;
  _Diary(this.cat, this.dt, {this.sugar, this.meal, this.food, this.medItem}); }
class _Spot { final double x, y; final String label; _Spot({required this.x, required this.y, required this.label}); }
class _Macro { final double prot, fat, carb; _Macro(this.prot, this.fat, this.carb); }
class _MacroSpot { final double x, prot, fat, carb; final String label;
  _MacroSpot({required this.x, required this.prot, required this.fat, required this.carb, required this.label}); }
