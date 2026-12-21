import '../../../core/services/image_filter_service.dart';
import '../domain/document_models.dart';

/// Shared repository interface implemented by Drift (iOS/Android) and
/// InMemoryDocumentRepository (Chrome web preview).
abstract interface class DocumentRepositoryContract {
  // Folders
  Stream<List<FolderItem>> watchFolders();
  Future<List<FolderItem>> getAllFolders();
  Future<FolderItem> createFolder({
    required String name,
    required String colorHex,
  });
  Future<void> updateFolder({
    required String folderId,
    required String name,
    required String colorHex,
  });
  Future<void> deleteFolder(String folderId);

  // Documents (active + trash)
  Stream<List<DocumentSummary>> watchDocuments({
    String query = '',
    String? folderId,
    DocumentSortOrder sortOrder = DocumentSortOrder.newest,
  });
  Stream<List<DocumentSummary>> watchTrashedDocuments();
  Future<List<DocumentSummary>> getAllDocuments({bool includeTrashed = true});
  Stream<DocumentSummary?> watchDocumentById(String documentId);
  Stream<List<DocumentPageItem>> watchPages(String documentId);
  Future<List<DocumentPageItem>> getPages(String documentId);

  Future<String> createDocumentWithPages({
    required String documentId,
    required String title,
    required List<NewPageInput> pages,
    String? folderId,
  });
  Future<void> appendPages({
    required String documentId,
    required List<NewPageInput> newPages,
  });
  Future<void> renameDocument(String documentId, String newTitle);
  Future<void> moveDocumentToFolder(String documentId, String? folderId);
  Future<void> updateLastExportedPdf(String documentId, String pdfPath);

  /// Merges [sourceDocumentIds] in order into a new document, copying page
  /// metadata and files cleanly. Optionally deletes source documents.
  Future<String> mergeDocuments({
    required List<String> sourceDocumentIds,
    required String newTitle,
    String? folderId,
    bool deleteOriginals = false,
  });

  // Soft delete / Trash
  Future<void> moveToTrash(String documentId);
  Future<void> restoreFromTrash(String documentId);
  Future<void> deleteDocument(String documentId);
  Future<int> emptyTrash();
  Future<int> purgeExpiredTrash({Duration maxAge = const Duration(days: 30)});

  // Pages
  Future<void> reorderPages(String documentId, List<String> orderedPageIds);
  Future<void> updatePageRotation({
    required String documentId,
    required String pageId,
    required int rotationQuarterTurns,
    String? thumbnailPath,
  });
  Future<void> updatePageFilter({
    required String documentId,
    required String pageId,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
    String? processedImagePath,
    String? thumbnailPath,
  });
  Future<void> updatePageImage({
    required String documentId,
    required String pageId,
    required String originalImagePath,
    required String thumbnailPath,
    String? preCropImagePath,
    String? processedImagePath,
  });
  Future<void> updatePageOverlays({
    required String documentId,
    required String pageId,
    required String? overlaysJson,
  });
  Future<void> updatePageOcrText({
    required String documentId,
    required String pageId,
    required String ocrText,
  });
  Future<void> deletePage({
    required String documentId,
    required String pageId,
  });
}
