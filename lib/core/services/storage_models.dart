import 'package:flutter/foundation.dart';

/// Real disk breakdown shown in Settings → Quản lý dung lượng.
@immutable
final class StorageBreakdown {
  const StorageBreakdown({
    this.originalsBytes = 0,
    this.processedBytes = 0,
    this.thumbnailsBytes = 0,
    this.exportsBytes = 0,
    this.tempPluginBytes = 0,
  });

  final int originalsBytes;
  final int processedBytes;
  final int thumbnailsBytes;
  final int exportsBytes;
  final int tempPluginBytes;

  int get totalBytes =>
      originalsBytes +
      processedBytes +
      thumbnailsBytes +
      exportsBytes +
      tempPluginBytes;

  int get reclaimableCacheBytes =>
      processedBytes + exportsBytes + tempPluginBytes;
}
