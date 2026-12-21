import 'package:flutter/material.dart';

import '../../../core/services/image_filter_service.dart';
import '../../documents/domain/document_models.dart';
import '../../pdf_export/domain/pdf_export_options.dart';

enum TitlePatternPreset {
  vietnameseDateTime('Tài liệu dd-MM-yyyy HH:mm'),
  compactScan('Scan_yyyyMMdd_HHmm');

  const TitlePatternPreset(this.patternLabel);
  final String patternLabel;

  static TitlePatternPreset fromName(String? value) {
    for (final v in TitlePatternPreset.values) {
      if (v.name == value) return v;
    }
    return TitlePatternPreset.vietnameseDateTime;
  }
}

@immutable
final class AppSettings {
  const AppSettings({
    this.defaultPaperSize = PdfPaperSize.a4,
    this.defaultCompression = PdfCompressionPreset.balanced,
    this.defaultFilter = DocumentFilterType.original,
    this.themeMode = ThemeMode.system,
    this.sortOrder = DocumentSortOrder.newest,
    this.appLockEnabled = false,
    this.titlePattern = TitlePatternPreset.vietnameseDateTime,
  });

  final PdfPaperSize defaultPaperSize;
  final PdfCompressionPreset defaultCompression;
  final DocumentFilterType defaultFilter;
  final ThemeMode themeMode;
  final DocumentSortOrder sortOrder;
  final bool appLockEnabled;
  final TitlePatternPreset titlePattern;

  AppSettings copyWith({
    PdfPaperSize? defaultPaperSize,
    PdfCompressionPreset? defaultCompression,
    DocumentFilterType? defaultFilter,
    ThemeMode? themeMode,
    DocumentSortOrder? sortOrder,
    bool? appLockEnabled,
    TitlePatternPreset? titlePattern,
  }) {
    return AppSettings(
      defaultPaperSize: defaultPaperSize ?? this.defaultPaperSize,
      defaultCompression: defaultCompression ?? this.defaultCompression,
      defaultFilter: defaultFilter ?? this.defaultFilter,
      themeMode: themeMode ?? this.themeMode,
      sortOrder: sortOrder ?? this.sortOrder,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      titlePattern: titlePattern ?? this.titlePattern,
    );
  }
}
