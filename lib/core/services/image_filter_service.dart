import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../constants/app_constants.dart';
import 'file_storage_service.dart';
import 'isolate_runner.dart';
import 'native_image_bridge.dart';

/// Five CamScanner-style document enhancement modes (Thai UI labels).
enum DocumentFilterType {
  original,
  magicColor,
  lighten,
  grayscale,
  blackWhite;

  String get displayName => switch (this) {
        DocumentFilterType.original => 'ต้นฉบับ',
        DocumentFilterType.magicColor => 'สีคมชัด',
        DocumentFilterType.lighten => 'สว่างขึ้น',
        DocumentFilterType.grayscale => 'ขาวเทา',
        DocumentFilterType.blackWhite => 'ขาวดำ',
      };

  static DocumentFilterType fromName(String? value) {
    for (final f in DocumentFilterType.values) {
      if (f.name == value) return f;
    }
    return DocumentFilterType.original;
  }
}

/// Immutable rendering parameters for a single document page.
final class ImageProcessParams {
  const ImageProcessParams({
    this.filterType = DocumentFilterType.original,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.sharpness = 0.25,
    this.rotationQuarterTurns = 0,
    this.maxDimension,
    this.jpegQuality = AppConstants.previewJpegQuality,
  });

  final DocumentFilterType filterType;
  final double brightness;
  final double contrast;
  final double sharpness;
  final int rotationQuarterTurns;
  final int? maxDimension;
  final int jpegQuality;

  int get normalizedTurns => ((rotationQuarterTurns % 4) + 4) % 4;

  String cacheKey(String pageId) {
    final bKey = (brightness * 100).round();
    final cKey = (contrast * 100).round();
    final sKey = (sharpness * 100).round();
    final dKey = maxDimension ?? 0;
    return '${pageId}_${filterType.name}_b${bKey}_c${cKey}_s${sKey}_r${normalizedTurns}_d${dKey}_q$jpegQuality.jpg';
  }
}

/// Hybrid image filter engine:
/// - On **iOS**: calls native Swift **Core Image (Metal GPU)** with Illumination Normalization.
/// - On **Android / Web / Unit tests**: falls back cleanly to pure-Dart Isolate engine.
class ImageFilterService {
  const ImageFilterService();

  Future<String> renderToCache({
    required String pageId,
    required String originalPath,
    required String outputDir,
    required ImageProcessParams params,
  }) async {
    final fileName = params.cacheKey(pageId);
    final outPath = FileStorageService.joinPath(outputDir, fileName);

    if (await FileStorageService.fileExistsWithContent(outPath)) {
      return outPath;
    }

    // Fast path: iOS Metal GPU Core Image pipeline.
    if (NativeImageBridge.isSupported && !originalPath.startsWith('mem://')) {
      final nativeBytes = await NativeImageBridge.processImageNative(
        inputPath: originalPath,
        outputPath: outPath,
        filterType: params.filterType.name,
        brightness: params.brightness,
        contrast: params.contrast,
        sharpness: params.sharpness,
        rotationQuarterTurns: params.normalizedTurns,
        maxDimension: params.maxDimension ?? 0,
        jpegQuality: params.jpegQuality,
      );
      if (nativeBytes != null && nativeBytes.isNotEmpty) {
        return outPath;
      }
    }

    // Pure-Dart Isolate fallback (Android / Web / tests).
    final rawBytes = await FileStorageService.readBytes(originalPath);
    final processed = await runHeavyJob(
      () => processImageBytes(rawBytes, params),
    );
    await FileStorageService.writeBytes(outPath, processed);
    return outPath;
  }

  /// Fast parallel thumbnail strip generator (`~220px`) for the 5 filter chips.
  Future<Map<DocumentFilterType, Uint8List>> buildFilterStripPreviews({
    required String originalPath,
    required int rotationQuarterTurns,
  }) async {
    if (NativeImageBridge.isSupported && !originalPath.startsWith('mem://')) {
      final futures = DocumentFilterType.values.map((filter) async {
        final bytes = await NativeImageBridge.processImageNative(
          inputPath: originalPath,
          filterType: filter.name,
          brightness: 0.0,
          contrast: 1.0,
          sharpness: 0.25,
          rotationQuarterTurns: ((rotationQuarterTurns % 4) + 4) % 4,
          maxDimension: 220,
          jpegQuality: 74,
        );
        return MapEntry(filter, bytes);
      });
      final entries = await Future.wait(futures);
      final map = <DocumentFilterType, Uint8List>{};
      for (final e in entries) {
        if (e.value != null) map[e.key] = e.value!;
      }
      if (map.length == DocumentFilterType.values.length) {
        return map;
      }
    }

    final rawBytes = await FileStorageService.readBytes(originalPath);
    return runHeavyJob(() {
      final result = <DocumentFilterType, Uint8List>{};
      for (final filter in DocumentFilterType.values) {
        result[filter] = processImageBytes(
          rawBytes,
          ImageProcessParams(
            filterType: filter,
            rotationQuarterTurns: rotationQuarterTurns,
            maxDimension: 180,
            jpegQuality: 72,
          ),
        );
      }
      return result;
    });
  }

  static Uint8List processImageBytes(
    Uint8List rawBytes,
    ImageProcessParams params,
  ) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('ไม่สามารถถอดรหัสรูปภาพได้');
    }

    var working = img.bakeOrientation(decoded);

    final maxDim = params.maxDimension;
    if (maxDim != null && maxDim > 0) {
      final longest = math.max(working.width, working.height);
      if (longest > maxDim) {
        if (working.width >= working.height) {
          working = img.copyResize(
            working,
            width: maxDim,
            interpolation: img.Interpolation.linear,
          );
        } else {
          working = img.copyResize(
            working,
            height: maxDim,
            interpolation: img.Interpolation.linear,
          );
        }
      }
    }

    final turns = params.normalizedTurns;
    if (turns != 0) {
      working = img.copyRotate(working, angle: turns * 90);
    }

    switch (params.filterType) {
      case DocumentFilterType.original:
        break;
      case DocumentFilterType.magicColor:
        working = _applyMagicColor(working);
      case DocumentFilterType.lighten:
        working = _applyLighten(working);
      case DocumentFilterType.grayscale:
        working = _applyGrayscale(working);
      case DocumentFilterType.blackWhite:
        working = _applyAdaptiveThreshold(working);
    }

    final hasBrightness = params.brightness.abs() > 0.005;
    final hasContrast = (params.contrast - 1.0).abs() > 0.005;
    if (hasBrightness || hasContrast) {
      final brightnessFactor = (1.0 + params.brightness).clamp(0.4, 1.8);
      final contrastFactor = params.contrast.clamp(0.5, 2.2);
      working = img.adjustColor(
        working,
        brightness: brightnessFactor,
        contrast: contrastFactor,
      );
    }

    return Uint8List.fromList(
      img.encodeJpg(working, quality: params.jpegQuality.clamp(10, 100)),
    );
  }

  static img.Image _applyMagicColor(img.Image src) {
    return img.adjustColor(
      src,
      contrast: 1.32,
      brightness: 1.08,
      saturation: 1.24,
    );
  }

  static img.Image _applyLighten(img.Image src) {
    return img.adjustColor(
      src,
      brightness: 1.22,
      contrast: 1.06,
      gamma: 0.90,
    );
  }

  static img.Image _applyGrayscale(img.Image src) {
    final gray = img.grayscale(src);
    return img.adjustColor(
      gray,
      contrast: 1.30,
      brightness: 1.05,
    );
  }

  static img.Image _applyAdaptiveThreshold(img.Image src) {
    final width = src.width;
    final height = src.height;
    final output = img.Image(width: width, height: height);

    final stride = width + 1;
    final integral = Int64List(stride * (height + 1));
    final grayValues = Uint8List(width * height);

    for (var y = 0; y < height; y++) {
      var rowSum = 0;
      final rowOffset = y * width;
      final intRow = (y + 1) * stride;
      final prevIntRow = y * stride;
      for (var x = 0; x < width; x++) {
        final px = src.getPixel(x, y);
        final lum = ((px.r * 299 + px.g * 587 + px.b * 114) ~/ 1000)
            .clamp(0, 255);
        grayValues[rowOffset + x] = lum;
        rowSum += lum;
        integral[intRow + x + 1] = integral[prevIntRow + x + 1] + rowSum;
      }
    }

    final radius = math.max(8, math.min(width, height) ~/ 28);
    const double biasFactor = 0.87;

    for (var y = 0; y < height; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(height - 1, y + radius);
      final rowOffset = y * width;
      final intY0 = y0 * stride;
      final intY1 = (y1 + 1) * stride;

      for (var x = 0; x < width; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(width - 1, x + radius);

        final count = (x1 - x0 + 1) * (y1 - y0 + 1);
        final sum = integral[intY1 + x1 + 1] -
            integral[intY0 + x1 + 1] -
            integral[intY1 + x0] +
            integral[intY0 + x0];

        final localMean = sum / count;
        final lum = grayValues[rowOffset + x];
        final v = lum < localMean * biasFactor ? 18 : 255;
        output.setPixelRgb(x, y, v, v, v);
      }
    }

    return output;
  }
}
