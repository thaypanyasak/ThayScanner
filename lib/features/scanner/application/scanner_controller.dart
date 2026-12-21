import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/utils/date_formatter.dart';
import '../../documents/domain/document_models.dart';
import '../../settings/application/settings_controller.dart';
import '../data/platform_scanner_service.dart';
import '../domain/document_scanner_service.dart';

final documentScannerServiceProvider = Provider<DocumentScannerService>((ref) {
  return const VisionKitScannerService();
});

@immutable
final class ScannerState {
  const ScannerState({
    this.isBusy = false,
    this.statusMessage = '',
    this.progress,
  });

  final bool isBusy;
  final String statusMessage;
  final double? progress;

  static const idle = ScannerState();
}

final scannerControllerProvider =
    NotifierProvider<ScannerController, ScannerState>(ScannerController.new);

class ScannerController extends Notifier<ScannerState> {
  static const _uuid = Uuid();
  bool _disposed = false;

  @override
  ScannerState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return ScannerState.idle;
  }

  /// Launches VisionKit scanner (or gallery import), copies originals safely,
  /// creates thumbnails in Isolate, and saves to Drift inside a transaction.
  /// Returns `AppSuccess<String>(documentId)` on completion.
  Future<AppResult<String>> captureAndSave({
    required bool fromGallery,
    String? targetDocumentId,
    String? folderId,
  }) async {
    if (state.isBusy) return const AppCancelled();

    state = const ScannerState(
      isBusy: true,
      statusMessage: 'Đang mở trình quét...',
    );

    try {
      final scanner = ref.read(documentScannerServiceProvider);
      final scanResult = fromGallery
          ? await scanner.importFromGallery()
          : await scanner.scanFromCamera();

      if (_disposed) return const AppCancelled();

      final List<String> imagePaths;
      switch (scanResult) {
        case AppSuccess<List<String>>(:final value):
          if (value.isEmpty) {
            state = ScannerState.idle;
            return const AppCancelled();
          }
          imagePaths = value;
        case AppCancelled<List<String>>():
          state = ScannerState.idle;
          return const AppCancelled();
        case AppPermissionDenied<List<String>>(:final message, :final isCamera):
          state = ScannerState.idle;
          return AppPermissionDenied(message: message, isCamera: isCamera);
        case AppFailure<List<String>>(:final message, :final cause):
          state = ScannerState.idle;
          return AppFailure(message, cause);
      }

      final storage = ref.read(fileStorageServiceProvider);
      final repo = ref.read(documentRepositoryProvider);
      final defaultFilter = ref.read(settingsControllerProvider).defaultFilter;
      final documentId = targetDocumentId ?? _uuid.v4();
      final newPages = <NewPageInput>[];

      for (var i = 0; i < imagePaths.length; i++) {
        if (_disposed) return const AppCancelled();
        state = ScannerState(
          isBusy: true,
          statusMessage: 'Đang lưu trang ${i + 1} / ${imagePaths.length}...',
          progress: (i + 0.5) / imagePaths.length,
        );

        final pageId = _uuid.v4();
        final originalPath = await storage.copyOriginalImage(
          documentId: documentId,
          pageId: pageId,
          sourcePath: imagePaths[i],
        );
        final thumbPath = await storage.createThumbnail(
          documentId: documentId,
          pageId: pageId,
          originalPath: originalPath,
        );

        newPages.add(
          NewPageInput(
            id: pageId,
            originalImagePath: originalPath,
            thumbnailPath: thumbPath,
            filterType: defaultFilter,
          ),
        );
      }

      if (_disposed) return const AppCancelled();
      state = const ScannerState(
        isBusy: true,
        statusMessage: 'Đang lưu tài liệu...',
        progress: 1.0,
      );

      if (targetDocumentId == null) {
        await repo.createDocumentWithPages(
          documentId: documentId,
          title: DateFormatter.defaultDocumentTitle(),
          pages: newPages,
          folderId: folderId,
        );
      } else {
        await repo.appendPages(
          documentId: documentId,
          newPages: newPages,
        );
      }

      if (!_disposed) {
        state = ScannerState.idle;
      }
      return AppSuccess(documentId);
    } catch (e) {
      if (!_disposed) {
        state = ScannerState.idle;
      }
      return AppFailure('Không thể lưu ảnh đã quét: $e', e);
    }
  }
}
