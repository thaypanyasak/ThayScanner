import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_scan/core/services/image_filter_service.dart';

Uint8List _createSampleDocumentImage({int width = 120, int height = 160}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(242, 236, 222)); // slightly warm paper
  // Draw dark simulated text bars
  img.fillRect(
    image,
    x1: 16,
    y1: 24,
    x2: width - 16,
    y2: 34,
    color: img.ColorRgb8(28, 28, 32),
  );
  img.fillRect(
    image,
    x1: 16,
    y1: 52,
    x2: width - 28,
    y2: 60,
    color: img.ColorRgb8(40, 40, 44),
  );
  // Simulate mild shadow corner
  img.fillRect(
    image,
    x1: width ~/ 2,
    y1: height ~/ 2,
    x2: width - 1,
    y2: height - 1,
    color: img.ColorRgb8(180, 174, 160),
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: 92));
}

void main() {
  test('all 5 filters process cleanly without errors', () {
    final sample = _createSampleDocumentImage();

    for (final filter in DocumentFilterType.values) {
      final out = ImageFilterService.processImageBytes(
        sample,
        ImageProcessParams(
          filterType: filter,
          brightness: 0.05,
          contrast: 1.1,
          jpegQuality: 85,
        ),
      );

      expect(out, isNotEmpty, reason: 'Filter ${filter.name} produced empty output');
      final decoded = img.decodeJpg(out);
      expect(decoded, isNotNull, reason: 'Filter ${filter.name} output not valid JPEG');
      expect(decoded!.width, 120);
      expect(decoded.height, 160);
    }
  });

  test('rotation swaps width and height for 90 degree turns', () {
    final sample = _createSampleDocumentImage(width: 100, height: 180);

    final out = ImageFilterService.processImageBytes(
      sample,
      const ImageProcessParams(
        filterType: DocumentFilterType.magicColor,
        rotationQuarterTurns: 1,
      ),
    );

    final decoded = img.decodeJpg(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, 180);
    expect(decoded.height, 100);
  });
}
