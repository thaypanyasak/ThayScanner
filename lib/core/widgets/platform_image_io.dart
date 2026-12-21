import 'dart:io';

import 'package:flutter/material.dart';

import '../services/virtual_file_store.dart';

/// Displays an image from a local file path on iOS/Android/Desktop,
/// or from `VirtualFileStore` when given a `mem://` path.
class PlatformImage extends StatelessWidget {
  const PlatformImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.gaplessPlayback = false,
    this.errorBuilder,
  });

  final String path;
  final BoxFit fit;
  final int? cacheWidth;
  final bool gaplessPlayback;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    if (VirtualFileStore.isVirtual(path)) {
      final bytes = VirtualFileStore.get(path);
      if (bytes == null) {
        return errorBuilder?.call(
              context,
              StateError('Missing image bytes'),
              null,
            ) ??
            const SizedBox.shrink();
      }
      return Image.memory(
        bytes,
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: gaplessPlayback,
        errorBuilder: errorBuilder,
      );
    }

    return Image.file(
      File(path),
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: gaplessPlayback,
      errorBuilder: errorBuilder,
    );
  }
}
