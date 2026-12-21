import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';
import 'image_filter_service.dart';
import 'storage_models.dart';
import 'virtual_file_store.dart';

/// Manages non-destructive per-document directories under Application Documents:
/// `<AppDocuments>/scanner_data/<documentId>/{originals, pre_crop, processed, thumbnails, exports}`
class FileStorageService {
  FileStorageService({Directory? rootOverride}) : _rootOverride = rootOverride;

  final Directory? _rootOverride;
  Directory? _cachedRoot;

  /// Matches temporary scan files emitted by `cunning_document_scanner` 1.4.0
  /// directly in the iOS `Documents/` root (e.g. `20261221-203015-0.jpg`).
  static final RegExp pluginTempFilePattern = RegExp(
    r'^\d{8}-\d{6}-\d+\.(jpg|jpeg|png)$',
    caseSensitive: false,
  );

  Future<Directory> _getAppDocsDir() async {
    if (_rootOverride != null) {
      if (!await _rootOverride.exists()) {
        await _rootOverride.create(recursive: true);
      }
      return _rootOverride;
    }
    return getApplicationDocumentsDirectory();
  }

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

  Future<String> storageRootPath() async => (await _getStorageRoot()).path;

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

  Future<String> preCropDir(String documentId) =>
      subDirectoryPath(documentId, 'pre_crop');

  Future<String> processedDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.processedDir);

  Future<String> thumbnailsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.thumbnailsDir);

  Future<String> exportsDir(String documentId) =>
      subDirectoryPath(documentId, AppConstants.exportsDir);

  Future<String> signaturesDir() async {
    final root = await _getStorageRoot();
    final dir = Directory(p.join(root.path, '_signatures'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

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

  /// Stores raw uncropped image bytes so manual re-crop never degrades quality.
  Future<String> savePreCropCopy({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final dir = await preCropDir(documentId);
    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt =
        (ext == '.png' || ext == '.jpg' || ext == '.jpeg' || ext == '.webp')
            ? ext
            : '.jpg';
    final targetPath = p.join(dir, '${pageId}_raw$safeExt');
    final bytes = await readBytes(sourcePath);
    await writeBytes(targetPath, bytes);
    return targetPath;
  }

  /// Overwrites `originals/<pageId>.jpg` only when replacing a page or saving a
  /// new crop derived from `preCropImagePath` (keeps `preCrop` intact!).
  Future<String> saveOriginalBytes({
    required String documentId,
    required String pageId,
    required Uint8List bytes,
    String ext = '.jpg',
  }) async {
    final targetDir = await originalsDir(documentId);
    final targetPath = p.join(targetDir, '$pageId$ext');
    await writeBytes(targetPath, bytes);
    return targetPath;
  }

  /// Generates a small ~320px thumbnail in a background Isolate matching [params].
  /// Always renders from [originalPath] so quality never compounds across edits.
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
    final targetDir = await thumbnailsDir(documentId);
    final versionTag = DateTime.now().microsecondsSinceEpoch;
    final thumbPath = p.join(targetDir, '${pageId}_thumb_$versionTag.jpg');
    final bytes = await readBytes(originalPath);

    final thumbParams = ImageProcessParams(
      filterType: params.filterType,
      brightness: params.brightness,
      contrast: params.contrast,
      rotationQuarterTurns: params.rotationQuarterTurns,
      maxDimension: AppConstants.thumbnailMaxDimension,
      jpegQuality: AppConstants.thumbnailJpegQuality,
    );

    final thumbBytes = await Isolate.run(
      () => ImageFilterService.processImageBytes(bytes, thumbParams),
    );
    await writeBytes(thumbPath, thumbBytes);

    // Best-effort cleanup of previous thumbnail versions for this page.
    await _deleteOldThumbnails(targetDir, pageId, keepPath: thumbPath);
    return thumbPath;
  }

  Future<void> _deleteOldThumbnails(
    String targetDir,
    String pageId, {
    required String keepPath,
  }) async {
    try {
      final dir = Directory(targetDir);
      final prefix = '${pageId}_thumb';
      await for (final entity in dir.list()) {
        if (entity is File &&
            entity.path != keepPath &&
            p.basename(entity.path).startsWith(prefix)) {
          await _safeDeleteFile(entity.path);
        }
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  /// Deletes a single temporary file returned by `cunning_document_scanner`
  /// strictly if it sits outside `scanner_data/` and is not a `.sqlite` file.
  Future<bool> deletePluginTempFileIfSafe(String sourcePath) async {
    if (VirtualFileStore.isVirtual(sourcePath)) {
      VirtualFileStore.remove(sourcePath);
      return true;
    }
    try {
      final root = await _getStorageRoot();
      final normalizedSource = p.normalize(p.absolute(sourcePath));
      final normalizedRoot = p.normalize(p.absolute(root.path));

      if (p.isWithin(normalizedRoot, normalizedSource) ||
          normalizedSource == normalizedRoot) {
        return false;
      }
      if (normalizedSource.toLowerCase().endsWith('.sqlite') ||
          normalizedSource.toLowerCase().endsWith('.sqlite-wal') ||
          normalizedSource.toLowerCase().endsWith('.sqlite-shm')) {
        return false;
      }

      final fileName = p.basename(normalizedSource);
      if (!pluginTempFilePattern.hasMatch(fileName)) {
        return false;
      }

      final file = File(normalizedSource);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
    } catch (_) {
      // Never break user flow on temp cleanup.
    }
    return false;
  }

  /// Cleans orphaned `yyyyMMdd-HHmmss-*.jpg/png` files left in Documents root.
  Future<int> cleanOrphanPluginTempFiles() async {
    var deletedBytes = 0;
    try {
      final appDocs = await _getAppDocsDir();
      if (!await appDocs.exists()) return 0;
      await for (final entity in appDocs.list(followLinks: false)) {
        if (entity is File) {
          final name = p.basename(entity.path);
          if (pluginTempFilePattern.hasMatch(name)) {
            deletedBytes += await entity.length();
            await _safeDeleteFile(entity.path);
          }
        }
      }
    } catch (_) {
      // Safe best-effort.
    }
    return deletedBytes;
  }

  Future<StorageBreakdown> getStorageBreakdown() async {
    var originals = 0;
    var processed = 0;
    var thumbnails = 0;
    var exports = 0;
    var tempPlugin = 0;

    final root = await _getStorageRoot();
    if (await root.exists()) {
      await for (final docEntity in root.list(followLinks: false)) {
        if (docEntity is! Directory) continue;
        final name = p.basename(docEntity.path);
        if (name.startsWith('_')) continue;

        originals += await _dirSize(
          Directory(p.join(docEntity.path, AppConstants.originalsDir)),
        );
        originals += await _dirSize(
          Directory(p.join(docEntity.path, 'pre_crop')),
        );
        processed += await _dirSize(
          Directory(p.join(docEntity.path, AppConstants.processedDir)),
        );
        thumbnails += await _dirSize(
          Directory(p.join(docEntity.path, AppConstants.thumbnailsDir)),
        );
        exports += await _dirSize(
          Directory(p.join(docEntity.path, AppConstants.exportsDir)),
        );
      }
    }

    final appDocs = await _getAppDocsDir();
    if (await appDocs.exists()) {
      await for (final entity in appDocs.list(followLinks: false)) {
        if (entity is File &&
            pluginTempFilePattern.hasMatch(p.basename(entity.path))) {
          tempPlugin += await entity.length();
        }
      }
    }

    return StorageBreakdown(
      originalsBytes: originals,
      processedBytes: processed,
      thumbnailsBytes: thumbnails,
      exportsBytes: exports,
      tempPluginBytes: tempPlugin,
    );
  }

  /// Clears ONLY `processed/`, `exports/`, and orphan plugin temp files.
  /// NEVER touches `originals/`, `pre_crop/`, `thumbnails/`, or SQLite DB.
  Future<int> clearCache() async {
    var reclaimed = 0;
    final root = await _getStorageRoot();
    if (await root.exists()) {
      await for (final docEntity in root.list(followLinks: false)) {
        if (docEntity is! Directory) continue;
        final name = p.basename(docEntity.path);
        if (name.startsWith('_')) continue;

        for (final sub in [AppConstants.processedDir, AppConstants.exportsDir]) {
          final subDir = Directory(p.join(docEntity.path, sub));
          if (await subDir.exists()) {
            reclaimed += await _dirSize(subDir);
            await for (final file in subDir.list()) {
              if (file is File) {
                await _safeDeleteFile(file.path);
              }
            }
          }
        }
      }
    }
    reclaimed += await cleanOrphanPluginTempFiles();
    return reclaimed;
  }

  Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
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
    String? preCropPath,
    String? processedPath,
  }) async {
    await _safeDeleteFile(originalPath);
    await _safeDeleteFile(thumbnailPath);
    if (preCropPath != null) {
      await _safeDeleteFile(preCropPath);
    }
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
