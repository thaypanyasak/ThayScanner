import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../app/theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/motion_widgets.dart';
import '../../../../core/widgets/platform_image.dart';
import '../../domain/document_models.dart';

enum DocumentCardAction {
  rename,
  moveFolder,
  exportPdf,
  delete,
}

/// Soft minimal document card supporting Grid & List views with Hero cover transition.
class DocumentCard extends StatelessWidget {
  const DocumentCard({
    super.key,
    required this.document,
    required this.isGrid,
    required this.onTap,
    required this.onAction,
    this.folder,
  });

  final DocumentSummary document;
  final FolderItem? folder;
  final bool isGrid;
  final VoidCallback onTap;
  final ValueChanged<DocumentCardAction> onAction;

  @override
  Widget build(BuildContext context) {
    return CuteTapBounce(
      onTap: onTap,
      scaleDown: 0.96,
      child: isGrid ? _buildGridCard(context) : _buildListCard(context),
    );
  }

  Widget _buildGridCard(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        boxShadow: colors.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              color: colors.surfaceSubtle,
              padding: const EdgeInsets.all(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'doc-cover-${document.id}',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        AppSpacing.thumbnailRadius,
                      ),
                      child: _ThumbnailImage(
                        path: document.coverThumbnailPath,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: _PageCountBadge(count: document.pageCount),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(fontSize: 13.5),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (folder != null) ...[
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: AppTheme.parseHex(folder!.colorHex),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Expanded(
                            child: Text(
                              DateFormatter.formatUpdatedAt(document.updatedAt),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _OverflowMenuButton(onAction: onAction),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        boxShadow: colors.softShadow,
      ),
      child: Row(
        children: [
          Hero(
            tag: 'doc-cover-${document.id}',
            child: SizedBox(
              width: 56,
              height: 74,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  color: colors.surfaceSubtle,
                  child: _ThumbnailImage(path: document.coverThumbnailPath),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  document.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 5),
                Text(
                  '${document.pageCount} หน้า · ${DateFormatter.formatUpdatedAt(document.updatedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
                if (folder != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppTheme.parseHex(folder!.colorHex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        folder!.name,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          _OverflowMenuButton(onAction: onAction),
        ],
      ),
    );
  }
}

class _ThumbnailImage extends StatelessWidget {
  const _ThumbnailImage({required this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (path == null || path!.isEmpty) {
      return Center(
        child: PhosphorIcon(
          PhosphorIconsDuotone.fileText,
          size: 32,
          color: colors.textTertiary,
        ),
      );
    }

    return PlatformImage(
      path: path!,
      fit: BoxFit.cover,
      cacheWidth: 360,
      errorBuilder: (_, __, ___) => Center(
        child: PhosphorIcon(
          PhosphorIconsDuotone.imageBroken,
          size: 28,
          color: colors.textTertiary,
        ),
      ),
    );
  }
}

class _PageCountBadge extends StatelessWidget {
  const _PageCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: colors.badgeOverlay,
        borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
      ),
      child: Text(
        '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Colors.white,
            ),
      ),
    );
  }
}

class _OverflowMenuButton extends StatelessWidget {
  const _OverflowMenuButton({required this.onAction});

  final ValueChanged<DocumentCardAction> onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopupMenuButton<DocumentCardAction>(
      tooltip: 'ตัวเลือก',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      icon: PhosphorIcon(
        PhosphorIconsBold.dotsThree,
        color: colors.textSecondary,
        size: 20,
      ),
      onSelected: onAction,
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: DocumentCardAction.rename,
          child: Row(
            children: [
              PhosphorIcon(PhosphorIconsRegular.pencilSimple, size: 18),
              SizedBox(width: 10),
              Text('เปลี่ยนชื่อ'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: DocumentCardAction.moveFolder,
          child: Row(
            children: [
              PhosphorIcon(PhosphorIconsRegular.folderSimplePlus, size: 18),
              SizedBox(width: 10),
              Text('ย้ายโฟลเดอร์'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: DocumentCardAction.exportPdf,
          child: Row(
            children: [
              PhosphorIcon(PhosphorIconsRegular.filePdf, size: 18),
              SizedBox(width: 10),
              Text('ส่งออก PDF ด่วน'),
            ],
          ),
        ),
        PopupMenuItem(
          value: DocumentCardAction.delete,
          child: Row(
            children: [
              PhosphorIcon(
                PhosphorIconsRegular.trash,
                size: 18,
                color: colors.danger,
              ),
              const SizedBox(width: 10),
              Text('ลบ', style: TextStyle(color: colors.danger)),
            ],
          ),
        ),
      ],
    );
  }
}
