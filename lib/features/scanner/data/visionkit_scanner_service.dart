import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';
import '../domain/document_scanner_service.dart';

/// iOS VisionKit / Android ML Kit implementation powered by `cunning_document_scanner`.
class VisionKitScannerService implements DocumentScannerService {
  const VisionKitScannerService();

  @override
  Future<AppResult<List<String>>> scanFromCamera({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) {
    return _runScan(isGalleryImport: false, maxPages: maxPages);
  }

  @override
  Future<AppResult<List<String>>> importFromGallery({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) {
    return _runScan(isGalleryImport: true, maxPages: maxPages);
  }

  Future<AppResult<List<String>>> _runScan({
    required bool isGalleryImport,
    required int maxPages,
  }) async {
    try {
      // Check camera permission proactively for clear Vietnamese UX.
      final status = await Permission.camera.status;
      if (status.isPermanentlyDenied || status.isRestricted) {
        return const AppPermissionDenied(
          message:
              'SmartScan chưa có quyền sử dụng Camera. Hãy bật quyền Camera trong phần Cài đặt để quét tài liệu.',
          isCamera: true,
        );
      }

      if (isGalleryImport) {
        final photoStatus = await Permission.photos.status;
        if (photoStatus.isPermanentlyDenied || photoStatus.isRestricted) {
          return const AppPermissionDenied(
            message:
                'SmartScan chưa có quyền truy cập Thư viện ảnh. Hãy bật quyền Ảnh trong phần Cài đặt.',
            isCamera: false,
          );
        }
      }

      final pictures = await CunningDocumentScanner.getPictures(
        noOfPages: maxPages,
        isGalleryImportAllowed: isGalleryImport,
        iosScannerOptions: const IosScannerOptions(
          imageFormat: IosImageFormat.jpg,
          jpgCompressionQuality: 0.92,
        ),
      );

      if (pictures == null || pictures.isEmpty) {
        return const AppCancelled();
      }
      return AppSuccess(pictures);
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('permission') ||
          code.contains('denied') ||
          msg.contains('permission') ||
          msg.contains('denied')) {
        return AppPermissionDenied(
          message: isGalleryImport
              ? 'Vui lòng cấp quyền truy cập Thư viện ảnh trong Cài đặt để nhập ảnh.'
              : 'Vui lòng cấp quyền Camera trong Cài đặt để quét tài liệu.',
          isCamera: !isGalleryImport,
        );
      }
      if (code.contains('cancel') || msg.contains('cancel')) {
        return const AppCancelled();
      }
      if (msg.contains('unavailable') ||
          msg.contains('camera') ||
          msg.contains('simulator')) {
        return const AppFailure(
          'Thiết bị hiện tại không có Camera khả dụng (ví dụ: iOS Simulator). Bạn có thể thử trên iPhone thật hoặc nhập ảnh từ thư viện.',
        );
      }
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'Không thể khởi động trình quét tài liệu.',
        e,
      );
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('permission')) {
        return AppPermissionDenied(
          message: isGalleryImport
              ? 'SmartScan cần quyền truy cập Camera và Thư viện ảnh để nhập tài liệu.'
              : 'SmartScan cần quyền truy cập Camera để quét tài liệu. Hãy mở Cài đặt để cấp quyền.',
          isCamera: !isGalleryImport,
        );
      }
      return AppFailure('Đã xảy ra lỗi khi quét tài liệu: $e', e);
    }
  }
}
