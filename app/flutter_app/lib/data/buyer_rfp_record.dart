import 'dart:math';
import 'dart:typed_data';

const maxRfpFileBytes = 8 * 1024 * 1024;
const maxRfpFiles = 40;

enum RfpFormat {
  pdf('PDF', 'application/pdf'),
  docx(
    'Word',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  xlsx(
    'Excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  const RfpFormat(this.label, this.mime);
  final String label;
  final String mime;

  static RfpFormat? forName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return null;
    final suffix = name.substring(dot + 1).toLowerCase();
    return values.where((format) => format.name == suffix).firstOrNull;
  }
}

String newRfpId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class RfpFile {
  const RfpFile(this.id, this.name, this.format, this.size);
  final String id;
  final String name;
  final RfpFormat format;
  final int size;

  factory RfpFile.fromJson(Map<String, dynamic> json) => RfpFile(
    json['id'] as String,
    json['name'] as String,
    RfpFormat.values.byName(json['format'] as String),
    json['size'] as int,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'format': format.name,
    'size': size,
  };
}

class BuyerRfpRecord {
  const BuyerRfpRecord({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.files,
    this.registeredAt,
    this.version,
  });
  final String id;
  final String title;
  final DateTime updatedAt;
  final DateTime? registeredAt;
  final List<RfpFile> files;
  final String? version;

  String get number => 'RFP-${id.toUpperCase()}';

  factory BuyerRfpRecord.fromJson(Map<String, dynamic> json) => BuyerRfpRecord(
    id: json['id'] as String,
    title: json['title'] as String,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    registeredAt: switch (json['registeredAt']) {
      final String date => DateTime.parse(date),
      _ => null,
    },
    version: json['version'] as String?,
    files: [
      for (final file in json['files'] as List)
        RfpFile.fromJson(Map<String, dynamic>.from(file as Map)),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'visibility': 'private',
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'registeredAt': registeredAt?.toUtc().toIso8601String(),
    'version': version,
    'files': [for (final file in files) file.toJson()],
  };
}

abstract interface class BuyerRfpStore {
  Future<List<BuyerRfpRecord>> list();
  Future<BuyerRfpRecord?> read(String id);
  Future<Uint8List> readFile(String id, RfpFile file);
  Future<BuyerRfpRecord> save(BuyerRfpRecord record, List<Uint8List?> files);
}

abstract interface class EditableBuyerRfpPreviewStore implements BuyerRfpStore {
  Future<BuyerRfpRecord> saveRegistered(
    BuyerRfpRecord record,
    List<Uint8List?> files,
    DateTime previousUpdate,
  );
}
