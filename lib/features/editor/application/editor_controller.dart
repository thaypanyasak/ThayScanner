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

  Future<void> rotatePage90(DocumentPageItem page) async {
    final nextTurns = (page.rotationQuarterTurns + 1) % 4;
    await ref.read(documentRepositoryProvider).updatePageRotation(
          documentId: page.documentId,
          pageId: page.id,
          rotationQuarterTurns: nextTurns,
        );
  }

  Future<void> rotateMultiplePages90(List<DocumentPageItem> pages) async {
    final repo = ref.read(documentRepositoryProvider);
    for (final page in pages) {
      await repo.updatePageRotation(
        documentId: page.documentId,
        pageId: page.id,
        rotationQuarterTurns: (page.rotationQuarterTurns + 1) % 4,
      );
    }
  }

  Future<String?> applyFilterToPage({
    required DocumentPageItem page,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
  }) async {
    final storage = ref.read(fileStorageServiceProvider);
    final filterService = ref.read(imageFilterServiceProvider);
    final repo = ref.read(documentRepositoryProvider);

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
        params: ImageProcessParams(
          filterType: filterType,
          brightness: brightness,
          contrast: contrast,
          rotationQuarterTurns: page.rotationQuarterTurns,
          maxDimension: AppConstants.previewMaxDimension,
          jpegQuality: AppConstants.previewJpegQuality,
        ),
      );
    }

    await repo.updatePageFilter(
      documentId: page.documentId,
      pageId: page.id,
      filterType: filterType,
      brightness: brightness,
      contrast: contrast,
      processedImagePath: processedPath,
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
      if (!_disposed) {
        state = EditorBusyState.idle;
      }
    }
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
