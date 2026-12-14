import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart';

typedef PendingRfpFile = (
  String name,
  int? size,
  Future<Uint8List> Function() read,
);

BuyerRfpStore? openBuyerRfpReviewStore() => null;

Widget rfpDropTarget(ValueChanged<List<PendingRfpFile>> onFiles) =>
    const SizedBox.shrink();

Future<bool> rfpPdfHasText(Uint8List bytes) async =>
    throw UnsupportedError('Web preview only');

Future<void> checkRfpFormat(Uint8List bytes, RfpFormat format) async =>
    throw UnsupportedError('Web preview only');

Future<Map<String, dynamic>> renderRfpFile(
  Uint8List bytes,
  RfpFormat format,
  int page,
  int sheet,
) async => throw UnsupportedError('Web preview only');

void downloadRfpFile(String name, String mime, Uint8List bytes) =>
    throw UnsupportedError('Web preview only');
