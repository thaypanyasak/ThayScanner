import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Abstraction calling native Swift Core Image (Metal GPU) & UIGraphicsPDFRenderer
/// on iOS (`com.smartscan/native_image`), with graceful null/false fallback on
/// Android, Web, and unit tests.
final class NativeImageBridge {
  NativeImageBridge._();

  static const MethodChannel _channel =
      MethodChannel('com.smartscan/native_image');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Returns hardware-encoded JPEG bytes processed on Metal GPU, or `null` to
  /// fall back to the pure-Dart Isolate engine.
  static Future<Uint8List?> processImageNative({
    required String inputPath,
    String? outputPath,
    required String filterType,
    required double brightness,
    required double contrast,
    double sharpness = 0.25,
    required int rotationQuarterTurns,
    required int maxDimension,
    required int jpegQuality,
  }) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('processImage', {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'filterType': filterType,
        'brightness': brightness,
        'contrast': contrast,
        'sharpness': sharpness,
        'rotationQuarterTurns': rotationQuarterTurns,
        'maxDimension': maxDimension,
        'jpegQuality': (jpegQuality / 100.0).clamp(0.2, 1.0),
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Exports multi-page PDF natively using parallel `UIGraphicsPDFRenderer` +
  /// Core Text Thai watermark/page numbers. Returns `(filePath, byteLength)` or `null`.
  static Future<({String filePath, int byteLength})?> exportPdfNative({
    required List<Map<String, dynamic>> pages,
    required String outputPath,
    required String paperSize,
    required int maxDimension,
    required int jpegQuality,
    required bool addMargin,
    required bool showPageNumbers,
    required bool autoOrientation,
    String? watermarkText,
    required double watermarkOpacity,
    required double watermarkFontSize,
  }) async {
    if (!isSupported) return null;
    try {
      final res = await _channel.invokeMethod<Map<Object?, Object?>>(
        'exportPdfNative',
        {
          'pages': pages,
          'outputPath': outputPath,
          'paperSize': paperSize,
          'maxDimension': maxDimension,
          'jpegQuality': (jpegQuality / 100.0).clamp(0.2, 1.0),
          'addMargin': addMargin,
          'showPageNumbers': showPageNumbers,
          'autoOrientation': autoOrientation,
          'watermarkText': watermarkText,
          'watermarkOpacity': watermarkOpacity,
          'watermarkFontSize': watermarkFontSize,
        },
      );
      if (res == null) return null;
      final path = res['filePath'] as String?;
      final length = (res['byteLength'] as num?)?.toInt();
      if (path == null || length == null) return null;
      return (filePath: path, byteLength: length);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
