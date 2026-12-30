import 'package:material_ui/material_ui.dart';

import '../company_summary/pdf_report.dart';
import 'save_pdf.dart';

class PdfDownloadButton extends StatefulWidget {
  const PdfDownloadButton({
    super.key,
    required this.report,
    this.compact = false,
  });

  final PdfReport Function() report;
  final bool compact;

  @override
  State<PdfDownloadButton> createState() => _PdfDownloadButtonState();
}

class _PdfDownloadButtonState extends State<PdfDownloadButton> {
  bool _downloading = false;

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final report = widget.report();
      final bytes = await buildPdfReport(report);
      if (mounted) await savePdf(report.filename, bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF를 다운로드하지 못했습니다. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _downloading ? null : _download;
    final label = _downloading ? 'PDF 만드는 중' : 'PDF 다운로드';
    final icon = _downloading
        ? const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.picture_as_pdf_outlined, size: 19);
    if (widget.compact) {
      return IconButton.outlined(
        onPressed: onPressed,
        tooltip: label,
        icon: icon,
      );
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: Text(label),
    );
  }
}
