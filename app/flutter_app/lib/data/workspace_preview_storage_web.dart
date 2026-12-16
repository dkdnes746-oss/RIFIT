import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'models.dart';

@JS('refitWorkspacePreview.read')
external JSPromise<JSString?> _read(JSString key);

@JS('refitWorkspacePreview.write')
external JSPromise<JSAny?> _write(
  JSString key,
  JSString data,
  JSString? filePath,
  JSUint8Array? bytes,
);

@JS('refitWorkspacePreview.readFile')
external JSPromise<JSUint8Array?> _readFile(JSString path);

Future<Json> readRecord(String key) async =>
    jsonDecode((await _read(key.toJS).toDart)?.toDart ?? '{}') as Json;

Future<void> writeRecord(
  String key,
  Json value, {
  String? filePath,
  Uint8List? bytes,
}) async {
  await _write(
    key.toJS,
    jsonEncode(value).toJS,
    filePath?.toJS,
    bytes?.toJS,
  ).toDart;
}

Future<Uint8List?> readFile(String path) async =>
    (await _readFile(path.toJS).toDart)?.toDart;
