import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/documents/data/document_repository_contract.dart';
import '../../features/documents/data/in_memory_document_repository.dart';
import 'file_storage_service.dart';
import 'image_filter_service.dart';

final fileStorageServiceProvider = Provider<FileStorageService>((ref) {
  return FileStorageService();
});

final imageFilterServiceProvider = Provider<ImageFilterService>((ref) {
  return const ImageFilterService();
});

final documentRepositoryProvider = Provider<DocumentRepositoryContract>((ref) {
  return InMemoryDocumentRepository(
    storage: ref.watch(fileStorageServiceProvider),
  );
});
