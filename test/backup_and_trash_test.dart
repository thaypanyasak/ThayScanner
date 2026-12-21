import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:smart_scan/core/services/backup_service.dart';
import 'package:smart_scan/core/services/file_storage_service.dart';
import 'package:smart_scan/features/documents/data/app_database.dart';
import 'package:smart_scan/features/documents/data/document_repository.dart';
import 'package:smart_scan/features/documents/domain/document_models.dart';

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late FileStorageService storage;
  late DocumentRepository repo;

  Future<NewPageInput> makeRealPage(String docId, String pageId) async {
    final originals = await storage.originalsDir(docId);
    final canvas = img.Image(width: 80, height: 100);
    img.fill(canvas, color: img.ColorRgb8(245, 245, 245));
    final origPath = p.join(originals, '$pageId.jpg');
    File(origPath).writeAsBytesSync(img.encodeJpg(canvas, quality: 85));
    final thumbPath = await storage.createThumbnail(
      documentId: docId,
      pageId: pageId,
      originalPath: origPath,
    );
    return NewPageInput(
      id: pageId,
      originalImagePath: origPath,
      thumbnailPath: thumbPath,
    );
  }

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('smart_scan_v2_test_');
    db = AppDatabase(NativeDatabase.memory());
    storage = FileStorageService(rootOverride: tempRoot);
    repo = DocumentRepository(db: db, storage: storage);
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('folder delete sets folderId to null without losing documents', () async {
    final folder = await repo.createFolder(name: 'Hợp đồng', colorHex: '#0A66C2');
    final page = await makeRealPage('doc-f', 'p-f1');
    await repo.createDocumentWithPages(
      documentId: 'doc-f',
      title: 'HĐ 2026',
      pages: [page],
      folderId: folder.id,
    );

    await repo.deleteFolder(folder.id);
    final doc = await repo.watchDocumentById('doc-f').first;
    expect(doc, isNotNull);
    expect(doc!.folderId, isNull);
  });

  test('soft delete to trash, restore, merge documents, and empty trash', () async {
    final p1 = await makeRealPage('d1', 'p1');
    final p2 = await makeRealPage('d2', 'p2');
    await repo.createDocumentWithPages(documentId: 'd1', title: 'Doc 1', pages: [p1]);
    await repo.createDocumentWithPages(documentId: 'd2', title: 'Doc 2', pages: [p2]);

    // Merge 2 docs keeping originals
    final mergedId = await repo.mergeDocuments(
      sourceDocumentIds: ['d1', 'd2'],
      newTitle: 'Merged',
    );
    final mergedPages = await repo.getPages(mergedId);
    expect(mergedPages.length, 2);

    // Move d1 to trash & restore
    await repo.moveToTrash('d1');
    var active = await repo.watchDocuments().first;
    expect(active.any((d) => d.id == 'd1'), isFalse);
    final trashed = await repo.watchTrashedDocuments().first;
    expect(trashed.any((d) => d.id == 'd1'), isTrue);

    await repo.restoreFromTrash('d1');
    active = await repo.watchDocuments().first;
    expect(active.any((d) => d.id == 'd1'), isTrue);

    // Empty trash
    await repo.moveToTrash('d2');
    final purged = await repo.emptyTrash();
    expect(purged, 1);
    expect(await repo.watchDocumentById('d2').first, isNull);
  });

  test('backup and restore ZIP round-trip works cleanly', () async {
    final folder = await repo.createFolder(name: 'Thuế', colorHex: '#00A88F');
    final p1 = await makeRealPage('bk-doc', 'bk-p1');
    await repo.createDocumentWithPages(
      documentId: 'bk-doc',
      title: 'Báo cáo thuế',
      pages: [p1],
      folderId: folder.id,
    );

    final service = BackupService(repo: repo, storage: storage);
    final zipBytes = await service.createBackupZip();
    expect(zipBytes.length, greaterThan(100));

    // Delete original document then restore from ZIP
    await repo.deleteDocument('bk-doc');
    await repo.deleteFolder(folder.id);

    final result = await service.restoreFromZip(zipBytes);
    expect(result.restoredFolders, 1);
    expect(result.restoredDocuments, 1);
    expect(result.skippedDocuments, 0);

    final docs = await repo.getAllDocuments();
    expect(docs.any((d) => d.title == 'Báo cáo thuế'), isTrue);
  });

  test('cleanOrphanPluginTempFiles removes only plugin temp images', () async {
    final orphan = File(p.join(tempRoot.path, '20261221-203015-0.jpg'))
      ..writeAsBytesSync([1, 2, 3]);
    final keepDb = File(p.join(tempRoot.path, 'smart_scan.sqlite'))
      ..writeAsBytesSync([4, 5, 6]);

    final cleaned = await storage.cleanOrphanPluginTempFiles();
    expect(cleaned, 3);
    expect(orphan.existsSync(), isFalse);
    expect(keepDb.existsSync(), isTrue);
  });
}
