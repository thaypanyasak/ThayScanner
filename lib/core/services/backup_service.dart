import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../features/documents/data/document_repository_contract.dart';
import '../../features/documents/domain/document_models.dart';
import 'file_storage_service.dart';
import 'image_filter_service.dart';
import 'isolate_runner.dart';

@immutable
final class BackupRestoreResult {
  const BackupRestoreResult({
    required this.restoredFolders,
    required this.restoredDocuments,
    required this.skippedDocuments,
  });

  final int restoredFolders;
  final int restoredDocuments;
  final int skippedDocuments;
}

/// Pure-Dart ZIP Backup & Restore service (essential when re-installing via ESign).
/// Bundles metadata JSON + `originals/` + optional `pre_crop/` images into one `.zip`.
class BackupService {
  BackupService({
    required DocumentRepositoryContract repo,
    required FileStorageService storage,
    Uuid? uuid,
  })  : _repo = repo,
        _storage = storage,
        _uuid = uuid ?? const Uuid();

  final DocumentRepositoryContract _repo;
  final FileStorageService _storage;
  final Uuid _uuid;

  static const int currentBackupVersion = 1;
  static const String manifestFileName = 'smartscan_backup.json';

  /// Exports all folders, documents (active + trash), pages, and original images
  /// into a single `.zip` byte array.
  Future<Uint8List> createBackupZip() async {
    final folders = await _repo.getAllFolders();
    final docs = await _repo.getAllDocuments(includeTrashed: true);

    final archive = Archive();
    final docEntries = <Map<String, dynamic>>[];

    for (final doc in docs) {
      final pages = await _repo.getPages(doc.id);
      final pageEntries = <Map<String, dynamic>>[];

      for (final page in pages) {
        final origBytes =
            await FileStorageService.readBytes(page.originalImagePath);
        final origZipPath = 'images/${doc.id}/${page.id}.jpg';
        archive.addFile(ArchiveFile(origZipPath, origBytes.length, origBytes));

        String? preCropZipPath;
        if (page.preCropImagePath != null &&
            await FileStorageService.fileExistsWithContent(
              page.preCropImagePath!,
            )) {
          final raw = await FileStorageService.readBytes(page.preCropImagePath!);
          preCropZipPath = 'pre_crop/${doc.id}/${page.id}.jpg';
          archive.addFile(ArchiveFile(preCropZipPath, raw.length, raw));
        }

        pageEntries.add({
          'id': page.id,
          'orderIndex': page.orderIndex,
          'zipPath': origZipPath,
          'preCropZipPath': preCropZipPath,
          'filterType': page.filterType.name,
          'brightness': page.brightness,
          'contrast': page.contrast,
          'rotationQuarterTurns': page.rotationQuarterTurns,
          'overlaysJson': page.overlaysJson,
          'ocrText': page.ocrText,
          'createdAt': page.createdAt.toIso8601String(),
        });
      }

      docEntries.add({
        'id': doc.id,
        'title': doc.title,
        'folderId': doc.folderId,
        'createdAt': doc.createdAt.toIso8601String(),
        'updatedAt': doc.updatedAt.toIso8601String(),
        'deletedAt': doc.deletedAt?.toIso8601String(),
        'pages': pageEntries,
      });
    }

    final manifest = {
      'backupVersion': currentBackupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'folders': folders
          .map(
            (f) => {
              'id': f.id,
              'name': f.name,
              'colorHex': f.colorHex,
              'createdAt': f.createdAt.toIso8601String(),
            },
          )
          .toList(),
      'documents': docEntries,
    };

    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(
      ArchiveFile(manifestFileName, manifestBytes.length, manifestBytes),
    );

    final encoded = await runHeavyJob(() => ZipEncoder().encode(archive));
    return Uint8List.fromList(encoded);
  }

  /// Restores data from [zipBytes].
  /// If [mergeDuplicates] is `false`, skips documents whose ID already exists.
  /// If [mergeDuplicates] is `true`, imports duplicate IDs with a fresh UUID.
  Future<BackupRestoreResult> restoreFromZip(
    Uint8List zipBytes, {
    bool mergeDuplicates = false,
  }) async {
    final archive = await runHeavyJob(() => ZipDecoder().decodeBytes(zipBytes));
    final manifestFile = archive.findFile(manifestFileName);
    if (manifestFile == null) {
      throw const FormatException(
        'File sao lưu không hợp lệ (thiếu smartscan_backup.json).',
      );
    }

    final manifestMap = jsonDecode(
      utf8.decode(manifestFile.content as List<int>),
    );
    if (manifestMap is! Map<String, dynamic>) {
      throw const FormatException('Cấu trúc JSON sao lưu không hợp lệ.');
    }

    final existingFolders = await _repo.getAllFolders();
    final existingFolderIds = {for (final f in existingFolders) f.id};
    final folderMap = <String, String>{
      for (final f in existingFolders) f.id: f.id,
    };

    var restoredFolders = 0;
    final rawFolders = (manifestMap['folders'] as List?) ?? const [];
    for (final entry in rawFolders.whereType<Map<String, dynamic>>()) {
      final id = entry['id'] as String?;
      final name = entry['name'] as String?;
      final colorHex = entry['colorHex'] as String? ?? '#0A66C2';
      if (id == null || name == null || name.trim().isEmpty) continue;
      if (existingFolderIds.contains(id)) {
        folderMap[id] = id;
        continue;
      }
      final created = await _repo.createFolder(name: name, colorHex: colorHex);
      folderMap[id] = created.id;
      restoredFolders++;
    }

    final existingDocs = await _repo.getAllDocuments(includeTrashed: true);
    final existingDocIds = {for (final d in existingDocs) d.id};

    var restoredDocs = 0;
    var skippedDocs = 0;
    final rawDocs = (manifestMap['documents'] as List?) ?? const [];
    for (final entry in rawDocs.whereType<Map<String, dynamic>>()) {
      final originalDocId = entry['id'] as String?;
      final title = entry['title'] as String? ?? 'Tài liệu khôi phục';
      if (originalDocId == null) continue;

      String targetDocId = originalDocId;
      if (existingDocIds.contains(originalDocId)) {
        if (!mergeDuplicates) {
          skippedDocs++;
          continue;
        }
        targetDocId = _uuid.v4();
      }

      final mappedFolderId = entry['folderId'] != null
          ? folderMap[entry['folderId'] as String]
          : null;

      final rawPages = (entry['pages'] as List?) ?? const [];
      final newPages = <NewPageInput>[];
      for (final pEntry in rawPages.whereType<Map<String, dynamic>>()) {
        final zipPath = pEntry['zipPath'] as String?;
        if (zipPath == null) continue;
        final imgFile = archive.findFile(zipPath);
        if (imgFile == null) continue;

        final pageId = _uuid.v4();
        final imgBytes = Uint8List.fromList(imgFile.content as List<int>);
        final origPath = await _storage.saveOriginalBytes(
          documentId: targetDocId,
          pageId: pageId,
          bytes: imgBytes,
        );

        String? preCropPath;
        final preCropZip = pEntry['preCropZipPath'] as String?;
        if (preCropZip != null) {
          final preFile = archive.findFile(preCropZip);
          if (preFile != null) {
            final preBytes = Uint8List.fromList(preFile.content as List<int>);
            final preDir = await _storage.preCropDir(targetDocId);
            final preTarget =
                FileStorageService.joinPath(preDir, '${pageId}_raw.jpg');
            await FileStorageService.writeBytes(preTarget, preBytes);
            preCropPath = preTarget;
          }
        }

        final filterType = DocumentFilterType.fromName(
          pEntry['filterType'] as String?,
        );
        final brightness = (pEntry['brightness'] as num?)?.toDouble() ?? 0.0;
        final contrast = (pEntry['contrast'] as num?)?.toDouble() ?? 1.0;
        final turns = (pEntry['rotationQuarterTurns'] as num?)?.toInt() ?? 0;

        final thumbPath = await _storage.createThumbnail(
          documentId: targetDocId,
          pageId: pageId,
          originalPath: origPath,
          params: ImageProcessParams(
            filterType: filterType,
            brightness: brightness,
            contrast: contrast,
            rotationQuarterTurns: turns,
          ),
        );

        newPages.add(
          NewPageInput(
            id: pageId,
            originalImagePath: origPath,
            preCropImagePath: preCropPath,
            thumbnailPath: thumbPath,
            filterType: filterType,
            brightness: brightness,
            contrast: contrast,
            rotationQuarterTurns: turns,
            overlaysJson: pEntry['overlaysJson'] as String?,
            ocrText: pEntry['ocrText'] as String?,
          ),
        );
      }

      if (newPages.isNotEmpty) {
        await _repo.createDocumentWithPages(
          documentId: targetDocId,
          title: title,
          pages: newPages,
          folderId: mappedFolderId,
        );
        restoredDocs++;
      }
    }

    return BackupRestoreResult(
      restoredFolders: restoredFolders,
      restoredDocuments: restoredDocs,
      skippedDocuments: skippedDocs,
    );
  }
}
