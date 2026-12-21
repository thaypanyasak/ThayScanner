import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../domain/document_models.dart';
import 'app_database.dart';
import 'document_repository_contract.dart';

/// Repository encapsulating all SQLite transactions and non-destructive file cleanup.
class DocumentRepository implements DocumentRepositoryContract {
  DocumentRepository({
    required AppDatabase db,
    required FileStorageService storage,
    Uuid? uuid,
  })  : _db = db,
        _storage = storage,
        _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final FileStorageService _storage;
  final Uuid _uuid;

  // ---------------------------------------------------------------------------
  // Folders
  // ---------------------------------------------------------------------------

  @override
  Stream<List<FolderItem>> watchFolders() {
    final query = _db.select(_db.folders)
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.watch().map((rows) => rows.map(_mapFolder).toList());
  }

  @override
  Future<List<FolderItem>> getAllFolders() async {
    final rows = await (_db.select(_db.folders)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    return rows.map(_mapFolder).toList();
  }

  @override
  Future<FolderItem> createFolder({
    required String name,
    required String colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Tên thư mục không được để trống.');
    }
    final now = DateTime.now();
    final id = _uuid.v4();
    await _db.into(_db.folders).insert(
          FoldersCompanion.insert(
            id: id,
            name: trimmed,
            colorHex: Value(colorHex),
            createdAt: now,
          ),
        );
    return FolderItem(
      id: id,
      name: trimmed,
      colorHex: colorHex,
      createdAt: now,
    );
  }

  @override
  Future<void> updateFolder({
    required String folderId,
    required String name,
    required String colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Tên thư mục không được để trống.');
    }
    await (_db.update(_db.folders)..where((t) => t.id.equals(folderId))).write(
      FoldersCompanion(
        name: Value(trimmed),
        colorHex: Value(colorHex),
      ),
    );
  }

  @override
  Future<void> deleteFolder(String folderId) async {
    await (_db.delete(_db.folders)..where((t) => t.id.equals(folderId))).go();
  }

  // ---------------------------------------------------------------------------
  // Documents
  // ---------------------------------------------------------------------------

  @override
  Stream<List<DocumentSummary>> watchDocuments({
    String query = '',
    String? folderId,
    DocumentSortOrder sortOrder = DocumentSortOrder.newest,
  }) {
    final trimmed = query.trim().toLowerCase();
    final pageCountExpr = _db.documentPages.id.count();

    final joinQuery = _db.select(_db.documents).join([
      leftOuterJoin(
        _db.documentPages,
        _db.documentPages.documentId.equalsExp(_db.documents.id),
      ),
    ])
      ..where(_db.documents.deletedAt.isNull());

    if (folderId != null && folderId.isNotEmpty) {
      joinQuery.where(_db.documents.folderId.equals(folderId));
    }
    if (trimmed.isNotEmpty) {
      joinQuery.where(
        _db.documents.title.lower().contains(trimmed) |
            _db.documentPages.ocrText.lower().contains(trimmed),
      );
    }

    joinQuery
      ..addColumns([pageCountExpr])
      ..groupBy([_db.documents.id])
      ..orderBy([_sortOrdering(sortOrder, pageCountExpr)]);

    return joinQuery.watch().map((rows) => rows.map((row) {
          final doc = row.readTable(_db.documents);
          final count = row.read(pageCountExpr) ?? 0;
          return _mapDoc(doc, count);
        }).toList());
  }

  @override
  Stream<List<DocumentSummary>> watchTrashedDocuments() {
    final pageCountExpr = _db.documentPages.id.count();
    final joinQuery = _db.select(_db.documents).join([
      leftOuterJoin(
        _db.documentPages,
        _db.documentPages.documentId.equalsExp(_db.documents.id),
      ),
    ])
      ..where(_db.documents.deletedAt.isNotNull())
      ..addColumns([pageCountExpr])
      ..groupBy([_db.documents.id])
      ..orderBy([OrderingTerm.desc(_db.documents.deletedAt)]);

    return joinQuery.watch().map((rows) => rows.map((row) {
          final doc = row.readTable(_db.documents);
          final count = row.read(pageCountExpr) ?? 0;
          return _mapDoc(doc, count);
        }).toList());
  }

  @override
  Future<List<DocumentSummary>> getAllDocuments({
    bool includeTrashed = true,
  }) async {
    final pageCountExpr = _db.documentPages.id.count();
    final joinQuery = _db.select(_db.documents).join([
      leftOuterJoin(
        _db.documentPages,
        _db.documentPages.documentId.equalsExp(_db.documents.id),
      ),
    ]);
    if (!includeTrashed) {
      joinQuery.where(_db.documents.deletedAt.isNull());
    }
    joinQuery
      ..addColumns([pageCountExpr])
      ..groupBy([_db.documents.id])
      ..orderBy([OrderingTerm.desc(_db.documents.updatedAt)]);

    final rows = await joinQuery.get();
    return rows.map((row) {
      final doc = row.readTable(_db.documents);
      final count = row.read(pageCountExpr) ?? 0;
      return _mapDoc(doc, count);
    }).toList();
  }

  @override
  Stream<DocumentSummary?> watchDocumentById(String documentId) {
    final pageCountExpr = _db.documentPages.id.count();
    final joinQuery = _db.select(_db.documents).join([
      leftOuterJoin(
        _db.documentPages,
        _db.documentPages.documentId.equalsExp(_db.documents.id),
      ),
    ])
      ..where(_db.documents.id.equals(documentId))
      ..addColumns([pageCountExpr])
      ..groupBy([_db.documents.id]);

    return joinQuery.watchSingleOrNull().map((row) {
      if (row == null) return null;
      final doc = row.readTable(_db.documents);
      final count = row.read(pageCountExpr) ?? 0;
      return _mapDoc(doc, count);
    });
  }

  @override
  Stream<List<DocumentPageItem>> watchPages(String documentId) {
    final query = _db.select(_db.documentPages)
      ..where((t) => t.documentId.equals(documentId))
      ..orderBy([(t) => OrderingTerm.asc(t.orderIndex)]);
    return query.watch().map((rows) => rows.map(_mapPage).toList());
  }

  @override
  Future<List<DocumentPageItem>> getPages(String documentId) async {
    final query = _db.select(_db.documentPages)
      ..where((t) => t.documentId.equals(documentId))
      ..orderBy([(t) => OrderingTerm.asc(t.orderIndex)]);
    final rows = await query.get();
    return rows.map(_mapPage).toList();
  }

  @override
  Future<String> createDocumentWithPages({
    required String documentId,
    required String title,
    required List<NewPageInput> pages,
    String? folderId,
  }) async {
    final now = DateTime.now();
    final cover = pages.isNotEmpty ? pages.first.thumbnailPath : null;

    await _db.transaction(() async {
      await _db.into(_db.documents).insert(
            DocumentsCompanion.insert(
              id: documentId,
              title: title.trim().isEmpty ? 'Tài liệu mới' : title.trim(),
              folderId: Value(folderId),
              createdAt: now,
              updatedAt: now,
              coverThumbnailPath: Value(cover),
            ),
          );

      for (var i = 0; i < pages.length; i++) {
        final page = pages[i];
        await _db.into(_db.documentPages).insert(
              DocumentPagesCompanion.insert(
                id: page.id,
                documentId: documentId,
                orderIndex: i,
                originalImagePath: page.originalImagePath,
                preCropImagePath: Value(page.preCropImagePath),
                thumbnailPath: page.thumbnailPath,
                filterType: Value(page.filterType.name),
                brightness: Value(page.brightness),
                contrast: Value(page.contrast),
                rotationQuarterTurns: Value(page.rotationQuarterTurns),
                overlaysJson: Value(page.overlaysJson),
                ocrText: Value(page.ocrText),
                createdAt: now,
              ),
            );
      }
    });

    return documentId;
  }

  @override
  Future<void> appendPages({
    required String documentId,
    required List<NewPageInput> newPages,
  }) async {
    if (newPages.isEmpty) return;
    final now = DateTime.now();

    await _db.transaction(() async {
      final existing = await getPages(documentId);
      final startIndex = existing.length;

      for (var i = 0; i < newPages.length; i++) {
        final page = newPages[i];
        await _db.into(_db.documentPages).insert(
              DocumentPagesCompanion.insert(
                id: page.id,
                documentId: documentId,
                orderIndex: startIndex + i,
                originalImagePath: page.originalImagePath,
                preCropImagePath: Value(page.preCropImagePath),
                thumbnailPath: page.thumbnailPath,
                filterType: Value(page.filterType.name),
                brightness: Value(page.brightness),
                contrast: Value(page.contrast),
                rotationQuarterTurns: Value(page.rotationQuarterTurns),
                overlaysJson: Value(page.overlaysJson),
                ocrText: Value(page.ocrText),
                createdAt: now,
              ),
            );
      }

      final coverThumb = existing.isNotEmpty
          ? existing.first.thumbnailPath
          : newPages.first.thumbnailPath;
      await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
          .write(
        DocumentsCompanion(
          updatedAt: Value(now),
          coverThumbnailPath: Value(coverThumb),
        ),
      );
    });
  }

  @override
  Future<void> renameDocument(String documentId, String newTitle) async {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(
      DocumentsCompanion(
        title: Value(trimmed),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<void> moveDocumentToFolder(String documentId, String? folderId) async {
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(
      DocumentsCompanion(
        folderId: Value(folderId),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<void> updateLastExportedPdf(String documentId, String pdfPath) async {
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(
      DocumentsCompanion(
        lastExportedPdfPath: Value(pdfPath),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<String> mergeDocuments({
    required List<String> sourceDocumentIds,
    required String newTitle,
    String? folderId,
    bool deleteOriginals = false,
  }) async {
    if (sourceDocumentIds.length < 2) {
      throw ArgumentError('Cần chọn ít nhất 2 tài liệu để gộp.');
    }

    final newDocId = _uuid.v4();
    final newPages = <NewPageInput>[];

    for (final srcDocId in sourceDocumentIds) {
      final srcPages = await getPages(srcDocId);
      for (final srcPage in srcPages) {
        final newPageId = _uuid.v4();
        final origPath = await _storage.copyOriginalImage(
          documentId: newDocId,
          pageId: newPageId,
          sourcePath: srcPage.originalImagePath,
        );
        String? preCropPath;
        if (srcPage.preCropImagePath != null &&
            await FileStorageService.fileExistsWithContent(
              srcPage.preCropImagePath!,
            )) {
          preCropPath = await _storage.savePreCropCopy(
            documentId: newDocId,
            pageId: newPageId,
            sourcePath: srcPage.preCropImagePath!,
          );
        }
        final thumbPath = await _storage.createThumbnail(
          documentId: newDocId,
          pageId: newPageId,
          originalPath: origPath,
          params: srcPage.toProcessParams(),
        );
        newPages.add(
          NewPageInput(
            id: newPageId,
            originalImagePath: origPath,
            preCropImagePath: preCropPath,
            thumbnailPath: thumbPath,
            filterType: srcPage.filterType,
            brightness: srcPage.brightness,
            contrast: srcPage.contrast,
            rotationQuarterTurns: srcPage.rotationQuarterTurns,
            overlaysJson: srcPage.overlaysJson,
            ocrText: srcPage.ocrText,
          ),
        );
      }
    }

    await createDocumentWithPages(
      documentId: newDocId,
      title: newTitle,
      pages: newPages,
      folderId: folderId,
    );

    if (deleteOriginals) {
      for (final srcDocId in sourceDocumentIds) {
        await deleteDocument(srcDocId);
      }
    }

    return newDocId;
  }

  // ---------------------------------------------------------------------------
  // Soft delete / Trash
  // ---------------------------------------------------------------------------

  @override
  Future<void> moveToTrash(String documentId) async {
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(
      DocumentsCompanion(
        deletedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<void> restoreFromTrash(String documentId) async {
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(
      DocumentsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<void> deleteDocument(String documentId) async {
    await (_db.delete(_db.documents)..where((t) => t.id.equals(documentId)))
        .go();
    await _storage.deleteDocumentDirectory(documentId);
  }

  @override
  Future<int> emptyTrash() async {
    final trashed = await (_db.select(_db.documents)
          ..where((t) => t.deletedAt.isNotNull()))
        .get();
    for (final doc in trashed) {
      await deleteDocument(doc.id);
    }
    return trashed.length;
  }

  @override
  Future<int> purgeExpiredTrash({
    Duration maxAge = const Duration(days: 30),
  }) async {
    final cutoff = DateTime.now().subtract(maxAge);
    final expired = await (_db.select(_db.documents)
          ..where(
            (t) =>
                t.deletedAt.isNotNull() &
                t.deletedAt.isSmallerOrEqualValue(cutoff),
          ))
        .get();
    for (final doc in expired) {
      await deleteDocument(doc.id);
    }
    return expired.length;
  }

  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  @override
  Future<void> reorderPages(
    String documentId,
    List<String> orderedPageIds,
  ) async {
    if (orderedPageIds.isEmpty) return;
    final now = DateTime.now();

    await _db.transaction(() async {
      for (var i = 0; i < orderedPageIds.length; i++) {
        await (_db.update(_db.documentPages)
              ..where((t) => t.id.equals(orderedPageIds[i])))
            .write(DocumentPagesCompanion(orderIndex: Value(i)));
      }

      final firstPage = await (_db.select(_db.documentPages)
            ..where((t) => t.id.equals(orderedPageIds.first)))
          .getSingleOrNull();

      await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
          .write(
        DocumentsCompanion(
          updatedAt: Value(now),
          coverThumbnailPath: Value(firstPage?.thumbnailPath),
        ),
      );
    });
  }

  @override
  Future<void> updatePageRotation({
    required String documentId,
    required String pageId,
    required int rotationQuarterTurns,
    String? thumbnailPath,
  }) async {
    final normalized = ((rotationQuarterTurns % 4) + 4) % 4;
    await _db.transaction(() async {
      final companion = DocumentPagesCompanion(
        rotationQuarterTurns: Value(normalized),
        thumbnailPath:
            thumbnailPath != null ? Value(thumbnailPath) : const Value.absent(),
      );
      await (_db.update(_db.documentPages)..where((t) => t.id.equals(pageId)))
          .write(companion);
      await _syncCoverIfFirstPage(documentId, pageId, thumbnailPath);
    });
  }

  @override
  Future<void> updatePageFilter({
    required String documentId,
    required String pageId,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
    String? processedImagePath,
    String? thumbnailPath,
  }) async {
    await _db.transaction(() async {
      await (_db.update(_db.documentPages)..where((t) => t.id.equals(pageId)))
          .write(
        DocumentPagesCompanion(
          filterType: Value(filterType.name),
          brightness: Value(brightness.clamp(-0.4, 0.4)),
          contrast: Value(contrast.clamp(0.7, 1.8)),
          processedImagePath: Value(processedImagePath),
          thumbnailPath: thumbnailPath != null
              ? Value(thumbnailPath)
              : const Value.absent(),
        ),
      );
      await _syncCoverIfFirstPage(documentId, pageId, thumbnailPath);
    });
  }

  @override
  Future<void> updatePageImage({
    required String documentId,
    required String pageId,
    required String originalImagePath,
    required String thumbnailPath,
    String? preCropImagePath,
    String? processedImagePath,
  }) async {
    await _db.transaction(() async {
      await (_db.update(_db.documentPages)..where((t) => t.id.equals(pageId)))
          .write(
        DocumentPagesCompanion(
          originalImagePath: Value(originalImagePath),
          thumbnailPath: Value(thumbnailPath),
          preCropImagePath: preCropImagePath != null
              ? Value(preCropImagePath)
              : const Value.absent(),
          processedImagePath: Value(processedImagePath),
        ),
      );
      await _syncCoverIfFirstPage(documentId, pageId, thumbnailPath);
    });
  }

  @override
  Future<void> updatePageOverlays({
    required String documentId,
    required String pageId,
    required String? overlaysJson,
  }) async {
    await _db.transaction(() async {
      await (_db.update(_db.documentPages)..where((t) => t.id.equals(pageId)))
          .write(
        DocumentPagesCompanion(overlaysJson: Value(overlaysJson)),
      );
      await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
          .write(DocumentsCompanion(updatedAt: Value(DateTime.now())));
    });
  }

  @override
  Future<void> updatePageOcrText({
    required String documentId,
    required String pageId,
    required String ocrText,
  }) async {
    await (_db.update(_db.documentPages)..where((t) => t.id.equals(pageId)))
        .write(DocumentPagesCompanion(ocrText: Value(ocrText)));
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(DocumentsCompanion(updatedAt: Value(DateTime.now())));
  }

  Future<void> _syncCoverIfFirstPage(
    String documentId,
    String pageId,
    String? newThumbPath,
  ) async {
    final now = DateTime.now();
    if (newThumbPath != null) {
      final first = await (_db.select(_db.documentPages)
            ..where((t) => t.documentId.equals(documentId))
            ..orderBy([(t) => OrderingTerm.asc(t.orderIndex)])
            ..limit(1))
          .getSingleOrNull();
      if (first != null && first.id == pageId) {
        await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
            .write(
          DocumentsCompanion(
            coverThumbnailPath: Value(newThumbPath),
            updatedAt: Value(now),
          ),
        );
        return;
      }
    }
    await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
        .write(DocumentsCompanion(updatedAt: Value(now)));
  }

  @override
  Future<void> deletePage({
    required String documentId,
    required String pageId,
  }) async {
    DocumentPage? deleted;

    await _db.transaction(() async {
      deleted = await (_db.select(_db.documentPages)
            ..where((t) => t.id.equals(pageId)))
          .getSingleOrNull();
      if (deleted == null) return;

      await (_db.delete(_db.documentPages)..where((t) => t.id.equals(pageId)))
          .go();

      final remaining = await (_db.select(_db.documentPages)
            ..where((t) => t.documentId.equals(documentId))
            ..orderBy([(t) => OrderingTerm.asc(t.orderIndex)]))
          .get();

      for (var i = 0; i < remaining.length; i++) {
        if (remaining[i].orderIndex != i) {
          await (_db.update(_db.documentPages)
                ..where((t) => t.id.equals(remaining[i].id)))
              .write(DocumentPagesCompanion(orderIndex: Value(i)));
        }
      }

      await (_db.update(_db.documents)..where((t) => t.id.equals(documentId)))
          .write(
        DocumentsCompanion(
          coverThumbnailPath: Value(
            remaining.isNotEmpty ? remaining.first.thumbnailPath : null,
          ),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });

    if (deleted != null) {
      await _storage.deletePageFiles(
        originalPath: deleted!.originalImagePath,
        preCropPath: deleted!.preCropImagePath,
        thumbnailPath: deleted!.thumbnailPath,
        processedPath: deleted!.processedImagePath,
      );
    }
  }

  OrderingTerm _sortOrdering(
    DocumentSortOrder order,
    Expression<int> pageCountExpr,
  ) {
    return switch (order) {
      DocumentSortOrder.newest => OrderingTerm.desc(_db.documents.updatedAt),
      DocumentSortOrder.oldest => OrderingTerm.asc(_db.documents.updatedAt),
      DocumentSortOrder.titleAsc => OrderingTerm.asc(_db.documents.title),
      DocumentSortOrder.pageCountDesc => OrderingTerm.desc(pageCountExpr),
    };
  }

  FolderItem _mapFolder(Folder r) => FolderItem(
        id: r.id,
        name: r.name,
        colorHex: r.colorHex,
        createdAt: r.createdAt,
      );

  DocumentSummary _mapDoc(Document doc, int count) => DocumentSummary(
        id: doc.id,
        title: doc.title,
        folderId: doc.folderId,
        createdAt: doc.createdAt,
        updatedAt: doc.updatedAt,
        coverThumbnailPath: doc.coverThumbnailPath,
        lastExportedPdfPath: doc.lastExportedPdfPath,
        pageCount: count,
        deletedAt: doc.deletedAt,
      );

  DocumentPageItem _mapPage(DocumentPage row) => DocumentPageItem(
        id: row.id,
        documentId: row.documentId,
        orderIndex: row.orderIndex,
        originalImagePath: row.originalImagePath,
        preCropImagePath: row.preCropImagePath,
        processedImagePath: row.processedImagePath,
        thumbnailPath: row.thumbnailPath,
        filterType: DocumentFilterType.fromName(row.filterType),
        brightness: row.brightness,
        contrast: row.contrast,
        rotationQuarterTurns: row.rotationQuarterTurns,
        overlaysJson: row.overlaysJson,
        ocrText: row.ocrText,
        createdAt: row.createdAt,
      );
}
