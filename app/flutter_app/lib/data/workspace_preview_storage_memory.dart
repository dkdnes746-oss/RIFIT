import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

final _records = <String, String>{};
final _files = <String, Uint8List>{};

Future<Json> readRecord(String key) async =>
    jsonDecode(_records[key] ?? '{}') as Json;

Future<void> writeRecord(
  String key,
  Json value, {
  String? filePath,
  Uint8List? bytes,
}) async {
  final encoded = jsonEncode(value);
  if (filePath != null && bytes != null)
    _files[filePath] = Uint8List.fromList(bytes);
  _records[key] = encoded;
}

Future<Uint8List?> readFile(String path) async {
  final value = _files[path];
  return value == null ? null : Uint8List.fromList(value);
}
