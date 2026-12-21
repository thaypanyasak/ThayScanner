import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';

/// Abstraction over platform document scanning (VisionKit on iOS).
/// Enables unit testing without camera hardware.
abstract interface class DocumentScannerService {
  Future<AppResult<List<String>>> scanFromCamera({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  });

  Future<AppResult<List<String>>> importFromGallery({
    int maxPages = AppConstants.defaultMaxPagesPerScan,
  });
}
