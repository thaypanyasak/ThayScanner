import 'package:flutter/foundation.dart';

enum PdfPaperSize {
  a4,
  letter,
  auto;

  String get displayName => switch (this) {
        PdfPaperSize.a4 => 'A4',
        PdfPaperSize.letter => 'Letter',
        PdfPaperSize.auto => 'อัตโนมัติ',
      };

  static PdfPaperSize fromName(String? value) {
    for (final v in PdfPaperSize.values) {
      if (v.name == value) return v;
    }
    return PdfPaperSize.a4;
  }
}

enum PdfCompressionPreset {
  compact(maxDimension: 1200, jpegQuality: 62, label: 'เล็ก'),
  balanced(maxDimension: 1800, jpegQuality: 78, label: 'กลาง'),
  high(maxDimension: 2480, jpegQuality: 90, label: 'สูง');

  const PdfCompressionPreset({
    required this.maxDimension,
    required this.jpegQuality,
    required this.label,
  });

  final int maxDimension;
  final int jpegQuality;
  final String label;

  String get subtitle => switch (this) {
        PdfCompressionPreset.compact => 'เล็ก (อีเมล ≤1200px)',
        PdfCompressionPreset.balanced => 'กลาง (แนะนำ ≤1800px)',
        PdfCompressionPreset.high => 'สูง (สำหรับพิมพ์ ≤2480px)',
      };

  static PdfCompressionPreset fromName(String? value) {
    for (final v in PdfCompressionPreset.values) {
      if (v.name == value) return v;
    }
    return PdfCompressionPreset.balanced;
  }
}

@immutable
final class PdfExportOptions {
  const PdfExportOptions({
    required this.fileName,
    this.paperSize = PdfPaperSize.a4,
    this.compression = PdfCompressionPreset.balanced,
    this.addMargin = true,
    this.showPageNumbers = false,
    this.autoOrientation = true,
    this.watermarkEnabled = false,
    this.watermarkText = 'สำเนา',
    this.watermarkOpacity = 0.22,
    this.watermarkFontSize = 48.0,
  });

  final String fileName;
  final PdfPaperSize paperSize;
  final PdfCompressionPreset compression;
  final bool addMargin;
  final bool showPageNumbers;
  final bool autoOrientation;
  final bool watermarkEnabled;
  final String watermarkText;
  final double watermarkOpacity;
  final double watermarkFontSize;

  static const List<String> watermarkPresets = [
    'สำเนา',
    'ใช้เพื่อตรวจสอบเท่านั้น',
    'ความลับ',
  ];

  int estimateBytesForPages(int pageCount) {
    if (pageCount <= 0) return 0;
    final perPageKb = switch (compression) {
      PdfCompressionPreset.compact => 140,
      PdfCompressionPreset.balanced => 310,
      PdfCompressionPreset.high => 680,
    };
    return pageCount * perPageKb * 1024;
  }
}

@immutable
final class PdfExportResult {
  const PdfExportResult({
    required this.filePath,
    required this.byteLength,
    required this.pageCount,
  });

  final String filePath;
  final int byteLength;
  final int pageCount;
}
