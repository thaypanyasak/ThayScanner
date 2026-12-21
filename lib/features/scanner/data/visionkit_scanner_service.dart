import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';
import '../domain/document_scanner_service.dart';

/// iOS VisionKit / Android ML Kit for camera scanning (`cunning_document_scanner`)
/// + true `PHPicker` / Gallery multi-image import (`image_picker`).
class VisionKitScannerService implements DocumentScannerService {
  const VisionKitScannerService();

  @override
  Future<AppResult<List<String>>> scanFromCamera({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) async {
    try {
      final status = await Permission.camera.status;
      if (status.isPermanentlyDenied || status.isRestricted) {
        return const AppPermissionDenied(
          message:
              'SmartScan chưa có quyền sử dụng Camera. Hãy bật quyền Camera trong phần Cài đặt để quét tài liệu.',
          isCamera: true,
        );
      }

      final pictures = await CunningDocumentScanner.getPictures(
        noOfPages: maxPages,
        isGalleryImportAllowed: false,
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
        return const AppPermissionDenied(
          message:
              'Vui lòng cấp quyền Camera trong Cài đặt để quét tài liệu.',
          isCamera: true,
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
        return const AppPermissionDenied(
          message:
              'SmartScan cần quyền truy cập Camera để quét tài liệu. Hãy mở Cài đặt để cấp quyền.',
          isCamera: true,
        );
      }
      return AppFailure('Đã xảy ra lỗi khi quét tài liệu: $e', e);
    }
  }

  /// True native gallery import using iOS `PHPicker` / Android Photo Picker.
  @override
  Future<AppResult<List<String>>> importFromGallery({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) async {
    try {
      final photoStatus = await Permission.photos.status;
      if (photoStatus.isPermanentlyDenied || photoStatus.isRestricted) {
        return const AppPermissionDenied(
          message:
              'SmartScan chưa có quyền truy cập Thư viện ảnh. Hãy bật quyền Ảnh trong phần Cài đặt.',
          isCamera: false,
        );
      }

      final picker = ImagePicker();
      final files = maxPages == 1
          ? await () async {
              final single = await picker.pickImage(
                source: ImageSource.gallery,
                imageQuality: 95,
              );
              return single == null ? <XFile>[] : <XFile>[single];
            }()
          : await picker.pickMultiImage(
              imageQuality: 95,
              limit: maxPages,
            );

      if (files.isEmpty) {
        return const AppCancelled();
      }
      return AppSuccess(files.map((f) => f.path).toList());
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('photo_access_denied') ||
          code.contains('permission') ||
          msg.contains('denied')) {
        return const AppPermissionDenied(
          message:
              'Vui lòng cấp quyền truy cập Thư viện ảnh trong Cài đặt để nhập ảnh.',
          isCamera: false,
        );
      }
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'Không thể mở Thư viện ảnh.',
        e,
      );
    } catch (e) {
      return AppFailure('Đã xảy ra lỗi khi nhập ảnh từ thư viện: $e', e);
    }
  }
}
