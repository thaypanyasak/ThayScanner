import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/platform_image.dart';
import '../domain/page_overlay.dart';

/// Interactive overlay layer rendered on top of a document page in `PagePreviewScreen`.
/// Supports dragging, resizing, and deleting signature / redact overlays.
class PageOverlayLayer extends StatelessWidget {
  const PageOverlayLayer({
    super.key,
    required this.overlays,
    required this.selectedOverlayId,
    required this.editable,
    required this.onSelect,
    required this.onUpdate,
    required this.onDelete,
  });

  final List<PageOverlay> overlays;
  final String? selectedOverlayId;
  final bool editable;
  final ValueChanged<String?> onSelect;
  final ValueChanged<PageOverlay> onUpdate;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    if (overlays.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        return Stack(
          children: overlays.map((overlay) {
            final isSelected = editable && overlay.id == selectedOverlayId;
            final left = overlay.x * w;
            final top = overlay.y * h;
            final boxW = (overlay.width * w).clamp(24.0, w);
            final boxH = (overlay.height * h).clamp(18.0, h);

            return Positioned(
              left: left,
              top: top,
              width: boxW,
              height: boxH,
              child: GestureDetector(
                onTap: editable ? () => onSelect(overlay.id) : null,
                onPanUpdate: editable
                    ? (d) {
                        onUpdate(
                          overlay.copyWith(
                            x: overlay.x + d.delta.dx / w,
                            y: overlay.y + d.delta.dy / h,
                          ),
                        );
                      }
                    : null,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          border: isSelected
                              ? Border.all(color: colors.primary, width: 1.8)
                              : null,
                        ),
                        child: _buildContent(overlay),
                      ),
                    ),
                    if (isSelected) ...[
                      Positioned(
                        top: -12,
                        right: -12,
                        child: InkWell(
                          onTap: () => onDelete(overlay.id),
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: colors.danger,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -10,
                        right: -10,
                        child: GestureDetector(
                          onPanUpdate: (d) {
                            onUpdate(
                              overlay.copyWith(
                                width: overlay.width + d.delta.dx / w,
                                height: overlay.height + d.delta.dy / h,
                              ),
                            );
                          },
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(
                              Icons.open_in_full_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildContent(PageOverlay overlay) {
    if (overlay.type == PageOverlayType.redact) {
      return ColoredBox(
        color: switch (overlay.redactStyle) {
          RedactStyle.black => Colors.black,
          RedactStyle.white => Colors.white,
          RedactStyle.blur => Colors.grey.shade500.withValues(alpha: 0.92),
        },
      );
    }

    final path = overlay.signaturePath;
    if (path == null || path.isEmpty) return const SizedBox.shrink();
    return Transform.rotate(
      angle: overlay.rotation,
      child: PlatformImage(
        path: path,
        fit: BoxFit.contain,
      ),
    );
  }
}
