import 'dart:typed_data';

import '../constants/app_constants.dart';
import 'image_filter_service.dart';
import 'storage_models.dart';
import 'virtual_file_store.dart';

/// Web in-memory storage matching `FileStorageService` API for Chrome previews.
class FileStorageService {
  FileStorageService();

  static final RegExp pluginTempFilePattern = RegExp(
    r'^\d{8}-\d{6}-\d+\.(jpg|jpeg|png)$',
    caseSensitive: false,
  );

  Future<String> storageRootPath() async => 'mem://';

  Future<String> subDirectoryPath(String documentId, String subFolder) async =>
      'mem://$documentId/$subFolder';

  Future<String> originalsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.originalsDir);

  Future<String> preCropDir(String documentId) =>
      subDirectoryPath(documentId, 'pre_crop');

  Future<String> processedDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.processedDir);

  Future<String> thumbnailsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.thumbnailsDir);

  Future<String> exportsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.exportsDir);

  Future<String> signaturesDir() async => 'mem://_signatures';

  Future<String> copyOriginalImage({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final bytes = VirtualFileStore.get(sourcePath);
    if (bytes == null) {
      throw StateError('Không tìm thấy dữ liệu ảnh nguồn: $sourcePath');
    }
    final targetPath =
        'mem://$documentId/${AppConstants.originalsDir}/$pageId.jpg';
    VirtualFileStore.put(targetPath, bytes);
    return targetPath;
  }

  Future<String> savePreCropCopy({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final bytes = await readBytes(sourcePath);
    final targetPath = 'mem://$documentId/pre_crop/${pageId}_raw.jpg';
    VirtualFileStore.put(targetPath, bytes);
    return targetPath;
  }

  Future<String> saveOriginalBytes({
    required String documentId,
    required String pageId,
    required Uint8List bytes,
    String ext = '.jpg',
  }) async {
    final targetPath =
        'mem://$documentId/${AppConstants.originalsDir}/$pageId$ext';
    VirtualFileStore.put(targetPath, bytes);
    return targetPath;
  }

  Future<String> createThumbnail({
    required String documentId,
    required String pageId,
    required String originalPath,
    ImageProcessParams params = const ImageProcessParams(
      filterType: DocumentFilterType.original,
      maxDimension: AppConstants.thumbnailMaxDimension,
      jpegQuality: AppConstants.thumbnailJpegQuality,
    ),
  }) async {
    final bytes = await readBytes(originalPath);
    final thumbBytes = ImageFilterService.processImageBytes(
      bytes,
      ImageProcessParams(
        filterType: params.filterType,
        brightness: params.brightness,
        contrast: params.contrast,
        rotationQuarterTurns: params.rotationQuarterTurns,
        maxDimension: AppConstants.thumbnailMaxDimension,
        jpegQuality: AppConstants.thumbnailJpegQuality,
      ),
    );
    final versionTag = DateTime.now().microsecondsSinceEpoch;
    final thumbPath =
        'mem://$documentId/${AppConstants.thumbnailsDir}/${pageId}_thumb_$versionTag.jpg';
    VirtualFileStore.put(thumbPath, thumbBytes);
    return thumbPath;
  }

  Future<bool> deletePluginTempFileIfSafe(String sourcePath) async {
    if (VirtualFileStore.isVirtual(sourcePath)) {
      VirtualFileStore.remove(sourcePath);
      return true;
    }
    return false;
  }

  Future<int> cleanOrphanPluginTempFiles() async => 0;

  Future<StorageBreakdown> getStorageBreakdown() async =>
      const StorageBreakdown();

  Future<int> clearCache() async => 0;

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
    String? preCropPath,
    String? processedPath,
  }) async {
    VirtualFileStore.remove(originalPath);
    VirtualFileStore.remove(thumbnailPath);
    if (preCropPath != null) VirtualFileStore.remove(preCropPath);
    if (processedPath != null) VirtualFileStore.remove(processedPath);
  }

  Future<void> deleteDocumentDirectory(String documentId) async {
    VirtualFileStore.removeByPrefix('mem://$documentId/');
  }

  Future<void> clearOldExports(String documentId, {String? keepPath}) async {}
}
