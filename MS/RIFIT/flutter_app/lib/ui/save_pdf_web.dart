import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<void> savePdf(String name, Uint8List bytes) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.document.createElement('a') as web.HTMLAnchorElement;
  link
    ..href = url
    ..download = name;
  web.document.body?.append(link);
  try {
    link.click();
    await Future<void>.delayed(const Duration(seconds: 1));
  } finally {
    link.remove();
    web.URL.revokeObjectURL(url);
  }
}
