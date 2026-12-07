import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      start: now.subtract(const Duration(days: 7)),
      end: now,
    );
    bool loading = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Экспорт отчёта в PDF'),
          content: loading
              ? const SizedBox(
                  height: 80,
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Генерация отчёта...'),
                    ],
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Выберите период отчёта:'),
                    const SizedBox(height: 12),
                    Text(
                      '${DateFormat('dd.MM.yyyy').format(range.start)} — '
                      '${DateFormat('dd.MM.yyyy').format(range.end)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
          actions: [
            if (!loading)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
            if (!loading)
              FilledButton(
                onPressed: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange: range,
                  );
                  if (picked != null) {
                    setStateDialog(() => range = picked);
                  }
                },
                child: const Text('Выбрать период'),
              ),
            if (!loading)
              FilledButton.icon(
                onPressed: () async {
                  setStateDialog(() => loading = true);
                  try {
                    final path = await generateAndSavePdf(
                      range.start,
                      DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59),
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Отчёт сохранён: $path')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setStateDialog(() => loading = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Ошибка: $e')),
                      );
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

  Future<String> generateAndSavePdf(DateTime start, DateTime end) async {
    final pdfData = await generatePdf(start, end);
    final downloadsDir = Directory('/storage/emulated/0/Download');
    if (!await downloadsDir.exists()) {
      throw Exception('Папка Downloads недоступна');
    }
    final timestamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File('${downloadsDir.path}/otchet_chernova_$timestamp.pdf');
    await file.writeAsBytes(pdfData);
    return file.path;
  }

  Future<Uint8List> generatePdf(DateTime start, DateTime end) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final theme = pw.ThemeData.withFont(base: font);

    final allSugar = await _db.getSugarRecords();
    final allMeals = await _db.getAllMealEntries();
    final allMedications = await _db.getAllMedicationEntries();
    final allFoodEntries = await _db.getFoodEntries();

    final sugar = allSugar
        .where((r) => !r.dateTime.isBefore(start) && !r.dateTime.isAfter(end))
        .toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final meals = allMeals
        .where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end))
        .toList();
    final medications = allMedications
        .where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end))
        .toList();
    final foodEntries = allFoodEntries
        .where((e) => !e.dateTime.isBefore(start) && !e.dateTime.isAfter(end))
        .toList();

    final daysCount = end.difference(start).inDays + 1;
    final avgSugar = sugar.isNotEmpty
        ? sugar.map((r) => r.value).reduce((a, b) => a + b) / sugar.length
        : 0.0;

    double totalCal = 0, totalProt = 0, totalFat = 0, totalCarb = 0;
    for (final m in meals) {
      totalCal += m.totalCalories;
      totalProt += m.totalProteins;
      totalFat += m.totalFats;
      totalCarb += m.totalCarbs;
    }
    for (final e in foodEntries) {
      totalCal += e.calories;
      totalProt += e.proteins;
      totalFat += e.fats;
      totalCarb += e.carbs;
    }
    final avgCal = daysCount > 0 ? totalCal / daysCount : 0.0;
    final avgProt = daysCount > 0 ? totalProt / daysCount : 0.0;
    final avgFat = daysCount > 0 ? totalFat / daysCount : 0.0;
    final avgCarb = daysCount > 0 ? totalCarb / daysCount : 0.0;

    final medMap = <String, String>{};
    for (final entry in medications) {
      for (final item in entry.items) {
        final key = item.productName;
        final dosage = item.dosage != null && item.dosage!.isNotEmpty
            ? item.dosage!
            : '${item.amount} ${item.unit}';
        medMap[key] = dosage;
      }
    }
    final medList = medMap.entries.map((e) => '${e.key} ${e.value}').toList();

    final hourSums = <int, double>{};
    final hourCounts = <int, int>{};
    for (final r in sugar) {
      final h = r.dateTime.hour;
      hourSums[h] = (hourSums[h] ?? 0) + r.value;
      hourCounts[h] = (hourCounts[h] ?? 0) + 1;
    }
    final hourlyAvg = <int, double>{};
    for (final e in hourSums.entries) {
      hourlyAvg[e.key] = e.value / hourCounts[e.key]!;
    }

    final calorieByDay = <DateTime, double>{};
    for (final m in meals) {
      final day = DateTime(m.dateTime.year, m.dateTime.month, m.dateTime.day);
      calorieByDay[day] = (calorieByDay[day] ?? 0) + m.totalCalories;
    }
    for (final e in foodEntries) {
      final day = DateTime(e.dateTime.year, e.dateTime.month, e.dateTime.day);
      calorieByDay[day] = (calorieByDay[day] ?? 0) + e.calories;
    }

    final diaryEntries = <_DiaryEntry>[];
    for (final r in sugar) {
      diaryEntries.add(_DiaryEntry(type: _DiaryType.sugar, dateTime: r.dateTime, sugarRecord: r));
    }
    for (final m in meals) {
      diaryEntries.add(_DiaryEntry(type: _DiaryType.meal, dateTime: m.dateTime, mealEntry: m));
    }
    for (final med in medications) {
      for (final item in med.items) {
        diaryEntries.add(_DiaryEntry(type: _DiaryType.medication, dateTime: med.dateTime, medicationItem: item));
      }
    }
    for (final e in foodEntries) {
      diaryEntries.add(_DiaryEntry(type: _DiaryType.foodEntry, dateTime: e.dateTime, foodEntry: e));
    }
    diaryEntries.sort((a, b) => a.dateTime.compareTo(b.dateTime));

    final periodDays = end.difference(start).inDays + 1;
    final sugarSpots = periodDays <= 14 ? _groupSugarByHour(sugar) : _groupSugarByDay(sugar);
    final calorieSpots = _groupCalorieByDay(calorieByDay, start, end);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              'Отчёт Чернова Сергея Витальевича',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Paragraph(text: 'Дата формирования: ${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.now())}'),
          pw.Paragraph(text: 'Период: ${DateFormat('dd.MM.yyyy').format(start)} — ${DateFormat('dd.MM.yyyy').format(end)} ($daysCount дн.)'),
          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 12),
          pw.Text('Сводные показатели', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _statBox('Средний сахар', '${avgSugar.toStringAsFixed(1)} ммоль/л'),
              _statBox('Средние ккал/день', '${avgCal.round()}'),
              _statBox('Белки/день', '${avgProt.toStringAsFixed(1)} г'),
              _statBox('Жиры/день', '${avgFat.toStringAsFixed(1)} г'),
              _statBox('Углеводы/день', '${avgCarb.toStringAsFixed(1)} г'),
            ],
          ),
          pw.SizedBox(height: 12),
          if (medList.isNotEmpty) ...[
            pw.Text('Принимаемые лекарства:', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.Bullet(text: medList.join('; ')),
          ],
          pw.SizedBox(height: 16),
          if (sugar.isNotEmpty) ...[
            pw.Text('График уровня сахара', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            _buildChart(
              spots: sugarSpots,
              minY: _calcMinY(sugarSpots.map((e) => e.y).toList()),
              maxY: _calcMaxY(sugarSpots.map((e) => e.y).toList()),
              lineColor: PdfColors.blue700,
              normalMin: 4.0,
              normalMax: 7.0,
              xLabels: sugarSpots.map((e) => e.label).toList(),
            ),
            pw.SizedBox(height: 16),
          ],
          if (hourlyAvg.isNotEmpty) ...[
            pw.Text('Сахар по часам суток', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            _buildChart(
              spots: _hourlyToSpots(hourlyAvg),
              minY: _calcMinY(hourlyAvg.values.toList()),
              maxY: _calcMaxY(hourlyAvg.values.toList()),
              lineColor: PdfColors.purple700,
              normalMin: 4.0,
              normalMax: 7.0,
              xLabels: _hourlyToSpots(hourlyAvg).map((e) => e.label).toList(),
            ),
            pw.SizedBox(height: 16),
          ],
          if (calorieSpots.isNotEmpty) ...[
            pw.Text('Калории', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            _buildChart(
              spots: calorieSpots,
              minY: 0,
              maxY: _calcMaxY(calorieSpots.map((e) => e.y).toList()) * 1.15,
              lineColor: PdfColors.orange700,
              goalLine: 2500,
              xLabels: calorieSpots.map((e) => e.label).toList(),
            ),
          ],
        ],
      ),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        build: (context) => [
          pw.Header(level: 1, child: pw.Text('Дневник', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 8),
          if (diaryEntries.isEmpty)
            pw.Paragraph(text: 'Нет записей за выбранный период')
          else
            ..._buildDiaryPages(diaryEntries),
        ],
      ),
    );

    return pdf.save();
  }

  List<pw.Widget> _buildDiaryPages(List<_DiaryEntry> entries) {
    final byDay = <String, List<_DiaryEntry>>{};
    for (final e in entries) {
      final key = DateFormat('yyyy-MM-dd').format(e.dateTime);
      byDay.putIfAbsent(key, () => []).add(e);
    }
    final sortedKeys = byDay.keys.toList()..sort();
    final widgets = <pw.Widget>[];
    for (final key in sortedKeys) {
      final dayEntries = byDay[key]!;
      final dayDate = DateTime.parse(key);
      double daySugarSum = 0;
      int daySugarCount = 0;
      double dayCal = 0, dayProt = 0, dayFat = 0, dayCarb = 0;
      for (final e in dayEntries) {
        if (e.type == _DiaryType.sugar && e.sugarRecord != null) {
          daySugarSum += e.sugarRecord!.value;
          daySugarCount++;
        }
        if (e.type == _DiaryType.meal && e.mealEntry != null) {
          dayCal += e.mealEntry!.totalCalories;
          dayProt += e.mealEntry!.totalProteins;
          dayFat += e.mealEntry!.totalFats;
          dayCarb += e.mealEntry!.totalCarbs;
        }
        if (e.type == _DiaryType.foodEntry && e.foodEntry != null) {
          dayCal += e.foodEntry!.calories;
          dayProt += e.foodEntry!.proteins;
          dayFat += e.foodEntry!.fats;
          dayCarb += e.foodEntry!.carbs;
        }
      }
      final dayAvgSugar = daySugarCount > 0 ? daySugarSum / daySugarCount : 0.0;
      widgets.add(
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(height: 12),
            pw.Text(DateFormat('dd.MM.yyyy EEEE', 'ru').format(dayDate), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              cellStyle: pw.TextStyle(fontSize: 9),
              cellPadding: const pw.EdgeInsets.all(3),
              headers: ['Время', 'Тип', 'Описание', 'Ккал', 'Б', 'Ж', 'У'],
              data: dayEntries.map((e) => _diaryRow(e)).toList(),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(color: PdfColors.grey200, borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Итоги дня:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  if (daySugarCount > 0) pw.Text('Ср. сахар: ${dayAvgSugar.toStringAsFixed(1)}', style: pw.TextStyle(fontSize: 9)),
                  pw.Text('${dayCal.round()} ккал', style: pw.TextStyle(fontSize: 9)),
                  pw.Text('Б${dayProt.toStringAsFixed(0)}', style: pw.TextStyle(fontSize: 9)),
                  pw.Text('Ж${dayFat.toStringAsFixed(0)}', style: pw.TextStyle(fontSize: 9)),
                  pw.Text('У${dayCarb.toStringAsFixed(0)}', style: pw.TextStyle(fontSize: 9)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return widgets;
  }

  List<String> _diaryRow(_DiaryEntry e) {
    final time = DateFormat('HH:mm').format(e.dateTime);
    switch (e.type) {
      case _DiaryType.sugar:
        final r = e.sugarRecord!;
        final ctx = _contextLabel(r.context);
        return [time, 'Сахар', '$ctx: ${r.value.toStringAsFixed(1)} ${r.unit}', '', '', '', ''];
      case _DiaryType.meal:
        final m = e.mealEntry!;
        final products = m.items.map((p) => '${p.productName} ${p.weightG.round()}г').join(', ');
        return [time, 'Приём: ${m.mealType}', products, m.totalCalories.round().toString(), m.totalProteins.toStringAsFixed(0), m.totalFats.toStringAsFixed(0), m.totalCarbs.toStringAsFixed(0)];
      case _DiaryType.medication:
        final item = e.medicationItem!;
        final desc = '${item.productName} ${item.amount} ${item.unit}${item.dosage != null && item.dosage!.isNotEmpty ? ' · ${item.dosage}' : ''}';
        return [time, 'Лекарство', desc, '', '', '', ''];
      case _DiaryType.foodEntry:
        final fe = e.foodEntry!;
        return [time, 'Продукт', '${fe.product.name} ${fe.grams.round()}г', fe.calories.round().toString(), fe.proteins.toStringAsFixed(0), fe.fats.toStringAsFixed(0), fe.carbs.toStringAsFixed(0)];
    }
  }

  String _contextLabel(String context) {
    switch (context) {
      case 'fasting': return 'Натощак';
      case 'before_meal': return 'До еды';
      case 'after_meal': return 'После еды';
      case 'bedtime': return 'Перед сном';
      default: return context;
    }
  }

  // ===== Графики через PdfGraphics (правильный API для pdf 3.11.3) =====

  pw.Widget _buildChart({
    required List<_ChartSpot> spots,
    required double minY,
    required double maxY,
    required PdfColor lineColor,
    double? normalMin,
    double? normalMax,
    double? goalLine,
    required List<String> xLabels,
  }) {
    if (spots.isEmpty) return pw.SizedBox.shrink();
    final yRange = maxY - minY;
    if (yRange <= 0) return pw.SizedBox.shrink();

    return pw.Column(
      children: [
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)),
          child: pw.CustomPaint(
            size: const PdfPoint(400, 180),
            painter: (PdfGraphics canvas, PdfPoint size) {
              final left = 35.0;
              final right = size.x - 10;
              final top = 10.0;
              final bottom = size.y - 20;
              final chartWidth = right - left;
              final chartHeight = bottom - top;

              // Сетка
              final ySteps = 5;
              canvas.setStrokeColor(PdfColors.grey300);
              canvas.setLineWidth(0.5);
              for (int i = 0; i <= ySteps; i++) {
                final y = top + chartHeight * (1 - i / ySteps);
                canvas.drawLine(left, y, right, y);
              }

              // Зона нормы
              if (normalMin != null && normalMax != null) {
                final y1 = top + chartHeight * (1 - (normalMin - minY) / yRange);
                final y2 = top + chartHeight * (1 - (normalMax - minY) / yRange);
                canvas.setFillColor(PdfColors.green100);
                canvas.drawRect(left, y2, right - left, y1 - y2);
              }

              // Линия цели
              if (goalLine != null && goalLine > minY && goalLine < maxY) {
                final y = top + chartHeight * (1 - (goalLine - minY) / yRange);
                canvas.setStrokeColor(PdfColors.red400);
                canvas.setLineWidth(1);
                canvas.drawLine(left, y, right, y);
              }

              // Линия графика
              if (spots.length > 1) {
                canvas.setStrokeColor(lineColor);
                canvas.setLineWidth(1.5);
                final points = <PdfPoint>[];
                for (int i = 0; i < spots.length; i++) {
                  final x = left + chartWidth * i / (spots.length - 1);
                  final y = top + chartHeight * (1 - (spots[i].y - minY) / yRange);
                  points.add(PdfPoint(x, y));
                }
                canvas.moveTo(points[0].x, points[0].y);
                for (int i = 1; i < points.length; i++) {
                  canvas.lineTo(points[i].x, points[i].y);
                }
                canvas.strokePath();

                // Точки
                canvas.setFillColor(lineColor);
                for (final p in points) {
                  canvas.drawRect(p.x - 1.5, p.y - 1.5, 3, 3);
                }
              }
            },
          ),
        ),
        // Подписи X
        pw.SizedBox(height: 4),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(xLabels.isNotEmpty ? xLabels.first : '', style: pw.TextStyle(fontSize: 7)),
            pw.Text(xLabels.length > 2 ? xLabels[xLabels.length ~/ 2] : '', style: pw.TextStyle(fontSize: 7)),
            pw.Text(xLabels.isNotEmpty ? xLabels.last : '', style: pw.TextStyle(fontSize: 7)),
          ],
        ),
      ],
    );
  }

  List<_ChartSpot> _groupSugarByDay(List<SugarRecord> sugar) {
    final byDay = <DateTime, List<double>>{};
    for (final r in sugar) {
      final day = DateTime(r.dateTime.year, r.dateTime.month, r.dateTime.day);
      byDay.putIfAbsent(day, () => []).add(r.value);
    }
    final sorted = byDay.keys.toList()..sort();
    return sorted.map((d) {
      final avg = byDay[d]!.reduce((a, b) => a + b) / byDay[d]!.length;
      return _ChartSpot(y: avg, label: '${d.day}.${d.month}');
    }).toList();
  }

  List<_ChartSpot> _groupSugarByHour(List<SugarRecord> sugar) {
    final hourSums = <int, double>{};
    final hourCounts = <int, int>{};
    for (final r in sugar) {
      final h = r.dateTime.hour;
      hourSums[h] = (hourSums[h] ?? 0) + r.value;
      hourCounts[h] = (hourCounts[h] ?? 0) + 1;
    }
    final result = <_ChartSpot>[];
    for (int h = 0; h < 24; h++) {
      if (hourCounts.containsKey(h)) {
        result.add(_ChartSpot(y: hourSums[h]! / hourCounts[h]!, label: '${h.toString().padLeft(2, '0')}:00'));
      }
    }
    return result;
  }

  List<_ChartSpot> _hourlyToSpots(Map<int, double> hourlyAvg) {
    final result = <_ChartSpot>[];
    for (int h = 0; h < 24; h++) {
      if (hourlyAvg.containsKey(h)) {
        result.add(_ChartSpot(y: hourlyAvg[h]!, label: '${h.toString().padLeft(2, '0')}:00'));
      }
    }
    return result;
  }

  List<_ChartSpot> _groupCalorieByDay(Map<DateTime, double> byDay, DateTime start, DateTime end) {
    final result = <_ChartSpot>[];
    var d = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    while (!d.isAfter(last)) {
      final val = byDay[d] ?? 0.0;
      result.add(_ChartSpot(y: val, label: '${d.day}.${d.month}'));
      d = d.add(const Duration(days: 1));
    }
    return result;
  }

  double _calcMinY(List<double> values) {
    if (values.isEmpty) return 0;
    final min = values.reduce((a, b) => a < b ? a : b);
    return (min - 1).clamp(0.0, double.infinity);
  }

  double _calcMaxY(List<double> values) {
    if (values.isEmpty) return 10;
    return values.reduce((a, b) => a > b ? a : b) + 1;
  }

  pw.Widget _statBox(String label, String value) {
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(label, style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.SizedBox(height: 4),
        pw.Text(value, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  Future<pw.Font> _loadFont() async {
    final fontData = await rootBundle.load('fonts/Roboto-Regular.ttf');
    return pw.Font.ttf(fontData);
  }
}

enum _DiaryType { sugar, meal, medication, foodEntry }

class _DiaryEntry {
  final _DiaryType type;
  final DateTime dateTime;
  final SugarRecord? sugarRecord;
  final MealEntry? mealEntry;
  final MedicationProductItem? medicationItem;
  final FoodEntry? foodEntry;
  _DiaryEntry({required this.type, required this.dateTime, this.sugarRecord, this.mealEntry, this.medicationItem, this.foodEntry});
}

class _ChartSpot {
  final double y;
  final String label;
  _ChartSpot({required this.y, required this.label});
}
