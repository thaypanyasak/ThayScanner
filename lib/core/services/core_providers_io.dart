import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/documents/data/app_database.dart';
import '../../features/documents/data/document_repository.dart';
import '../../features/documents/data/document_repository_contract.dart';
import 'file_storage_service.dart';
import 'image_filter_service.dart';

final fileStorageServiceProvider = Provider<FileStorageService>((ref) {
  return FileStorageService();
});

final imageFilterServiceProvider = Provider<ImageFilterService>((ref) {
  return const ImageFilterService();
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final documentRepositoryProvider = Provider<DocumentRepositoryContract>((ref) {
  return DocumentRepository(
    db: ref.watch(appDatabaseProvider),
    storage: ref.watch(fileStorageServiceProvider),
  );
});
