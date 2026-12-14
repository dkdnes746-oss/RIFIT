import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'models.dart';
import 'vendor_bid_preparations.dart';

VendorBidPreparations browserVendorBidPreparations() => _BrowserPreparations();

class _BrowserPreparations implements VendorBidPreparations {
  static const _archives = 'archives';
  static const _files = 'files';
  static const _readError = WorkspaceException('브라우저에서 입찰 준비를 불러오지 못했습니다.');
  static const _writeError = WorkspaceException(
    '입찰 준비를 저장하지 못했습니다. 브라우저 저장 공간을 확인한 뒤 다시 시도하세요.',
  );
  late final Future<web.IDBDatabase> _database = _open();

  Future<web.IDBDatabase> _open() async {
    try {
      final request = web.window.indexedDB.open('rifit-vendor-preparations-preview', 1);
      request.onupgradeneeded = ((web.Event _) {
        final database = request.result as web.IDBDatabase;
        database.createObjectStore(_archives);
        database.createObjectStore(_files);
      }).toJS;
      final result = await _read(request);
      final database = result as web.IDBDatabase;
      database.onversionchange = ((web.Event _) => database.close()).toJS;
      return database;
    } catch (_) {
      throw _readError;
    }
  }

  Future<JSAny?> _read(web.IDBRequest request) {
    final result = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => result.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => result.completeError(_readError)).toJS;
    return result.future;
  }

  Archive? _decode(JSAny? value) {
    if (value == null) return null;
    final json = jsonDecode((value as JSString).toDart) as Json;
    return Archive.fromJson(json['id'] as String, json);
  }

  @override
  Future<List<Archive>> list() async {
    final database = await _database;
    final rows = await _read(database.transaction(_archives.toJS).objectStore(_archives).getAll());
    return (rows as JSArray<JSAny?>).toDart.map(_decode).whereType<Archive>().toList();
  }

  @override
  Future<Archive?> find(String id) async {
    final database = await _database;
    final value = await _read(database.transaction(_archives.toJS).objectStore(_archives).get(id.toJS));
    return _decode(value);
  }

  @override
  Future<Archive> update(
    String id,
    Archive Function(Archive? current) edit, {
    PreparedBidUpload? upload,
  }) async {
    final database = await _database;
    final transaction = database.transaction([_archives.toJS, _files.toJS].toJS, 'readwrite');
    final archives = transaction.objectStore(_archives);
    final request = archives.get(id.toJS);
    final result = Completer<Archive>();
    late Archive archive;
    transaction.oncomplete = ((web.Event _) => result.complete(archive)).toJS;
    transaction.onabort = ((web.Event _) {
      if (!result.isCompleted) result.completeError(_writeError);
    }).toJS;
    request.onsuccess = ((web.Event _) {
      try {
        archive = edit(_decode(request.result));
        archives.put(jsonEncode(archive.toJson()).toJS, id.toJS);
        if (upload != null) {
          transaction.objectStore(_files).put(upload.bytes.toJS, upload.path.toJS);
        }
      } catch (error, stack) {
        result.completeError(error is WorkspaceException ? error : _writeError, stack);
        transaction.abort();
      }
    }).toJS;
    return result.future;
  }

  @override
  Future<Uint8List?> readFile(String path) async {
    final database = await _database;
    final bytes = await _read(database.transaction(_files.toJS).objectStore(_files).get(path.toJS));
    return (bytes as JSUint8Array?)?.toDart;
  }
}
