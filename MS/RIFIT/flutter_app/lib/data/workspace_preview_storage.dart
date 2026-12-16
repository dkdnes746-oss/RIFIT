import 'dart:typed_data';

import 'models.dart';
import 'workspace_preview_storage_memory.dart'
    if (dart.library.js_interop) 'workspace_preview_storage_web.dart'
    as backend;

class WorkspacePreviewStorage {
  WorkspacePreviewStorage(CompanyRole role) : _prefix = role.name;

  final String _prefix;

  Future<Json> read(String key) => backend.readRecord('$_prefix/$key');

  Future<void> write(
    String key,
    Json value, {
    String? filePath,
    Uint8List? bytes,
  }) => backend.writeRecord(
    '$_prefix/$key',
    value,
    filePath: filePath == null ? null : '$_prefix/$filePath',
    bytes: bytes,
  );

  Future<Uint8List?> readFile(String path) =>
      backend.readFile('$_prefix/$path');
}
