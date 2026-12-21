import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_scan/core/services/perspective_crop_service.dart';

Uint8List _sampleImg(int w, int h) {
  final i = img.Image(width: w, height: h);
  img.fill(i, color: img.ColorRgb8(240, 240, 245));
  img.fillRect(i, x1: 10, y1: 10, x2: w - 10, y2: 24, color: img.ColorRgb8(20, 40, 80));
  return Uint8List.fromList(img.encodeJpg(i, quality: 90));
}

void main() {
  test('warpBytes performs 4-corner perspective warp cleanly', () {
    final raw = _sampleImg(200, 260);
    final warped = PerspectiveCropService.warpBytes(
      rawBytes: raw,
      corners: const [
        NormPoint(0.1, 0.1),
        NormPoint(0.9, 0.12),
        NormPoint(0.88, 0.9),
        NormPoint(0.08, 0.88),
      ],
    );
    final decoded = img.decodeJpg(warped);
    expect(decoded, isNotNull);
    expect(decoded!.width, greaterThan(100));
    expect(decoded.height, greaterThan(100));
  });

  test('combineIdCardBytes merges front and back cards onto A4 canvas', () {
    final front = _sampleImg(320, 200);
    final back = _sampleImg(320, 200);
    final combined = PerspectiveCropService.combineIdCardBytes(
      frontBytes: front,
      backBytes: back,
    );
    final decoded = img.decodeJpg(combined);
    expect(decoded, isNotNull);
    expect(decoded!.width, 1240);
    expect(decoded.height, 1754);
  });
}
