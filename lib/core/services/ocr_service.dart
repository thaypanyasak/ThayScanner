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
        'Nhận diện chữ (OCR) offline chỉ hỗ trợ trực tiếp trên iPhone (Apple Vision).',
      );
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const AppFailure(
        'Nhận diện chữ (OCR) offline hiện chỉ hỗ trợ trên iOS (Apple Vision).',
      );
    }

    try {
      final text = await _channel.invokeMethod<String>(
        'recognizeText',
        {'imagePath': imagePath},
      );
      final cleaned = (text ?? '').trim();
      if (cleaned.isEmpty) {
        return const AppFailure('Không phát hiện văn bản rõ ràng trên trang này.');
      }
      return AppSuccess(cleaned);
    } on PlatformException catch (e) {
      return AppFailure(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'Không thể nhận diện chữ trên thiết bị này.',
        e,
      );
    } on MissingPluginException {
      return const AppFailure(
        'Module Apple Vision OCR chưa sẵn sàng trên nền tảng hiện tại.',
      );
    } catch (e) {
      return AppFailure('Lỗi nhận diện chữ: $e', e);
    }
  }
}
