import 'package:flutter/foundation.dart';

import '../../../core/services/image_filter_service.dart';
import '../../editor/domain/page_overlay.dart';

enum DocumentSortOrder {
  newest,
  oldest,
  titleAsc,
  pageCountDesc;

  String get displayName => switch (this) {
        DocumentSortOrder.newest => 'ล่าสุด',
        DocumentSortOrder.oldest => 'เก่าสุด',
        DocumentSortOrder.titleAsc => 'ชื่อ ก–ฮ / A–Z',
        DocumentSortOrder.pageCountDesc => 'หน้ามากที่สุด',
      };

  static DocumentSortOrder fromName(String? value) {
    for (final v in DocumentSortOrder.values) {
      if (v.name == value) return v;
    }
    return DocumentSortOrder.newest;
  }
}

@immutable
final class FolderItem {
  const FolderItem({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String colorHex;
  final DateTime createdAt;
}

@immutable
final class DocumentSummary {
  const DocumentSummary({
    required this.id,
    required this.title,
    required this.folderId,
    required this.createdAt,
    required this.updatedAt,
    required this.coverThumbnailPath,
    required this.lastExportedPdfPath,
    required this.pageCount,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? folderId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? coverThumbnailPath;
  final String? lastExportedPdfPath;
  final int pageCount;
  final DateTime? deletedAt;

  bool get isTrashed => deletedAt != null;
}

@immutable
final class DocumentPageItem {
  const DocumentPageItem({
    required this.id,
    required this.documentId,
    required this.orderIndex,
    required this.originalImagePath,
    required this.processedImagePath,
    required this.thumbnailPath,
    required this.filterType,
    required this.brightness,
    required this.contrast,
    required this.rotationQuarterTurns,
    required this.createdAt,
    this.preCropImagePath,
    this.overlaysJson,
    this.ocrText,
  });

  final String id;
  final String documentId;
  final int orderIndex;
  final String originalImagePath;
  final String? preCropImagePath;
  final String? processedImagePath;
  final String thumbnailPath;
  final DocumentFilterType filterType;
  final double brightness;
  final double contrast;
  final int rotationQuarterTurns;
  final String? overlaysJson;
  final String? ocrText;
  final DateTime createdAt;

  List<PageOverlay> get overlays => PageOverlay.decodeList(overlaysJson);

  ImageProcessParams toProcessParams({
    int? maxDimension,
    int jpegQuality = 88,
  }) {
    return ImageProcessParams(
      filterType: filterType,
      brightness: brightness,
      contrast: contrast,
      rotationQuarterTurns: rotationQuarterTurns,
      maxDimension: maxDimension,
      jpegQuality: jpegQuality,
    );
  }
}

/// Input payload when adding newly scanned/imported pages.
@immutable
final class NewPageInput {
  const NewPageInput({
    required this.id,
    required this.originalImagePath,
    required this.thumbnailPath,
    this.preCropImagePath,
    this.filterType = DocumentFilterType.original,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.rotationQuarterTurns = 0,
    this.overlaysJson,
    this.ocrText,
  });

  final String id;
  final String originalImagePath;
  final String? preCropImagePath;
  final String thumbnailPath;
  final DocumentFilterType filterType;
  final double brightness;
  final double contrast;
  final int rotationQuarterTurns;
  final String? overlaysJson;
  final String? ocrText;
}
