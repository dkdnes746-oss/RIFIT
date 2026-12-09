import 'dart:typed_data';

import 'package:image/image.dart' as img;

Uint8List preparePsigPhoto(Uint8List source) {
  if (source.isEmpty || source.length > 12 * 1024 * 1024) {
    throw const FormatException('12MB 이하의 사진을 선택해 주세요.');
  }
  final decoder = img.findDecoderForData(source);
  final info = decoder?.startDecode(source);
  if (info == null || info.width * info.height > 25000000) {
    throw const FormatException('읽을 수 없거나 너무 큰 사진입니다. 다른 사진을 선택하세요.');
  }
  final decoded = decoder?.decodeFrame(0);
  if (decoded == null) {
    throw const FormatException('읽을 수 없는 사진입니다. 다른 사진을 선택하세요.');
  }
  final upright = img.bakeOrientation(decoded);
  final bytes = upright.getBytes(order: img.ChannelOrder.rgb);
  var clean = img.Image.fromBytes(
    width: upright.width,
    height: upright.height,
    bytes: bytes.buffer,
    bytesOffset: bytes.offsetInBytes,
    order: img.ChannelOrder.rgb,
  );
  for (final size in [1000, 750, 500]) {
    if (clean.width > size || clean.height > size) {
      clean = clean.width >= clean.height
          ? img.copyResize(clean, width: size)
          : img.copyResize(clean, height: size);
    }
    final jpeg = img.encodeJpg(clean, quality: 76);
    if (jpeg.length <= 300 * 1024) return jpeg;
  }
  throw const FormatException('사진 크기를 줄일 수 없습니다. 다른 사진을 선택하세요.');
}
