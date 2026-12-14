import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'buyer_rfp_record.dart';
import 'models.dart';

class FirebaseBuyerRfpStore implements BuyerRfpStore {
  const FirebaseBuyerRfpStore({
    required this.db,
    required this.storage,
    required this.orgId,
    required this.call,
    this.orgCollection = 'rifitOrgs',
  });

  final FirebaseFirestore db;
  final FirebaseStorage storage;
  final String orgId;
  final String orgCollection;
  final Future<Json> Function(String name, Json data) call;

  CollectionReference<Map<String, dynamic>> get _records =>
      db.collection('$orgCollection/$orgId/buyerRfps');

  @override
  Future<List<BuyerRfpRecord>> list() async {
    final snapshot = await _records
        .orderBy('updatedAt', descending: true)
        .limit(50)
        .get(const GetOptions(source: Source.server));
    return [
      for (final doc in snapshot.docs) BuyerRfpRecord.fromJson(doc.data()),
    ];
  }

  @override
  Future<BuyerRfpRecord?> read(String id) async {
    final snapshot = await _records
        .doc(id)
        .get(const GetOptions(source: Source.server));
    final data = snapshot.data();
    return data == null ? null : BuyerRfpRecord.fromJson(data);
  }

  @override
  Future<Uint8List> readFile(String id, RfpFile file) async {
    final bytes = await storage
        .ref('$orgCollection/$orgId/buyerRfps/$id/${file.id}')
        .getData(maxRfpFileBytes);
    if (bytes == null) throw const WorkspaceException('저장된 파일을 찾을 수 없습니다.');
    return bytes;
  }

  @override
  Future<BuyerRfpRecord> save(
    BuyerRfpRecord record,
    List<Uint8List?> files,
  ) async {
    if (record.files.length > maxRfpFiles) {
      throw const WorkspaceException('RFP 한 건에 파일을 최대 40개까지 첨부할 수 있습니다.');
    }
    for (final (index, file) in record.files.indexed) {
      if (files[index] case final bytes?) {
        try {
          await call('uploadBuyerRfpFile', {
            'recordId': record.id,
            'id': file.id,
            'name': file.name,
            'format': file.format.name,
            'base64': base64Encode(bytes),
          });
        } on WorkspaceException catch (error) {
          throw WorkspaceException('「${file.name}」 첨부 실패. ${error.message}');
        }
      }
    }
    final saved = await call('saveBuyerRfp', {
      'recordId': record.id,
      'title': record.title,
      'ids': [for (final file in record.files) file.id],
      'version': record.version,
      'register': record.registeredAt != null,
    });
    return BuyerRfpRecord.fromJson(
      Map<String, dynamic>.from(saved['record'] as Map),
    );
  }
}
