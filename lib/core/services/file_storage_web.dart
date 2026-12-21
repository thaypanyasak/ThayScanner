import 'dart:typed_data';

import '../constants/app_constants.dart';
import 'image_filter_service.dart';
import 'virtual_file_store.dart';

/// Web in-memory storage matching `FileStorageService` API for Chrome previews.
class FileStorageService {
  FileStorageService();

  Future<String> subDirectoryPath(String documentId, String subFolder) async =>
      'mem://$documentId/$subFolder';

  Future<String> originalsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.originalsDir);

  Future<String> processedDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.processedDir);

  Future<String> thumbnailsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.thumbnailsDir);

  Future<String> exportsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.exportsDir);

  Future<String> copyOriginalImage({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final bytes = VirtualFileStore.get(sourcePath);
    if (bytes == null) {
      throw StateError('Không tìm thấy dữ liệu ảnh nguồn: $sourcePath');
    }
    final targetPath = 'mem://$documentId/${AppConstants.originalsDir}/$pageId.jpg';
    VirtualFileStore.put(targetPath, bytes);
    return targetPath;
  }

  Future<String> createThumbnail({
    required String documentId,
    required String pageId,
    required String originalPath,
  }) async {
    final bytes = await readBytes(originalPath);
    final thumbBytes = ImageFilterService.processImageBytes(
      bytes,
      const ImageProcessParams(
        filterType: DocumentFilterType.original,
        maxDimension: AppConstants.thumbnailMaxDimension,
        jpegQuality: AppConstants.thumbnailJpegQuality,
      ),
    );
    final thumbPath =
        'mem://$documentId/${AppConstants.thumbnailsDir}/${pageId}_thumb.jpg';
    VirtualFileStore.put(thumbPath, thumbBytes);
    return thumbPath;
  }

  static Future<Uint8List> readBytes(String path) async {
    final bytes = VirtualFileStore.get(path);
    if (bytes == null) {
      throw StateError('Không tìm thấy dữ liệu ảnh: $path');
    }
    return bytes;
  }

  static Uint8List readBytesSync(String path) {
    final bytes = VirtualFileStore.get(path);
    if (bytes == null) {
      throw StateError('Không tìm thấy dữ liệu ảnh: $path');
    }
    return bytes;
  }

  static Future<void> writeBytes(String path, Uint8List bytes) async {
    VirtualFileStore.put(path, bytes);
  }

  static Future<bool> fileExistsWithContent(String path) async {
    final bytes = VirtualFileStore.get(path);
    return bytes != null && bytes.isNotEmpty;
  }

  static String joinPath(String dir, String fileName) => '$dir/$fileName';

  Future<void> deletePageFiles({
    required String originalPath,
    required String thumbnailPath,
    String? processedPath,
  }) async {
    VirtualFileStore.remove(originalPath);
    VirtualFileStore.remove(thumbnailPath);
    if (processedPath != null) {
      VirtualFileStore.remove(processedPath);
    }
  }

  Future<void> deleteDocumentDirectory(String documentId) async {
    VirtualFileStore.removeByPrefix('mem://$documentId/');
  }

  Future<void> clearOldExports(String documentId, {String? keepPath}) async {
    // No disk cleanup needed for in-memory web preview.
  }
}
