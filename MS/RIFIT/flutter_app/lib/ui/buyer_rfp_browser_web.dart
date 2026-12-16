import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../data/buyer_rfp_record.dart';

typedef PendingRfpFile = (
  String name,
  int? size,
  Future<Uint8List> Function() read,
);

@JS('refitRfpReview.list')
external JSPromise<JSString> _list();

@JS('refitRfpReview.read')
external JSPromise<JSString?> _read(JSString id);

@JS('refitRfpReview.readFile')
external JSPromise<JSUint8Array> _readFile(JSString id, JSString fileId);

@JS('refitRfpReview.save')
external JSPromise<JSAny?> _save(
  JSString record,
  JSArray<JSUint8Array?> files,
  JSString? previousUpdate,
);

@JS('refitRfpReview.checkFormat')
external JSPromise<JSAny?> _checkFormat(JSUint8Array bytes, JSString format);

@JS('refitRfpReview.renderFile')
external JSPromise<JSString> _renderFile(
  JSUint8Array bytes,
  JSString format,
  JSNumber page,
  JSNumber sheet,
);

@JS('refitRfpReview.pdfHasText')
external JSPromise<JSBoolean> _pdfHasText(JSUint8Array bytes);

Future<bool> rfpPdfHasText(Uint8List bytes) async =>
    (await _pdfHasText(bytes.toJS).toDart).toDart;

BuyerRfpStore openBuyerRfpReviewStore() => const _BrowserRfpStore();

class _BrowserRfpStore implements EditableBuyerRfpPreviewStore {
  const _BrowserRfpStore();

  @override
  Future<List<BuyerRfpRecord>> list() async => [
    for (final record in jsonDecode((await _list().toDart).toDart) as List)
      BuyerRfpRecord.fromJson(record as Map<String, dynamic>),
  ];

  @override
  Future<BuyerRfpRecord?> read(String id) async {
    final raw = await _read(id.toJS).toDart;
    return raw == null
        ? null
        : BuyerRfpRecord.fromJson(
            jsonDecode(raw.toDart) as Map<String, dynamic>,
          );
  }

  @override
  Future<Uint8List> readFile(String id, RfpFile file) async =>
      (await _readFile(id.toJS, file.id.toJS).toDart).toDart;

  @override
  Future<BuyerRfpRecord> save(
    BuyerRfpRecord record,
    List<Uint8List?> files,
  ) async {
    await _save(
      jsonEncode(record.toJson()).toJS,
      [for (final bytes in files) bytes?.toJS].toJS,
      null,
    ).toDart;
    return record;
  }

  @override
  Future<BuyerRfpRecord> saveRegistered(
    BuyerRfpRecord record,
    List<Uint8List?> files,
    DateTime previousUpdate,
  ) async {
    await _save(
      jsonEncode(record.toJson()).toJS,
      [for (final bytes in files) bytes?.toJS].toJS,
      previousUpdate.toUtc().toIso8601String().toJS,
    ).toDart;
    return record;
  }
}

Future<void> checkRfpFormat(Uint8List bytes, RfpFormat format) async =>
    _checkFormat(bytes.toJS, format.name.toJS).toDart;

Future<Map<String, dynamic>> renderRfpFile(
  Uint8List bytes,
  RfpFormat format,
  int page,
  int sheet,
) async {
  final raw = await _renderFile(
    bytes.toJS,
    format.name.toJS,
    page.toJS,
    sheet.toJS,
  ).toDart;
  return jsonDecode(raw.toDart) as Map<String, dynamic>;
}

Widget rfpDropTarget(ValueChanged<List<PendingRfpFile>> onFiles) =>
    HtmlElementView.fromTagName(
      tagName: 'div',
      onElementCreated: (Object raw) {
        final element = raw as web.HTMLDivElement;
        element.setAttribute('aria-hidden', 'true');
        element.setAttribute('data-rfp-drop-target', 'true');
        element.addEventListener(
          'dragover',
          ((web.Event event) {
            event.preventDefault();
            (event as web.DragEvent).dataTransfer?.dropEffect = 'copy';
            element.style.backgroundColor = 'rgba(37, 99, 235, .10)';
          }).toJS,
        );
        element.addEventListener(
          'dragleave',
          ((web.Event event) {
            element.style.backgroundColor = 'transparent';
          }).toJS,
        );
        element.addEventListener(
          'drop',
          ((web.Event event) {
            event.preventDefault();
            element.style.backgroundColor = 'transparent';
            final files = (event as web.DragEvent).dataTransfer?.files;
            if (files == null) return;
            final dropped = <PendingRfpFile>[];
            for (var i = 0; i < files.length; i++) {
              final file = files.item(i);
              if (file != null) {
                dropped.add((
                  file.name,
                  file.size,
                  () async =>
                      (await file.arrayBuffer().toDart).toDart.asUint8List(),
                ));
              }
            }
            onFiles(dropped);
          }).toJS,
        );
      },
    );

void downloadRfpFile(String name, String mime, Uint8List bytes) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.append(link);
  link.click();
  link.remove();
  Future<void>.delayed(
    const Duration(seconds: 30),
    () => web.URL.revokeObjectURL(url),
  );
}
