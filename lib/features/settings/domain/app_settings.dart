import 'package:flutter/material.dart';

import '../../../core/services/image_filter_service.dart';
import '../../pdf_export/domain/pdf_export_options.dart';

@immutable
final class AppSettings {
  const AppSettings({
    this.defaultPaperSize = PdfPaperSize.a4,
    this.defaultCompression = PdfCompressionPreset.balanced,
    this.defaultFilter = DocumentFilterType.original,
    this.themeMode = ThemeMode.system,
  });

  final PdfPaperSize defaultPaperSize;
  final PdfCompressionPreset defaultCompression;
  final DocumentFilterType defaultFilter;
  final ThemeMode themeMode;

  AppSettings copyWith({
    PdfPaperSize? defaultPaperSize,
    PdfCompressionPreset? defaultCompression,
    DocumentFilterType? defaultFilter,
    ThemeMode? themeMode,
  }) {
    return AppSettings(
      defaultPaperSize: defaultPaperSize ?? this.defaultPaperSize,
      defaultCompression: defaultCompression ?? this.defaultCompression,
      defaultFilter: defaultFilter ?? this.defaultFilter,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}
