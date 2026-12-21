import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/core_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../domain/document_models.dart';

final searchQueryProvider = StateProvider<String>((ref) => '');
final selectedFolderIdProvider = StateProvider<String?>((ref) => null);
final isGridViewProvider = StateProvider<bool>((ref) => true);

final foldersStreamProvider = StreamProvider<List<FolderItem>>((ref) {
  return ref.watch(documentRepositoryProvider).watchFolders();
});

final documentsStreamProvider = StreamProvider<List<DocumentSummary>>((ref) {
  final query = ref.watch(searchQueryProvider);
  final folderId = ref.watch(selectedFolderIdProvider);
  final sortOrder = ref.watch(
    settingsControllerProvider.select((s) => s.sortOrder),
  );
  return ref.watch(documentRepositoryProvider).watchDocuments(
        query: query,
        folderId: folderId,
        sortOrder: sortOrder,
      );
});

final trashedDocumentsProvider = StreamProvider<List<DocumentSummary>>((ref) {
  return ref.watch(documentRepositoryProvider).watchTrashedDocuments();
});

final documentByIdProvider =
    StreamProvider.family<DocumentSummary?, String>((ref, documentId) {
  return ref.watch(documentRepositoryProvider).watchDocumentById(documentId);
});

final documentPagesProvider =
    StreamProvider.family<List<DocumentPageItem>, String>((ref, documentId) {
  return ref.watch(documentRepositoryProvider).watchPages(documentId);
});
