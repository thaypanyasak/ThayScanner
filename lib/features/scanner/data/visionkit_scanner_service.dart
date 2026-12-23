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
              'SmartScan ยังไม่ได้รับสิทธิ์ใช้กล้อง กรุณาเปิดสิทธิ์กล้องในการตั้งค่าเพื่อสแกนเอกสาร',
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
              'กรุณาอนุญาตสิทธิ์กล้องในการตั้งค่าเพื่อสแกนเอกสาร',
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
          'อุปกรณ์นี้ไม่มีกล้องที่ใช้งานได้ (เช่น iOS Simulator) กรุณาทดสอบบน iPhone จริงหรือนำเข้ารูปภาพจากคลัง',
        );
      }
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'ไม่สามารถเปิดเครื่องสแกนเอกสารได้',
        e,
      );
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('permission')) {
        return const AppPermissionDenied(
          message:
              'SmartScan ต้องการสิทธิ์ใช้กล้องเพื่อสแกนเอกสาร กรุณาเปิดการตั้งค่าเพื่ออนุญาต',
          isCamera: true,
        );
      }
      return AppFailure('เกิดข้อผิดพลาดขณะสแกนเอกสาร: $e', e);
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
              'SmartScan ยังไม่ได้รับสิทธิ์เข้าถึงคลังรูปภาพ กรุณาเปิดสิทธิ์รูปภาพในการตั้งค่า',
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
              'กรุณาอนุญาตสิทธิ์เข้าถึงคลังรูปภาพในการตั้งค่าเพื่อนำเข้ารูปภาพ',
          isCamera: false,
        );
      }
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'ไม่สามารถเปิดคลังรูปภาพได้',
        e,
      );
    } catch (e) {
      return AppFailure('เกิดข้อผิดพลาดขณะนำเข้ารูปภาพ: $e', e);
    }
  }
}
