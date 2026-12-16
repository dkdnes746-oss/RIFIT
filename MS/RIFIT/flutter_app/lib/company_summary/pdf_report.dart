import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

typedef ReportLink = ({String label, Object? url});

class PdfReportSection {
  const PdfReportSection(
    this.title, {
    this.paragraphs = const [],
    this.columns = const [],
    this.rows = const [],
    this.links = const [],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> columns;
  final List<List<String>> rows;
  final List<ReportLink> links;
}

class PdfReport {
  const PdfReport({
    required this.title,
    required this.subject,
    required this.sections,
    this.landscape = false,
  });

  final String title;
  final String subject;
  final List<PdfReportSection> sections;
  final bool landscape;

  String get filename {
    final name = '$title - $subject'
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return 'REFIT - $name.pdf';
  }
}

const _navy = PdfColor.fromInt(0xFF17365D);
const _slate = PdfColor.fromInt(0xFF334155);
const _blue = PdfColor.fromInt(0xFF2563EB);
const _line = PdfColor.fromInt(0xFFDDE6F1);
const _tint = PdfColor.fromInt(0xFFF4F7FB);

Future<Uint8List> buildPdfReport(PdfReport report) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansKR-Variable.ttf'),
  );
  final document = pw.Document(
    title: '${report.title} | ${report.subject}',
    author: 'REFIT',
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: report.landscape
          ? PdfPageFormat.a4.landscape
          : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 28, 36, 28),
      theme: pw.ThemeData.withFont(base: font, bold: font),
      header: (_) => pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _line)),
        ),
        child: _text('REFIT  |  HR BPO PLATFORM', color: _navy),
      ),
      footer: (page) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _line)),
        ),
        alignment: pw.Alignment.centerRight,
        child: _text('${page.pageNumber} / ${page.pagesCount}', size: 9),
      ),
      build: (_) => [
        pw.SizedBox(height: 15),
        _text(report.title, color: _navy, size: 23, stroke: .48),
        pw.SizedBox(height: 3),
        _text(report.subject, size: 13, stroke: .23),
        for (final section in report.sections) ...[
          pw.NewPage(freeSpace: section.columns.isEmpty ? 64 : 96),
          pw.SizedBox(height: 11),
          _text(section.title, color: _navy, size: 14, stroke: .32),
          pw.SizedBox(height: 5),
          for (final paragraph in section.paragraphs)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: _text(paragraph, lineSpacing: 3),
            ),
          if (section.columns.isNotEmpty)
            pw.Table(
              border: pw.TableBorder.all(color: _line, width: .6),
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _tint),
                  children: [
                    for (final value in section.columns)
                      _cell(value, heading: true),
                  ],
                ),
                for (final row in section.rows)
                  pw.TableRow(
                    children: [for (final value in row) _cell(value)],
                  ),
              ],
            ),
          for (final link in section.links) _source(link),
        ],
      ],
    ),
  );
  return document.save();
}

pw.Widget _cell(String value, {bool heading = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 7),
  child: _text(
    value,
    color: heading ? _navy : _slate,
    stroke: heading ? .26 : .16,
    lineSpacing: 2,
  ),
);

// The bundled variable font embeds its thin default outlines in PDFs.
pw.Widget _text(
  String value, {
  PdfColor color = _slate,
  double size = 10,
  double stroke = .16,
  double lineSpacing = 0,
}) => pw.CustomPaint(
  painter: (canvas, _) => canvas
    ..setStrokeColor(color)
    ..setLineWidth(stroke),
  child: pw.Text(
    value,
    style: pw.TextStyle(
      color: color,
      fontSize: size,
      lineSpacing: lineSpacing,
      renderingMode: PdfTextRenderingMode.fillAndStroke,
    ),
  ),
);

pw.Widget _source(ReportLink link) {
  final uri = link.url is String ? Uri.tryParse(link.url as String) : null;
  final valid =
      uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4),
    child: valid
        ? pw.UrlLink(
            destination: uri.toString(),
            child: _text(link.label, color: _blue, size: 9),
          )
        : _text('${link.label} · 원문 미확인', size: 9),
  );
}
