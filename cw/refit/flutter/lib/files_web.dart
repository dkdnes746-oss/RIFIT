import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<({String name, String base64})?> pickPdf() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'application/pdf,.pdf';
  final picked = Completer<web.File?>();
  input.onchange = ((web.Event _) {
    if (!picked.isCompleted) picked.complete(input.files?.item(0));
  }).toJS;
  input.oncancel = ((web.Event _) {
    if (!picked.isCompleted) picked.complete(null);
  }).toJS;
  input.click();
  final file = await picked.future;
  if (file == null) return null;
  if (file.size > 4 * 1024 * 1024) {
    throw const FormatException('4MB 이하 PDF를 선택해 주세요.');
  }
  final buffer = (await file.arrayBuffer().toDart).toDart.asUint8List();
  if (buffer.length < 5 ||
      ascii.decode(buffer.sublist(0, 5), allowInvalid: true) != '%PDF-') {
    throw const FormatException('PDF 문서를 선택해 주세요.');
  }
  return (name: file.name, base64: base64Encode(buffer));
}

void _save(String name, web.Blob blob) {
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}

void saveText(String filename, String content) {
  _save(
    filename,
    web.Blob(
      [('\uFEFF$content').toJS].toJS,
      web.BlobPropertyBag(type: 'text/plain;charset=utf-8'),
    ),
  );
}

void savePdf(String filename, String base64) {
  _save(
    filename,
    web.Blob(
      [base64Decode(base64).toJS].toJS,
      web.BlobPropertyBag(type: 'application/pdf'),
    ),
  );
}
