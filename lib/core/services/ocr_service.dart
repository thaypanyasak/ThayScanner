import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../errors/app_result.dart';

/// Abstraction over offline document OCR (Apple Vision `VNRecognizeTextRequest` on iOS).
abstract interface class OcrService {
  Future<AppResult<String>> recognizeText(String imagePath);
}

class PlatformOcrService implements OcrService {
  const PlatformOcrService();

  static const MethodChannel _channel = MethodChannel('smart_scan/vision_ocr');

  @override
  Future<AppResult<String>> recognizeText(String imagePath) async {
    if (kIsWeb) {
      return const AppFailure(
        'การอ่านข้อความ (OCR) แบบออฟไลน์รองรับเฉพาะบน iPhone (Apple Vision)',
      );
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const AppFailure(
        'การอ่านข้อความ (OCR) แบบออฟไลน์รองรับเฉพาะบน iOS (Apple Vision)',
      );
    }

    try {
      final text = await _channel.invokeMethod<String>(
        'recognizeText',
        {'imagePath': imagePath},
      );
      final cleaned = (text ?? '').trim();
      if (cleaned.isEmpty) {
        return const AppFailure('ไม่พบข้อความที่ชัดเจนในหน้านี้');
      }
      return AppSuccess(cleaned);
    } on PlatformException catch (e) {
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'ไม่สามารถอ่านข้อความบนอุปกรณ์นี้ได้',
        e,
      );
    } on MissingPluginException {
      return const AppFailure(
        'โมดูล Apple Vision OCR ยังไม่พร้อมใช้งานบนแพลตฟอร์มนี้',
      );
    } catch (e) {
      return AppFailure('เกิดข้อผิดพลาดในการอ่านข้อความ: $e', e);
    }
  }
}
