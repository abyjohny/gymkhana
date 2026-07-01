import 'dart:io';
import 'package:excel/excel.dart' as ex;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:gymkhana/core/services/folder_manager.dart';
import 'package:path/path.dart' as p;

class ReportData {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final Map<String, String> summaryKpis;

  ReportData({
    required this.title,
    required this.headers,
    required this.rows,
    required this.summaryKpis,
  });
}

// 1. PDF Report Exporter
class PdfReportExporter {
  static Future<File> export(ReportData reportData) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return [
            // Title Header
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    reportData.title,
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Generated on: ${DateTime.now().toLocal().toString().substring(0, 16)}',
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Summary KPIs
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                color: PdfColors.grey100,
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: reportData.summaryKpis.entries.map((entry) {
                  return pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        entry.key,
                        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        entry.value,
                        style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
            pw.SizedBox(height: 20),

            // Table Columns & Grid
            pw.TableHelper.fromTextArray(
              headers: reportData.headers,
              data: reportData.rows,
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo900),
              rowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
              cellAlignment: pw.Alignment.centerLeft,
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerHeight: 25,
              cellHeight: 20,
            ),
          ];
        },
      ),
    );

    final folderMgr = FolderManager.instance;
    await folderMgr.init();

    final fileName = 'report_${reportData.title.toLowerCase().replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final targetFile = File(p.join(folderMgr.reportsDir.path, fileName));
    
    await targetFile.writeAsBytes(await pdf.save());
    return targetFile;
  }

  // Trigger system print dialogue directly
  static Future<void> printReport(ReportData reportData) async {
    final pdfFile = await export(reportData);
    await Printing.layoutPdf(
      onLayout: (_) => pdfFile.readAsBytes(),
    );
  }
}

// 2. Excel Report Exporter
class ExcelReportExporter {
  static Future<File> export(ReportData reportData) async {
    final excel = ex.Excel.createExcel();
    final sheet = excel['Sheet1'];

    // Write title
    sheet.appendRow([ex.TextCellValue(reportData.title)]);
    sheet.appendRow([ex.TextCellValue('Generated on: ${DateTime.now().toLocal().toString()}')]);
    sheet.appendRow([]); // Empty row spacer

    // Write KPIs summary
    sheet.appendRow([ex.TextCellValue('SUMMARY INDICATORS')]);
    reportData.summaryKpis.forEach((key, val) {
      sheet.appendRow([ex.TextCellValue(key), ex.TextCellValue(val)]);
    });
    sheet.appendRow([]); // Spacer

    // Write Table Headers
    sheet.appendRow(reportData.headers.map((h) => ex.TextCellValue(h)).toList());

    // Write Table Data Rows
    for (final row in reportData.rows) {
      sheet.appendRow(row.map((r) => ex.TextCellValue(r)).toList());
    }

    final folderMgr = FolderManager.instance;
    await folderMgr.init();

    final fileName = 'report_${reportData.title.toLowerCase().replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    final targetPath = p.join(folderMgr.reportsDir.path, fileName);
    final targetFile = File(targetPath);

    final bytes = excel.encode();
    if (bytes != null) {
      await targetFile.writeAsBytes(bytes);
    }

    return targetFile;
  }
}
