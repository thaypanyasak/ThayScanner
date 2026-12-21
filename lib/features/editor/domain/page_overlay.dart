import 'dart:convert';

import 'package:flutter/foundation.dart';

enum PageOverlayType { signature, redact }

enum RedactStyle { black, white, blur }

/// Non-destructive overlay positioned in normalized page coordinates (`0.0..1.0`).
@immutable
final class PageOverlay {
  const PageOverlay({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotation = 0.0,
    this.signaturePath,
    this.redactStyle = RedactStyle.black,
  });

  final String id;
  final PageOverlayType type;

  /// Top-left X coordinate relative to page width (`0..1`).
  final double x;

  /// Top-left Y coordinate relative to page height (`0..1`).
  final double y;

  /// Overlay width relative to page width (`0..1`).
  final double width;

  /// Overlay height relative to page height (`0..1`).
  final double height;

  /// Rotation in radians (for signature).
  final double rotation;

  /// File path / virtual `mem://` path to transparent PNG signature.
  final String? signaturePath;

  /// Style used when `type == PageOverlayType.redact`.
  final RedactStyle redactStyle;

  PageOverlay copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
    double? rotation,
    String? signaturePath,
    RedactStyle? redactStyle,
  }) {
    return PageOverlay(
      id: id,
      type: type,
      x: (x ?? this.x).clamp(0.0, 0.98),
      y: (y ?? this.y).clamp(0.0, 0.98),
      width: (width ?? this.width).clamp(0.02, 1.0),
      height: (height ?? this.height).clamp(0.02, 1.0),
      rotation: rotation ?? this.rotation,
      signaturePath: signaturePath ?? this.signaturePath,
      redactStyle: redactStyle ?? this.redactStyle,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'rotation': rotation,
        'signaturePath': signaturePath,
        'redactStyle': redactStyle.name,
      };

  static PageOverlay fromJson(Map<String, dynamic> map) {
    return PageOverlay(
      id: map['id'] as String? ?? '',
      type: (map['type'] as String?) == 'redact'
          ? PageOverlayType.redact
          : PageOverlayType.signature,
      x: (map['x'] as num?)?.toDouble() ?? 0.2,
      y: (map['y'] as num?)?.toDouble() ?? 0.7,
      width: (map['width'] as num?)?.toDouble() ?? 0.35,
      height: (map['height'] as num?)?.toDouble() ?? 0.14,
      rotation: (map['rotation'] as num?)?.toDouble() ?? 0.0,
      signaturePath: map['signaturePath'] as String?,
      redactStyle: RedactStyle.values.firstWhere(
        (s) => s.name == (map['redactStyle'] as String?),
        orElse: () => RedactStyle.black,
      ),
    );
  }

  static String encodeList(List<PageOverlay> overlays) {
    if (overlays.isEmpty) return '';
    return jsonEncode(overlays.map((o) => o.toJson()).toList());
  }

  static List<PageOverlay> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PageOverlay.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
