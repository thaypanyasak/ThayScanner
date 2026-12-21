import 'package:flutter/material.dart';

import '../services/virtual_file_store.dart';

/// Web image widget backed by `VirtualFileStore` in-memory bytes.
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
    final bytes = VirtualFileStore.get(path);
    if (bytes == null) {
      return errorBuilder?.call(
            context,
            StateError('Missing in-memory image bytes'),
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
}
