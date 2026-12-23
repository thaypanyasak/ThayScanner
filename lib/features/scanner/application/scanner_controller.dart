import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/services/perspective_crop_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../documents/domain/document_models.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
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

  /// Launches VisionKit scanner (or true PHPicker gallery import), copies originals
  /// safely, stores `preCropImagePath` for gallery imports, cleans temporary plugin
  /// files, builds synced thumbnails in Isolate, and saves to DB in a transaction.
  Future<AppResult<String>> captureAndSave({
    required bool fromGallery,
    String? targetDocumentId,
    String? folderId,
    int? maxPages,
  }) async {
    if (state.isBusy) return const AppCancelled();

    state = ScannerState(
      isBusy: true,
      statusMessage:
          fromGallery ? 'กำลังเปิดคลังรูปภาพ...' : 'กำลังเปิดกล้องสแกน...',
    );

    try {
      final scanner = ref.read(documentScannerServiceProvider);
      final scanResult = fromGallery
          ? await scanner.importFromGallery(maxPages: maxPages ?? 50)
          : await scanner.scanFromCamera(maxPages: maxPages ?? 50);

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
      final settings = ref.read(settingsControllerProvider);
      final documentId = targetDocumentId ?? _uuid.v4();
      final newPages = <NewPageInput>[];

      for (var i = 0; i < imagePaths.length; i++) {
        if (_disposed) return const AppCancelled();
        state = ScannerState(
          isBusy: true,
          statusMessage: 'กำลังบันทึกหน้า ${i + 1} / ${imagePaths.length}...',
          progress: (i + 0.5) / imagePaths.length,
        );

        final pageId = _uuid.v4();
        final originalPath = await storage.copyOriginalImage(
          documentId: documentId,
          pageId: pageId,
          sourcePath: imagePaths[i],
        );

        // Save immutable raw pre-crop copy so user can re-crop anytime.
        final preCropPath = await storage.savePreCropCopy(
          documentId: documentId,
          pageId: pageId,
          sourcePath: originalPath,
        );

        final thumbPath = await storage.createThumbnail(
          documentId: documentId,
          pageId: pageId,
          originalPath: originalPath,
          params: ImageProcessParams(filterType: settings.defaultFilter),
        );

        // Safely clean exact plugin temp file from Documents/ root after copy.
        if (!fromGallery) {
          await storage.deletePluginTempFileIfSafe(imagePaths[i]);
        }

        newPages.add(
          NewPageInput(
            id: pageId,
            originalImagePath: originalPath,
            preCropImagePath: preCropPath,
            thumbnailPath: thumbPath,
            filterType: settings.defaultFilter,
          ),
        );
      }

      if (_disposed) return const AppCancelled();
      state = const ScannerState(
        isBusy: true,
        statusMessage: 'กำลังบันทึกเอกสาร...',
        progress: 1.0,
      );

      if (targetDocumentId == null) {
        final compact =
            settings.titlePattern == TitlePatternPreset.compactScan;
        await repo.createDocumentWithPages(
          documentId: documentId,
          title: DateFormatter.defaultDocumentTitle(DateTime.now(), compact),
          pages: newPages,
          folderId: folderId,
        );
      } else {
        await repo.appendPages(
          documentId: documentId,
          newPages: newPages,
        );
      }

      if (!_disposed) state = ScannerState.idle;
      return AppSuccess(documentId);
    } catch (e) {
      if (!_disposed) state = ScannerState.idle;
      return AppFailure('ไม่สามารถบันทึกรูปภาพที่สแกนได้: $e', e);
    }
  }

  /// Combines front & back ID card images into a single A4 page document.
  Future<AppResult<String>> createIdCardDocument({
    required Uint8List frontBytes,
    required Uint8List backBytes,
    String? folderId,
    String? targetDocumentId,
  }) async {
    if (state.isBusy) return const AppCancelled();
    state = const ScannerState(
      isBusy: true,
      statusMessage: 'กำลังรวมบัตรประชาชนหน้า–หลังลงกระดาษ A4...',
    );

    try {
      final combinedBytes = await PerspectiveCropService.combineIdCardAsync(
        frontBytes: frontBytes,
        backBytes: backBytes,
      );
      if (_disposed) return const AppCancelled();

      final storage = ref.read(fileStorageServiceProvider);
      final repo = ref.read(documentRepositoryProvider);
      final documentId = targetDocumentId ?? _uuid.v4();
      final pageId = _uuid.v4();

      final originalPath = await storage.saveOriginalBytes(
        documentId: documentId,
        pageId: pageId,
        bytes: combinedBytes,
      );
      final thumbPath = await storage.createThumbnail(
        documentId: documentId,
        pageId: pageId,
        originalPath: originalPath,
      );

      final pageInput = NewPageInput(
        id: pageId,
        originalImagePath: originalPath,
        thumbnailPath: thumbPath,
      );

      if (targetDocumentId == null) {
        await repo.createDocumentWithPages(
          documentId: documentId,
          title: 'CCCD_${DateFormatter.defaultDocumentTitle(DateTime.now(), true)}',
          pages: [pageInput],
          folderId: folderId,
        );
      } else {
        await repo.appendPages(
          documentId: documentId,
          newPages: [pageInput],
        );
      }

      if (!_disposed) state = ScannerState.idle;
      return AppSuccess(documentId);
    } catch (e) {
      if (!_disposed) state = ScannerState.idle;
      return AppFailure('ไม่สามารถรวมรูปบัตรประชาชนได้: $e', e);
    }
  }
}
