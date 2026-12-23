/// Central constants for SmartScan storage, rendering, and defaults.
final class AppConstants {
  AppConstants._();

  static const String appName = 'SmartScan';
  static const String storageRootFolder = 'scanner_data';

  static const String originalsDir = 'originals';
  static const String processedDir = 'processed';
  static const String thumbnailsDir = 'thumbnails';
  static const String exportsDir = 'exports';

  /// Thumbnail max edge size in pixels for Home & Editor grids.
  static const int thumbnailMaxDimension = 320;
  static const int thumbnailJpegQuality = 75;

  /// Preview cache max edge size (sharp on Retina displays without blowing RAM).
  static const int previewMaxDimension = 1800;
  static const int previewJpegQuality = 88;

  /// Small filter chip thumbnail max edge.
  static const int filterPreviewMaxDimension = 140;

  /// Max pages allowed per single scan/import session.
  static const int defaultMaxPagesPerScan = 50;

  /// Default folder colors matching docs/design/MASTER.md.
  static const List<String> folderPaletteHex = <String>[
    '#5B7CFA', // Periwinkle Blue
    '#34C7A9', // Mint Green
    '#8B5CF6', // Soft Violet
    '#F59E0B', // Warm Amber
    '#FF8BA7', // Blush Pink
    '#64748B', // Slate Gray
  ];
}
