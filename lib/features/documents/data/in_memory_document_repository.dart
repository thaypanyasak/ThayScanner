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

  List<FolderItem> _sortedFolders() {
    final copy = [..._folders]..sort((a, b) => a.name.compareTo(b.name));
    return copy;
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
  }) async* {
    yield _filterDocs(query, folderId);
    await for (final _ in _docsController.stream) {
      yield _filterDocs(query, folderId);
    }
  }

  List<DocumentSummary> _filterDocs(String query, String? folderId) {
    final q = query.trim().toLowerCase();
    final items = _docs.values
        .where((d) {
          if (folderId != null && folderId.isNotEmpty && d.folderId != folderId) {
            return false;
          }
          if (q.isNotEmpty && !d.title.toLowerCase().contains(q)) {
            return false;
          }
          return true;
        })
        .map(_toSummary)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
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
  Future<List<DocumentPageItem>> getPages(String documentId) async {
    return List.unmodifiable(_pages[documentId] ?? const []);
  }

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
          processedImagePath: null,
          thumbnailPath: pages[i].thumbnailPath,
          filterType: pages[i].filterType,
          brightness: 0.0,
          contrast: 1.0,
          rotationQuarterTurns: 0,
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
          processedImagePath: null,
          thumbnailPath: newPages[i].thumbnailPath,
          filterType: newPages[i].filterType,
          brightness: 0.0,
          contrast: 1.0,
          rotationQuarterTurns: 0,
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
        reordered.add(
          DocumentPageItem(
            id: item.id,
            documentId: item.documentId,
            orderIndex: i,
            originalImagePath: item.originalImagePath,
            processedImagePath: item.processedImagePath,
            thumbnailPath: item.thumbnailPath,
            filterType: item.filterType,
            brightness: item.brightness,
            contrast: item.contrast,
            rotationQuarterTurns: item.rotationQuarterTurns,
            createdAt: item.createdAt,
          ),
        );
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
  }) async {
    final list = _pages[documentId];
    if (list == null) return;
    final normalized = ((rotationQuarterTurns % 4) + 4) % 4;
    _pages[documentId] = [
      for (final p in list)
        if (p.id == pageId)
          DocumentPageItem(
            id: p.id,
            documentId: p.documentId,
            orderIndex: p.orderIndex,
            originalImagePath: p.originalImagePath,
            processedImagePath: p.processedImagePath,
            thumbnailPath: p.thumbnailPath,
            filterType: p.filterType,
            brightness: p.brightness,
            contrast: p.contrast,
            rotationQuarterTurns: normalized,
            createdAt: p.createdAt,
          )
        else
          p,
    ];
    _docs[documentId] = _docs[documentId]?.copyWith(updatedAt: DateTime.now()) ??
        _docs[documentId]!;
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<void> updatePageFilter({
    required String documentId,
    required String pageId,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
    String? processedImagePath,
  }) async {
    final list = _pages[documentId];
    if (list == null) return;
    _pages[documentId] = [
      for (final p in list)
        if (p.id == pageId)
          DocumentPageItem(
            id: p.id,
            documentId: p.documentId,
            orderIndex: p.orderIndex,
            originalImagePath: p.originalImagePath,
            processedImagePath: processedImagePath,
            thumbnailPath: p.thumbnailPath,
            filterType: filterType,
            brightness: brightness.clamp(-0.4, 0.4),
            contrast: contrast.clamp(0.7, 1.8),
            rotationQuarterTurns: p.rotationQuarterTurns,
            createdAt: p.createdAt,
          )
        else
          p,
    ];
    final doc = _docs[documentId];
    if (doc != null) {
      _docs[documentId] = doc.copyWith(updatedAt: DateTime.now());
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
        remaining.add(
          DocumentPageItem(
            id: p.id,
            documentId: p.documentId,
            orderIndex: remaining.length,
            originalImagePath: p.originalImagePath,
            processedImagePath: p.processedImagePath,
            thumbnailPath: p.thumbnailPath,
            filterType: p.filterType,
            brightness: p.brightness,
            contrast: p.contrast,
            rotationQuarterTurns: p.rotationQuarterTurns,
            createdAt: p.createdAt,
          ),
        );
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
        thumbnailPath: removed.thumbnailPath,
        processedPath: removed.processedImagePath,
      );
    }
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  @override
  Future<void> deleteDocument(String documentId) async {
    _docs.remove(documentId);
    _pages.remove(documentId);
    await _storage.deleteDocumentDirectory(documentId);
    _docsController.add(null);
    _pagesController.add(documentId);
  }

  DocumentSummary _toSummary(_StoredDoc d) {
    return DocumentSummary(
      id: d.id,
      title: d.title,
      folderId: d.folderId,
      createdAt: d.createdAt,
      updatedAt: d.updatedAt,
      coverThumbnailPath: d.coverThumbnailPath,
      lastExportedPdfPath: d.lastExportedPdfPath,
      pageCount: _pages[d.id]?.length ?? 0,
    );
  }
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
  });

  final String id;
  final String title;
  final String? folderId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? coverThumbnailPath;
  final String? lastExportedPdfPath;

  _StoredDoc copyWith({
    String? title,
    String? folderId,
    bool clearFolder = false,
    DateTime? updatedAt,
    String? coverThumbnailPath,
    bool clearCover = false,
    String? lastExportedPdfPath,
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
    );
  }
}
