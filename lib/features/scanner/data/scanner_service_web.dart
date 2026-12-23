import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';
import 'package:web/web.dart' as web;

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/virtual_file_store.dart';
import '../domain/document_scanner_service.dart';

/// Web preview scanner backed by the browser file picker (`<input type="file">`).
/// Lets users pick real images from their computer to preview filters & PDF export.
class VisionKitScannerService implements DocumentScannerService {
  const VisionKitScannerService();

  static const _uuid = Uuid();

  @override
  Future<AppResult<List<String>>> scanFromCamera({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) {
    return _pickImages(maxPages: maxPages);
  }

  @override
  Future<AppResult<List<String>>> importFromGallery({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  }) {
    return _pickImages(maxPages: maxPages);
  }

  Future<AppResult<List<String>>> _pickImages({required int maxPages}) async {
    final completer = Completer<AppResult<List<String>>>();
    final input = web.document.createElement('input') as web.HTMLInputElement
      ..type = 'file'
      ..accept = 'image/*'
      ..multiple = true;

    input.onChange.listen((_) async {
      final files = input.files;
      if (files == null || files.length == 0) {
        if (!completer.isCompleted) completer.complete(const AppCancelled());
        return;
      }

      try {
        final paths = <String>[];
        final limit = files.length < maxPages ? files.length : maxPages;
        for (var i = 0; i < limit; i++) {
          final file = files.item(i);
          if (file == null) continue;
          final arrayBuffer = await file.arrayBuffer().toDart;
          final bytes = Uint8List.view(arrayBuffer.toDart);
          final virtualPath = 'mem://picked/${_uuid.v4()}.jpg';
          VirtualFileStore.put(virtualPath, bytes);
          paths.add(virtualPath);
        }

        if (!completer.isCompleted) {
          completer.complete(
            paths.isEmpty ? const AppCancelled() : AppSuccess(paths),
          );
        }
      } catch (e) {
        if (!completer.isCompleted) {
          completer.complete(AppFailure('ไม่สามารถอ่านรูปภาพที่เลือกได้: $e', e));
        }
      }
    });

    input.click();
    return completer.future;
  }
}
