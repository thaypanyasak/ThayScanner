import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../domain/document_models.dart';
import 'document_repository_contract.dart';

/// Pure-Dart in-memory repository used only on Web (Chrome preview).
class InMemoryDocumentRepository implements DocumentRepositoryContract {
  InMemoryDocumentRepository({
    required FileStorageService storage,
    Uuid? uuid,
  })  : _storage = storage,
        _uuid = uuid ?? const Uuid();

  final FileStorageService _storage;
  final Uuid _uuid;

  final List<FolderItem> _folders = [];
  final Map<String, _StoredDoc> _docs = {};
  final Map<String, List<DocumentPageItem>> _pages = {};

  final _foldersController = StreamController<List<FolderItem>>.broadcast();
  final _docsController = StreamController<void>.broadcast();
  final _pagesController = StreamController<String>.broadcast();

  @override
  Stream<List<FolderItem>> watchFolders() async* {
    yield _sortedFolders();
    await for (final list in _foldersController.stream) {
      yield list;
    }
  }

  @override
  Future<List<FolderItem>> getAllFolders() async => _sortedFolders();

  List<FolderItem> _sortedFolders() =>
      [..._folders]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<FolderItem> createFolder({
    required String name,
    required String colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Tên thư mục không được để trống.');
    }
    final item = FolderItem(
      id: _uuid.v4(),
      name: trimmed,
      colorHex: colorHex,
      createdAt: DateTime.now(),
    );
    _folders.add(item);
    _foldersController.add(_sortedFolders());
    return item;
  }

  @override
  Future<void> updateFolder({
    required String folderId,
    required String name,
    required String colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final idx = _folders.indexWhere((f) => f.id == folderId);
    if (idx < 0) return;
    _folders[idx] = FolderItem(
      id: folderId,
      name: trimmed,
      colorHex: colorHex,
      createdAt: _folders[idx].createdAt,
    );
    _foldersController.add(_sortedFolders());
  }

  @override
  Future<void> deleteFolder(String folderId) async {
    _folders.removeWhere((f) => f.id == folderId);
    for (final entry in _docs.entries) {
      if (entry.value.folderId == folderId) {
        _docs[entry.key] = entry.value.copyWith(clearFolder: true);
      }
    }
    _foldersController.add(_sortedFolders());
    _docsController.add(null);
  }

  @override
  Stream<List<DocumentSummary>> watchDocuments({
    String query = '',
    String? folderId,
    DocumentSortOrder sortOrder = DocumentSortOrder.newest,
  }) async* {
    yield _filterDocs(query, folderId, sortOrder);
    await for (final _ in _docsController.stream) {
      yield _filterDocs(query, folderId, sortOrder);
    }
  }

  @override
  Stream<List<DocumentSummary>> watchTrashedDocuments() async* {
    yield _trashedDocs();
    await for (final _ in _docsController.stream) {
      yield _trashedDocs();
    }
  }

  @override
  Future<List<DocumentSummary>> getAllDocuments({
    bool includeTrashed = true,
  }) async {
    return _docs.values
        .where((d) => includeTrashed || d.deletedAt == null)
        .map(_toSummary)
        .toList();
  }

  List<DocumentSummary> _trashedDocs() => _docs.values
      .where((d) => d.deletedAt != null)
      .map(_toSummary)
      .toList()
    ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));

  List<DocumentSummary> _filterDocs(
    String query,
    String? folderId,
    DocumentSortOrder sortOrder,
  ) {
    final q = query.trim().toLowerCase();
    final items = _docs.values
        .where((d) {
          if (d.deletedAt != null) return false;
          if (folderId != null && folderId.isNotEmpty && d.folderId != folderId) {
            return false;
          }
          if (q.isNotEmpty) {
            final titleMatch = d.title.toLowerCase().contains(q);
            final ocrMatch = (_pages[d.id] ?? const []).any(
              (p) => (p.ocrText ?? '').toLowerCase().contains(q),
            );
            if (!titleMatch && !ocrMatch) return false;
          }
          return true;
        })
        .map(_toSummary)
        .toList();

    items.sort((a, b) => switch (sortOrder) {
          DocumentSortOrder.newest => b.updatedAt.compareTo(a.updatedAt),
          DocumentSortOrder.oldest => a.updatedAt.compareTo(b.updatedAt),
          DocumentSortOrder.titleAsc => a.title.compareTo(b.title),
          DocumentSortOrder.pageCountDesc => b.pageCount.compareTo(a.pageCount),
        });
    return items;
  }

  @override
  Stream<DocumentSummary?> watchDocumentById(String documentId) async* {
    yield _docs[documentId] == null ? null : _toSummary(_docs[documentId]!);
    await for (final _ in _docsController.stream) {
      final doc = _docs[documentId];
      yield doc == null ? null : _toSummary(doc);
    }
  }

  @override
  Stream<List<DocumentPageItem>> watchPages(String documentId) async* {
    yield List.unmodifiable(_pages[documentId] ?? const []);
    await for (final changedId in _pagesController.stream) {
      if (changedId == documentId) {
        yield List.unmodifiable(_pages[documentId] ?? const []);
      }
    }
  }

  @override
  Future<List<DocumentPageItem>> getPages(String documentId) async =>
      List.unmodifiable(_pages[documentId] ?? const []);

  @override
  Future<String> createDocumentWithPages({
    required String documentId,
    required String title,
    required List<NewPageInput> pages,
    String? folderId,
  }) async {
    final now = DateTime.now();
    _docs[documentId] = _StoredDoc(
      id: documentId,
      title: title.trim().isEmpty ? 'Tài liệu mới' : title.trim(),
      folderId: folderId,
      createdAt: now,
      updatedAt: now,
      coverThumbnailPath: pages.isNotEmpty ? pages.first.thumbnailPath : null,
    );
    _pages[documentId] = [
      for (var i = 0; i < pages.length; i++)
        DocumentPageItem(
          id: pages[i].id,
          documentId: documentId,
          orderIndex: i,
          originalImagePath: pages[i].originalImagePath,
          preCropImagePath: pages[i].preCropImagePath,
          processedImagePath: null,
          thumbnailPath: pages[i].thumbnailPath,
          filterType: pages[i].filterType,
          brightness: pages[i].brightness,
          contrast: pages[i].contrast,
          rotationQuarterTurns: pages[i].rotationQuarterTurns,
          overlaysJson: pages[i].overlaysJson,
          ocrText: pages[i].ocrText,
          createdAt: now,
        ),
    ];
    _docsController.add(null);
    _pagesController.add(documentId);
    return documentId;
  }

  @override
  Future<void> appendPages({
    required String documentId,
    required List<NewPageInput> newPages,
  }) async {
    if (newPages.isEmpty) return;
    final now = DateTime.now();
    final existing = [...(_pages[documentId] ?? const <DocumentPageItem>[])];
    final start = existing.length;
    for (var i = 0; i < newPages.length; i++) {
      existing.add(
        DocumentPageItem(
          id: newPages[i].id,
          documentId: documentId,
          orderIndex: start + i,
          originalImagePath: newPages[i].originalImagePath,
          preCropImagePath: newPages[i].preCropImagePath,
          processedImagePath: null,
          thumbnailPath: newPages[i].thumbnailPath,
          filterType: newPages[i].filterType,
          brightness: newPages[i].brightness,
          contrast: newPages[i].contrast,
          rotationQuarterTurns: newPages[i].rotationQuarterTurns,
          overlaysJson: newPages[i].overlaysJson,
          ocrText: newPages[i].ocrText,
          createdAt: now,
        ),
      );
    }
    _pages[documentId] = existing;
    final doc = _docs[documentId];
    if (doc != null) {
      _docs[documentId] = doc.copyWith(
        updatedAt: now,
        coverThumbnailPath: existing.first.thumbnailPath,
      );
    }
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<void> renameDocument(String documentId, String newTitle) async {
    final trimmed = newTitle.trim();
    final doc = _docs[documentId];
    if (trimmed.isEmpty || doc == null) return;
    _docs[documentId] = doc.copyWith(title: trimmed, updatedAt: DateTime.now());
    _docsController.add(null);
  }

  @override
  Future<void> moveDocumentToFolder(String documentId, String? folderId) async {
    final doc = _docs[documentId];
    if (doc == null) return;
    _docs[documentId] = doc.copyWith(
      folderId: folderId,
      clearFolder: folderId == null,
      updatedAt: DateTime.now(),
    );
    _docsController.add(null);
  }

  @override
  Future<void> updateLastExportedPdf(String documentId, String pdfPath) async {
    final doc = _docs[documentId];
    if (doc == null) return;
    _docs[documentId] = doc.copyWith(
      lastExportedPdfPath: pdfPath,
      updatedAt: DateTime.now(),
    );
    _docsController.add(null);
  }

  @override
  Future<String> mergeDocuments({
    required List<String> sourceDocumentIds,
    required String newTitle,
    String? folderId,
    bool deleteOriginals = false,
  }) async {
    final newDocId = _uuid.v4();
    final newPages = <NewPageInput>[];
    for (final srcId in sourceDocumentIds) {
      for (final p in _pages[srcId] ?? const <DocumentPageItem>[]) {
        final newPageId = _uuid.v4();
        final orig = await _storage.copyOriginalImage(
          documentId: newDocId,
          pageId: newPageId,
          sourcePath: p.originalImagePath,
        );
        final thumb = await _storage.createThumbnail(
          documentId: newDocId,
          pageId: newPageId,
          originalPath: orig,
          params: p.toProcessParams(),
        );
        newPages.add(
          NewPageInput(
            id: newPageId,
            originalImagePath: orig,
            thumbnailPath: thumb,
            filterType: p.filterType,
            brightness: p.brightness,
            contrast: p.contrast,
            rotationQuarterTurns: p.rotationQuarterTurns,
            overlaysJson: p.overlaysJson,
            ocrText: p.ocrText,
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
      for (final srcId in sourceDocumentIds) {
        await deleteDocument(srcId);
      }
    }
    return newDocId;
  }

  @override
  Future<void> moveToTrash(String documentId) async {
    final doc = _docs[documentId];
    if (doc == null) return;
    _docs[documentId] = doc.copyWith(
      deletedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _docsController.add(null);
  }

  @override
  Future<void> restoreFromTrash(String documentId) async {
    final doc = _docs[documentId];
    if (doc == null) return;
    _docs[documentId] = doc.copyWith(
      clearDeleted: true,
      updatedAt: DateTime.now(),
    );
    _docsController.add(null);
  }

  @override
  Future<void> deleteDocument(String documentId) async {
    _docs.remove(documentId);
    _pages.remove(documentId);
    await _storage.deleteDocumentDirectory(documentId);
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<int> emptyTrash() async {
    final ids = _docs.values
        .where((d) => d.deletedAt != null)
        .map((d) => d.id)
        .toList();
    for (final id in ids) {
      await deleteDocument(id);
    }
    return ids.length;
  }

  @override
  Future<int> purgeExpiredTrash({
    Duration maxAge = const Duration(days: 30),
  }) async {
    final cutoff = DateTime.now().subtract(maxAge);
    final ids = _docs.values
        .where((d) => d.deletedAt != null && !d.deletedAt!.isAfter(cutoff))
        .map((d) => d.id)
        .toList();
    for (final id in ids) {
      await deleteDocument(id);
    }
    return ids.length;
  }

  @override
  Future<void> reorderPages(
    String documentId,
    List<String> orderedPageIds,
  ) async {
    final list = _pages[documentId];
    if (list == null || orderedPageIds.isEmpty) return;
    final map = {for (final p in list) p.id: p};
    final reordered = <DocumentPageItem>[];
    for (var i = 0; i < orderedPageIds.length; i++) {
      final item = map[orderedPageIds[i]];
      if (item != null) {
        reordered.add(_copyPage(item, orderIndex: i));
      }
    }
    _pages[documentId] = reordered;
    final doc = _docs[documentId];
    if (doc != null && reordered.isNotEmpty) {
      _docs[documentId] = doc.copyWith(
        coverThumbnailPath: reordered.first.thumbnailPath,
        updatedAt: DateTime.now(),
      );
    }
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<void> updatePageRotation({
    required String documentId,
    required String pageId,
    required int rotationQuarterTurns,
    String? thumbnailPath,
  }) async {
    final normalized = ((rotationQuarterTurns % 4) + 4) % 4;
    _replacePage(
      documentId,
      pageId,
      (p) => _copyPage(
        p,
        rotationQuarterTurns: normalized,
        thumbnailPath: thumbnailPath,
      ),
      newThumbForCover: thumbnailPath,
    );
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
    _replacePage(
      documentId,
      pageId,
      (p) => _copyPage(
        p,
        filterType: filterType,
        brightness: brightness.clamp(-0.4, 0.4),
        contrast: contrast.clamp(0.7, 1.8),
        processedImagePath: processedImagePath,
        clearProcessed: processedImagePath == null,
        thumbnailPath: thumbnailPath,
      ),
      newThumbForCover: thumbnailPath,
    );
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
    _replacePage(
      documentId,
      pageId,
      (p) => _copyPage(
        p,
        originalImagePath: originalImagePath,
        thumbnailPath: thumbnailPath,
        preCropImagePath: preCropImagePath,
        processedImagePath: processedImagePath,
        clearProcessed: processedImagePath == null,
      ),
      newThumbForCover: thumbnailPath,
    );
  }

  @override
  Future<void> updatePageOverlays({
    required String documentId,
    required String pageId,
    required String? overlaysJson,
  }) async {
    _replacePage(
      documentId,
      pageId,
      (p) => _copyPage(p, overlaysJson: overlaysJson),
    );
  }

  @override
  Future<void> updatePageOcrText({
    required String documentId,
    required String pageId,
    required String ocrText,
  }) async {
    _replacePage(
      documentId,
      pageId,
      (p) => _copyPage(p, ocrText: ocrText),
    );
  }

  void _replacePage(
    String documentId,
    String pageId,
    DocumentPageItem Function(DocumentPageItem) update, {
    String? newThumbForCover,
  }) {
    final list = _pages[documentId];
    if (list == null) return;
    final updated = [for (final p in list) p.id == pageId ? update(p) : p];
    _pages[documentId] = updated;
    final doc = _docs[documentId];
    if (doc != null) {
      final isFirst = updated.isNotEmpty && updated.first.id == pageId;
      _docs[documentId] = doc.copyWith(
        updatedAt: DateTime.now(),
        coverThumbnailPath:
            (isFirst && newThumbForCover != null) ? newThumbForCover : null,
      );
    }
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<void> deletePage({
    required String documentId,
    required String pageId,
  }) async {
    final list = _pages[documentId];
    if (list == null) return;
    DocumentPageItem? removed;
    final remaining = <DocumentPageItem>[];
    for (final p in list) {
      if (p.id == pageId) {
        removed = p;
      } else {
        remaining.add(_copyPage(p, orderIndex: remaining.length));
      }
    }
    _pages[documentId] = remaining;
    final doc = _docs[documentId];
    if (doc != null) {
      _docs[documentId] = doc.copyWith(
        coverThumbnailPath:
            remaining.isNotEmpty ? remaining.first.thumbnailPath : null,
        clearCover: remaining.isEmpty,
        updatedAt: DateTime.now(),
      );
    }
    if (removed != null) {
      await _storage.deletePageFiles(
        originalPath: removed.originalImagePath,
        preCropPath: removed.preCropImagePath,
        thumbnailPath: removed.thumbnailPath,
        processedPath: removed.processedImagePath,
      );
    }
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  DocumentPageItem _copyPage(
    DocumentPageItem p, {
    int? orderIndex,
    String? originalImagePath,
    String? preCropImagePath,
    String? processedImagePath,
    bool clearProcessed = false,
    String? thumbnailPath,
    DocumentFilterType? filterType,
    double? brightness,
    double? contrast,
    int? rotationQuarterTurns,
    String? overlaysJson,
    String? ocrText,
  }) {
    return DocumentPageItem(
      id: p.id,
      documentId: p.documentId,
      orderIndex: orderIndex ?? p.orderIndex,
      originalImagePath: originalImagePath ?? p.originalImagePath,
      preCropImagePath: preCropImagePath ?? p.preCropImagePath,
      processedImagePath: clearProcessed
          ? null
          : (processedImagePath ?? p.processedImagePath),
      thumbnailPath: thumbnailPath ?? p.thumbnailPath,
      filterType: filterType ?? p.filterType,
      brightness: brightness ?? p.brightness,
      contrast: contrast ?? p.contrast,
      rotationQuarterTurns: rotationQuarterTurns ?? p.rotationQuarterTurns,
      overlaysJson: overlaysJson ?? p.overlaysJson,
      ocrText: ocrText ?? p.ocrText,
      createdAt: p.createdAt,
    );
  }

  DocumentSummary _toSummary(_StoredDoc d) => DocumentSummary(
        id: d.id,
        title: d.title,
        folderId: d.folderId,
        createdAt: d.createdAt,
        updatedAt: d.updatedAt,
        coverThumbnailPath: d.coverThumbnailPath,
        lastExportedPdfPath: d.lastExportedPdfPath,
        pageCount: _pages[d.id]?.length ?? 0,
        deletedAt: d.deletedAt,
      );
}

final class _StoredDoc {
  const _StoredDoc({
    required this.id,
    required this.title,
    required this.folderId,
    required this.createdAt,
    required this.updatedAt,
    this.coverThumbnailPath,
    this.lastExportedPdfPath,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String? folderId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? coverThumbnailPath;
  final String? lastExportedPdfPath;
  final DateTime? deletedAt;

  _StoredDoc copyWith({
    String? title,
    String? folderId,
    bool clearFolder = false,
    DateTime? updatedAt,
    String? coverThumbnailPath,
    bool clearCover = false,
    String? lastExportedPdfPath,
    DateTime? deletedAt,
    bool clearDeleted = false,
  }) {
    return _StoredDoc(
      id: id,
      title: title ?? this.title,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      coverThumbnailPath:
          clearCover ? null : (coverThumbnailPath ?? this.coverThumbnailPath),
      lastExportedPdfPath: lastExportedPdfPath ?? this.lastExportedPdfPath,
      deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
    );
  }
}
