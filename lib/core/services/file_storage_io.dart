import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';
import 'image_filter_service.dart';
import 'virtual_file_store.dart';

/// Manages non-destructive per-document directories under Application Documents:
/// `<AppDocuments>/scanner_data/<documentId>/{originals, processed, thumbnails, exports}`
class FileStorageService {
  FileStorageService({Directory? rootOverride}) : _rootOverride = rootOverride;

  final Directory? _rootOverride;
  Directory? _cachedRoot;

  Future<Directory> _getStorageRoot() async {
    if (_cachedRoot != null) return _cachedRoot!;
    if (_rootOverride != null) {
      if (!await _rootOverride.exists()) {
        await _rootOverride.create(recursive: true);
      }
      _cachedRoot = _rootOverride;
      return _cachedRoot!;
    }
    final appDocs = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(appDocs.path, AppConstants.storageRootFolder));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    _cachedRoot = root;
    return root;
  }

  Future<String> _documentDirPath(String documentId) async {
    final root = await _getStorageRoot();
    final dir = Directory(p.join(root.path, documentId));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<String> subDirectoryPath(String documentId, String subFolder) async {
    final docPath = await _documentDirPath(documentId);
    final sub = Directory(p.join(docPath, subFolder));
    if (!await sub.exists()) {
      await sub.create(recursive: true);
    }
    return sub.path;
  }

  Future<String> originalsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.originalsDir);

  Future<String> processedDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.processedDir);

  Future<String> thumbnailsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.thumbnailsDir);

  Future<String> exportsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.exportsDir);

  /// Copies a scanned/imported image safely from plugin cache into `originals/`.
  Future<String> copyOriginalImage({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt =
        (ext == '.png' || ext == '.jpg' || ext == '.jpeg' || ext == '.webp')
            ? ext
            : '.jpg';
    final targetDir = await originalsDir(documentId);
    final targetPath = p.join(targetDir, '$pageId$safeExt');

    if (VirtualFileStore.isVirtual(sourcePath)) {
      final bytes = VirtualFileStore.get(sourcePath);
      if (bytes == null) {
        throw FileSystemException('Không tìm thấy ảnh nguồn.', sourcePath);
      }
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    }

    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Không tìm thấy ảnh nguồn.', sourcePath);
    }
    await source.copy(targetPath);
    return targetPath;
  }

  /// Creates a small ~320px thumbnail in a background Isolate for smooth grids.
  Future<String> createThumbnail({
    required String documentId,
    required String pageId,
    required String originalPath,
  }) async {
    final targetDir = await thumbnailsDir(documentId);
    final thumbPath = p.join(targetDir, '${pageId}_thumb.jpg');
    final bytes = await readBytes(originalPath);

    final thumbBytes = await Isolate.run(
      () => ImageFilterService.processImageBytes(
        bytes,
        const ImageProcessParams(
          filterType: DocumentFilterType.original,
          maxDimension: AppConstants.thumbnailMaxDimension,
          jpegQuality: AppConstants.thumbnailJpegQuality,
        ),
      ),
    );
    await writeBytes(thumbPath, thumbBytes);
    return thumbPath;
  }

  static Future<Uint8List> readBytes(String path) async {
    if (VirtualFileStore.isVirtual(path)) {
      final bytes = VirtualFileStore.get(path);
      if (bytes == null) {
        throw FileSystemException('Không tìm thấy ảnh.', path);
      }
      return bytes;
    }
    return File(path).readAsBytes();
  }

  static Uint8List readBytesSync(String path) {
    if (VirtualFileStore.isVirtual(path)) {
      final bytes = VirtualFileStore.get(path);
      if (bytes == null) {
        throw FileSystemException('Không tìm thấy ảnh.', path);
      }
      return bytes;
    }
    return File(path).readAsBytesSync();
  }

  static Future<void> writeBytes(String path, Uint8List bytes) async {
    if (VirtualFileStore.isVirtual(path)) {
      VirtualFileStore.put(path, bytes);
      return;
    }
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  static Future<bool> fileExistsWithContent(String path) async {
    if (VirtualFileStore.isVirtual(path)) {
      final bytes = VirtualFileStore.get(path);
      return bytes != null && bytes.isNotEmpty;
    }
    final file = File(path);
    return await file.exists() && await file.length() > 0;
  }

  static String joinPath(String dir, String fileName) => p.join(dir, fileName);

  Future<void> deletePageFiles({
    required String originalPath,
    required String thumbnailPath,
    String? processedPath,
  }) async {
    await _safeDeleteFile(originalPath);
    await _safeDeleteFile(thumbnailPath);
    if (processedPath != null) {
      await _safeDeleteFile(processedPath);
    }
  }

  Future<void> deleteDocumentDirectory(String documentId) async {
    final root = await _getStorageRoot();
    final dir = Directory(p.join(root.path, documentId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<void> clearOldExports(String documentId, {String? keepPath}) async {
    final dir = Directory(await exportsDir(documentId));
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path != keepPath) {
        await _safeDeleteFile(entity.path);
      }
    }
  }

  Future<void> _safeDeleteFile(String path) async {
    try {
      if (VirtualFileStore.isVirtual(path)) {
        VirtualFileStore.remove(path);
        return;
      }
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}
