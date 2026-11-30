import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'dart:io';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';

class ExportService {
  final DatabaseHelper _db = DatabaseHelper.instance;

  Future<String> exportCsv(DateTime startDate, DateTime endDate) async {
    final records = await _db.getSugarRecords();

    final headers = [
      'Дата', 'Время', 'Значение', 'Единица', 'Контекст', 'Заметка'
    ];
    final rows = <List<String>>[
      headers,
      ...records.map((r) => [
            DateFormat('dd.MM.yyyy').format(r.dateTime),
            DateFormat('HH:mm').format(r.dateTime),
            r.value.toStringAsFixed(1),
            r.unit,
            r.context,
            r.note ?? '',
          ]),
    ];

    final csvData = const ListToCsvConverter().convert(rows);
    final dir = await getApplicationDocumentsDirectory();
    final fileName =
        'sugar_export_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(csvData);

    return file.path;
  }

  Future<void> shareCsv(DateTime startDate, DateTime endDate) async {
    final path = await exportCsv(startDate, endDate);
    await Share.shareXFiles(
      [XFile(path)],
      text: 'Экспорт дневника сахара',
    );
  }

  Future<Uint8List> generatePdf(DateTime startDate, DateTime endDate) async {
    final records = await _db.getSugarRecords();
    final pdf = pw.Document();

    final theme = pw.ThemeData.withFont(
      base: await _loadFont(),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text('Дневник сахара и питания',
                style: pw.TextStyle(fontSize: 24)),
          ),
          pw.Paragraph(
            text: 'Период: ${DateFormat('dd.MM.yyyy').format(startDate)}'
                ' - ${DateFormat('dd.MM.yyyy').format(endDate)}',
          ),
          pw.SizedBox(height: 20),
          if (records.isEmpty)
            pw.Paragraph(text: 'Нет данных за выбранный период')
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              headers: ['Дата', 'Время', 'Значение', 'Единица', 'Контекст'],
              data: records.map((r) => [
                    DateFormat('dd.MM.yyyy').format(r.dateTime),
                    DateFormat('HH:mm').format(r.dateTime),
                    r.value.toStringAsFixed(1),
                    r.unit,
                    r.context,
                  ]).toList(),
            ),
        ],
      ),
    );

    return pdf.save();
  }

  Future<void> sharePdf(DateTime startDate, DateTime endDate) async {
    final pdfData = await generatePdf(startDate, endDate);
    final dir = await getApplicationDocumentsDirectory();
    final fileName =
        'sugar_export_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(pdfData);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Экспорт дневника сахара',
    );
  }

  Future<pw.Font> _loadFont() async {
    final fontData = await rootBundle.load('fonts/Roboto-Regular.ttf');
    return pw.Font.ttf(fontData);
  }
}
