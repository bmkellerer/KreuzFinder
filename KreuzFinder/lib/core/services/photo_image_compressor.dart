import 'dart:typed_data';

import 'package:image/image.dart' as image;

const _maxStoredPhotoDimension = 2400;

Uint8List compressJpegForStorage(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) return bytes;

  final oriented = image.bakeOrientation(decoded);
  final resized =
      oriented.width > _maxStoredPhotoDimension ||
          oriented.height > _maxStoredPhotoDimension
      ? image.copyResize(
          oriented,
          width: oriented.width >= oriented.height
              ? _maxStoredPhotoDimension
              : null,
          height: oriented.height > oriented.width
              ? _maxStoredPhotoDimension
              : null,
          interpolation: image.Interpolation.average,
        )
      : oriented;
  final compressed = image.encodeJpg(resized, quality: 88);
  return compressed.length < bytes.length ? compressed : bytes;
}
