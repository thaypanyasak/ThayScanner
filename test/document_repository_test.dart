import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:smart_scan/core/services/file_storage_service.dart';
import 'package:smart_scan/features/documents/data/app_database.dart';
import 'package:smart_scan/features/documents/data/document_repository.dart';
import 'package:smart_scan/features/documents/domain/document_models.dart';

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late FileStorageService storage;
  late DocumentRepository repo;

  Future<NewPageInput> makePage(String docId, String pageId) async {
    final originals = await storage.originalsDir(docId);
    final thumbs = await storage.thumbnailsDir(docId);
    final origFile = File(p.join(originals, '$pageId.jpg'))
      ..writeAsBytesSync(<int>[1, 2, 3]);
    final thumbFile = File(p.join(thumbs, '${pageId}_thumb.jpg'))
      ..writeAsBytesSync(<int>[4, 5, 6]);
    return NewPageInput(
      id: pageId,
      originalImagePath: origFile.path,
      thumbnailPath: thumbFile.path,
    );
  }

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('smart_scan_repo_test_');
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

  test('create, append, reorder, delete page, and cascade delete document',
      () async {
    const docId = 'doc-1';
    final p1 = await makePage(docId, 'page-1');
    final p2 = await makePage(docId, 'page-2');
    final p3 = await makePage(docId, 'page-3');

    await repo.createDocumentWithPages(
      documentId: docId,
      title: 'Hợp đồng thuê nhà',
      pages: [p1, p2],
    );

    var doc = await repo.watchDocumentById(docId).first;
    expect(doc, isNotNull);
    expect(doc!.pageCount, 2);
    expect(doc.coverThumbnailPath, p1.thumbnailPath);

    // Append page 3
    await repo.appendPages(documentId: docId, newPages: [p3]);
    var pages = await repo.getPages(docId);
    expect(pages.length, 3);
    expect(pages.map((e) => e.orderIndex).toList(), [0, 1, 2]);

    // Reorder: page-3 first -> cover updates
    await repo.reorderPages(docId, ['page-3', 'page-1', 'page-2']);
    pages = await repo.getPages(docId);
    expect(pages.map((e) => e.id).toList(), ['page-3', 'page-1', 'page-2']);
    doc = await repo.watchDocumentById(docId).first;
    expect(doc!.coverThumbnailPath, p3.thumbnailPath);

    // Delete first page (page-3) -> re-indexes & updates cover to page-1 & deletes files
    await repo.deletePage(documentId: docId, pageId: 'page-3');
    pages = await repo.getPages(docId);
    expect(pages.map((e) => e.id).toList(), ['page-1', 'page-2']);
    expect(pages.map((e) => e.orderIndex).toList(), [0, 1]);
    expect(File(p3.originalImagePath).existsSync(), isFalse);
    expect(File(p3.thumbnailPath).existsSync(), isFalse);

    doc = await repo.watchDocumentById(docId).first;
    expect(doc!.coverThumbnailPath, p1.thumbnailPath);

    // Cascade delete document -> removes DB rows & folder tree
    await repo.deleteDocument(docId);
    expect(await repo.watchDocumentById(docId).first, isNull);
    expect(await repo.getPages(docId), isEmpty);
    expect(Directory(p.join(tempRoot.path, docId)).existsSync(), isFalse);
  });
}
