import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/platform_image.dart';
import '../../domain/document_models.dart';

enum DocumentCardAction {
  rename,
  moveFolder,
  exportPdf,
  delete,
}

/// Paper-first document card supporting both Grid and List layouts.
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
    return isGrid ? _buildGridCard(context) : _buildListCard(context);
  }

  Widget _buildGridCard(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  color: colors.surfaceSubtle,
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.thumbnailRadius,
                        ),
                        child: _ThumbnailImage(
                          path: document.coverThumbnailPath,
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
                                  DateFormatter.formatUpdatedAt(
                                    document.updatedAt,
                                  ),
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
        ),
      ),
    );
  }

  Widget _buildListCard(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                height: 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    color: colors.surfaceSubtle,
                    child: _ThumbnailImage(path: document.coverThumbnailPath),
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
                    const SizedBox(height: 6),
                    Text(
                      '${document.pageCount} trang · ${DateFormatter.formatUpdatedAt(document.updatedAt)}',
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
        ),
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
        child: Icon(
          Icons.description_outlined,
          size: 32,
          color: colors.textTertiary,
        ),
      );
    }

    return PlatformImage(
      path: path!,
      fit: BoxFit.cover,
      cacheWidth: 320,
      errorBuilder: (_, __, ___) => Center(
        child: Icon(
          Icons.broken_image_outlined,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.badgeOverlay,
        borderRadius: BorderRadius.circular(999),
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
      tooltip: 'Tùy chọn',
      icon: Icon(
        Icons.more_horiz_rounded,
        color: colors.textSecondary,
        size: 20,
      ),
      onSelected: onAction,
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: DocumentCardAction.rename,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('Đổi tên'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: DocumentCardAction.moveFolder,
          child: Row(
            children: [
              Icon(Icons.drive_file_move_outlined, size: 18),
              SizedBox(width: 10),
              Text('Di chuyển thư mục'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: DocumentCardAction.exportPdf,
          child: Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, size: 18),
              SizedBox(width: 10),
              Text('Xuất PDF nhanh'),
            ],
          ),
        ),
        PopupMenuItem(
          value: DocumentCardAction.delete,
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded, size: 18, color: colors.danger),
              const SizedBox(width: 10),
              Text('Xóa', style: TextStyle(color: colors.danger)),
            ],
          ),
        ),
      ],
    );
  }
}
