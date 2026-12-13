import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:kreuz_finder/core/services/photo_image_compressor.dart';

void main() {
  test('reduces large JPEGs while preserving their orientation', () {
    final source = image.Image(width: 3000, height: 2000);
    image.fill(source, color: image.ColorRgb8(80, 100, 120));
    final original = image.encodeJpg(source, quality: 100);

    final compressed = compressJpegForStorage(original);
    final decoded = image.decodeImage(compressed);

    expect(decoded, isNotNull);
    expect(decoded!.width, 2400);
    expect(decoded.height, 1600);
    expect(compressed.length, lessThan(original.length));
  });
}
