import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/image_filter_service.dart';
import '../../documents/domain/document_models.dart';

@immutable
final class EditorBusyState {
  const EditorBusyState({
    this.isBusy = false,
    this.message = '',
    this.progress,
  });

  final bool isBusy;
  final String message;
  final double? progress;

  static const idle = EditorBusyState();
}

final editorControllerProvider =
    NotifierProvider<EditorController, EditorBusyState>(EditorController.new);

class EditorController extends Notifier<EditorBusyState> {
  bool _disposed = false;

  @override
  EditorBusyState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return EditorBusyState.idle;
  }

  Future<void> reorderPages({
    required String documentId,
    required List<DocumentPageItem> currentPages,
    required int oldIndex,
    required int newIndex,
  }) async {
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= currentPages.length ||
        newIndex >= currentPages.length) {
      return;
    }

    final mutable = [...currentPages];
    final moved = mutable.removeAt(oldIndex);
    mutable.insert(newIndex, moved);
    await ref.read(documentRepositoryProvider).reorderPages(
          documentId,
          mutable.map((p) => p.id).toList(),
        );
  }

  /// Rotates +90° non-destructively and regenerates synced thumbnail from original.
  Future<void> rotatePage90(DocumentPageItem page) async {
    final nextTurns = (page.rotationQuarterTurns + 1) % 4;
    final storage = ref.read(fileStorageServiceProvider);
    final newThumb = await storage.createThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      originalPath: page.originalImagePath,
      params: ImageProcessParams(
        filterType: page.filterType,
        brightness: page.brightness,
        contrast: page.contrast,
        rotationQuarterTurns: nextTurns,
      ),
    );
    await ref.read(documentRepositoryProvider).updatePageRotation(
          documentId: page.documentId,
          pageId: page.id,
          rotationQuarterTurns: nextTurns,
          thumbnailPath: newThumb,
        );
  }

  Future<void> rotateMultiplePages90(List<DocumentPageItem> pages) async {
    for (final page in pages) {
      await rotatePage90(page);
    }
  }

  /// Applies filter/brightness/contrast, caches preview in `processed/`,
  /// and regenerates synced thumbnail from `originalImagePath` in Isolate.
  Future<String?> applyFilterToPage({
    required DocumentPageItem page,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
  }) async {
    final storage = ref.read(fileStorageServiceProvider);
    final filterService = ref.read(imageFilterServiceProvider);
    final repo = ref.read(documentRepositoryProvider);

    final params = ImageProcessParams(
      filterType: filterType,
      brightness: brightness,
      contrast: contrast,
      rotationQuarterTurns: page.rotationQuarterTurns,
      maxDimension: AppConstants.previewMaxDimension,
      jpegQuality: AppConstants.previewJpegQuality,
    );

    String? processedPath;
    final isOriginalDefault = filterType == DocumentFilterType.original &&
        brightness.abs() <= 0.005 &&
        (contrast - 1.0).abs() <= 0.005 &&
        page.rotationQuarterTurns == 0;

    if (!isOriginalDefault) {
      final processedDir = await storage.processedDir(page.documentId);
      processedPath = await filterService.renderToCache(
        pageId: page.id,
        originalPath: page.originalImagePath,
        outputDir: processedDir,
        params: params,
      );
    }

    final newThumb = await storage.createThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      originalPath: page.originalImagePath,
      params: params,
    );

    await repo.updatePageFilter(
      documentId: page.documentId,
      pageId: page.id,
      filterType: filterType,
      brightness: brightness,
      contrast: contrast,
      processedImagePath: processedPath,
      thumbnailPath: newThumb,
    );

    return processedPath;
  }

  Future<void> applyFilterToAllPages({
    required List<DocumentPageItem> pages,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
  }) async {
    if (pages.isEmpty) return;
    state = const EditorBusyState(
      isBusy: true,
      message: 'Đang áp dụng bộ lọc...',
      progress: 0,
    );

    try {
      for (var i = 0; i < pages.length; i++) {
        if (_disposed) return;
        state = EditorBusyState(
          isBusy: true,
          message: 'Đang xử lý trang ${i + 1} / ${pages.length}...',
          progress: i / pages.length,
        );
        await applyFilterToPage(
          page: pages[i],
          filterType: filterType,
          brightness: brightness,
          contrast: contrast,
        );
      }
    } finally {
      if (!_disposed) state = EditorBusyState.idle;
    }
  }

  /// Saves a manually warped image derived from `preCropImagePath`, keeping
  /// the raw pre-crop file intact so user can re-crop again later.
  Future<void> saveCroppedPageBytes({
    required DocumentPageItem page,
    required Uint8List croppedBytes,
  }) async {
    final storage = ref.read(fileStorageServiceProvider);
    final repo = ref.read(documentRepositoryProvider);
    final origPath = await storage.saveOriginalBytes(
      documentId: page.documentId,
      pageId: page.id,
      bytes: croppedBytes,
    );
    final newThumb = await storage.createThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      originalPath: origPath,
      params: page.toProcessParams(),
    );
    await repo.updatePageImage(
      documentId: page.documentId,
      pageId: page.id,
      originalImagePath: origPath,
      thumbnailPath: newThumb,
      preCropImagePath: page.preCropImagePath,
      processedImagePath: null,
    );
  }

  /// Replaces a single page's image while preserving its exact `orderIndex`.
  Future<void> replacePageFromPath({
    required DocumentPageItem page,
    required String newSourcePath,
    required bool cleanIfPluginTemp,
  }) async {
    final storage = ref.read(fileStorageServiceProvider);
    final repo = ref.read(documentRepositoryProvider);
    final origPath = await storage.copyOriginalImage(
      documentId: page.documentId,
      pageId: page.id,
      sourcePath: newSourcePath,
    );
    final preCropPath = await storage.savePreCropCopy(
      documentId: page.documentId,
      pageId: page.id,
      sourcePath: origPath,
    );
    final newThumb = await storage.createThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      originalPath: origPath,
      params: page.toProcessParams(),
    );
    if (cleanIfPluginTemp) {
      await storage.deletePluginTempFileIfSafe(newSourcePath);
    }
    await repo.updatePageImage(
      documentId: page.documentId,
      pageId: page.id,
      originalImagePath: origPath,
      preCropImagePath: preCropPath,
      thumbnailPath: newThumb,
      processedImagePath: null,
    );
  }

  Future<void> deletePage({
    required String documentId,
    required String pageId,
  }) async {
    await ref.read(documentRepositoryProvider).deletePage(
          documentId: documentId,
          pageId: pageId,
        );
  }

  Future<void> deleteMultiplePages({
    required String documentId,
    required List<String> pageIds,
  }) async {
    final repo = ref.read(documentRepositoryProvider);
    for (final id in pageIds) {
      await repo.deletePage(documentId: documentId, pageId: id);
    }
  }
}
