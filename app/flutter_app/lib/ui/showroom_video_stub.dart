import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

Widget showroomVideo({
  String? url,
  String? captionsUrl,
  Uint8List? bytes,
  String? captions,
  String? posterUrl,
  ({Duration position, int revision})? seekRequest,
  bool inlinePreview = false,
}) => Center(
  child: Text(
    '영상 재생은 웹에서 지원합니다.',
    style: inlinePreview ? const TextStyle(color: Colors.white) : null,
  ),
);
