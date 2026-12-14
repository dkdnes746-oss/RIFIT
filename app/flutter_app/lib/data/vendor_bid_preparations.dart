import 'dart:typed_data';

import 'models.dart';

typedef PreparedBidUpload = ({String path, Uint8List bytes});

abstract interface class VendorBidPreparations {
  Future<List<Archive>> list();
  Future<Archive?> find(String id);

  Future<Archive> update(
    String id,
    Archive Function(Archive? current) edit, {
    PreparedBidUpload? upload,
  });

  Future<Uint8List?> readFile(String path);
}
