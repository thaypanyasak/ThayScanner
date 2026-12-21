import '../../../core/services/image_filter_service.dart';
import '../domain/document_models.dart';

/// Shared repository interface implemented by Drift (iOS/Android) and
/// InMemoryDocumentRepository (Chrome web preview).
abstract interface class DocumentRepositoryContract {
  Stream<List<FolderItem>> watchFolders();
  Future<FolderItem> createFolder({
    required String name,
    required String colorHex,
  });
  Future<void> deleteFolder(String folderId);

  Stream<List<DocumentSummary>> watchDocuments({
    String query = '',
    String? folderId,
  });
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

  Future<void> reorderPages(String documentId, List<String> orderedPageIds);
  Future<void> updatePageRotation({
    required String documentId,
    required String pageId,
    required int rotationQuarterTurns,
  });
  Future<void> updatePageFilter({
    required String documentId,
    required String pageId,
    required DocumentFilterType filterType,
    required double brightness,
    required double contrast,
    String? processedImagePath,
  });
  Future<void> deletePage({
    required String documentId,
    required String pageId,
  });
  Future<void> deleteDocument(String documentId);
}
