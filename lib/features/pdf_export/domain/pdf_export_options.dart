import 'package:flutter/foundation.dart';

enum PdfPaperSize {
  a4,
  letter,
  auto;

  String get displayName => switch (this) {
        PdfPaperSize.a4 => 'A4',
        PdfPaperSize.letter => 'Letter',
        PdfPaperSize.auto => 'Tự động',
      };

  static PdfPaperSize fromName(String? value) {
    for (final v in PdfPaperSize.values) {
      if (v.name == value) return v;
    }
    return PdfPaperSize.a4;
  }
}

enum PdfCompressionPreset {
  compact(maxDimension: 1200, jpegQuality: 60, label: 'Nhỏ'),
  balanced(maxDimension: 1800, jpegQuality: 78, label: 'Vừa'),
  high(maxDimension: 2480, jpegQuality: 90, label: 'Cao');

  const PdfCompressionPreset({
    required this.maxDimension,
    required this.jpegQuality,
    required this.label,
  });

  final int maxDimension;
  final int jpegQuality;
  final String label;

  String get subtitle => switch (this) {
        PdfCompressionPreset.compact => 'Dễ gửi email (≤1200px)',
        PdfCompressionPreset.balanced => 'Cân bằng nét & nhẹ (≤1800px)',
        PdfCompressionPreset.high => 'In ấn sắc nét (≤2480px)',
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
  });

  final String fileName;
  final PdfPaperSize paperSize;
  final PdfCompressionPreset compression;
  final bool addMargin;
  final bool showPageNumbers;
  final bool autoOrientation;

  PdfExportOptions copyWith({
    String? fileName,
    PdfPaperSize? paperSize,
    PdfCompressionPreset? compression,
    bool? addMargin,
    bool? showPageNumbers,
    bool? autoOrientation,
  }) {
    return PdfExportOptions(
      fileName: fileName ?? this.fileName,
      paperSize: paperSize ?? this.paperSize,
      compression: compression ?? this.compression,
      addMargin: addMargin ?? this.addMargin,
      showPageNumbers: showPageNumbers ?? this.showPageNumbers,
      autoOrientation: autoOrientation ?? this.autoOrientation,
    );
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
