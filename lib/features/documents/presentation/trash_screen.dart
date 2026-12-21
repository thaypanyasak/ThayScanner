import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/utils/date_formatter.dart';
import '../../documents/application/documents_providers.dart';
import '../../documents/domain/document_models.dart';

/// Trash screen displaying soft-deleted documents (kept up to 30 days).
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  Future<void> _confirmEmptyTrash(BuildContext context, WidgetRef ref) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dọn sạch thùng rác?'),
        content: const Text(
          'Toàn bộ tài liệu trong thùng rác sẽ bị xóa vĩnh viễn và không thể khôi phục.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await HapticFeedback.mediumImpact();
      final count = await ref.read(documentRepositoryProvider).emptyTrash();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã xóa vĩnh viễn $count tài liệu.')),
        );
      }
    }
  }

  Future<void> _confirmDeleteForever(
    BuildContext context,
    WidgetRef ref,
    DocumentSummary doc,
  ) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa vĩnh viễn?'),
        content: Text(
          'Tài liệu "${doc.title}" sẽ bị xóa khỏi thiết bị vĩnh viễn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await HapticFeedback.mediumImpact();
      await ref.read(documentRepositoryProvider).deleteDocument(doc.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final trashedAsync = ref.watch(trashedDocumentsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thùng rác'),
        actions: [
          trashedAsync.maybeWhen(
            data: (items) => items.isEmpty
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => _confirmEmptyTrash(context, ref),
                    child: Text(
                      'Dọn sạch',
                      style: TextStyle(color: colors.danger),
                    ),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: trashedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Lỗi: $err')),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 56,
                      color: colors.textTertiary,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('Thùng rác trống', style: textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      'Tài liệu đã xóa sẽ được giữ ở đây 30 ngày trước khi tự động xóa vĩnh viễn.',
                      style: textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final doc = items[index];
              final deletedDate = doc.deletedAt != null
                  ? DateFormatter.formatUpdatedAt(doc.deletedAt!)
                  : '';

              return Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  border: Border.all(color: colors.border),
                ),
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(
                    doc.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('${doc.pageCount} trang · Đã xóa $deletedDate'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Khôi phục',
                        onPressed: () async {
                          await HapticFeedback.lightImpact();
                          await ref
                              .read(documentRepositoryProvider)
                              .restoreFromTrash(doc.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Đã khôi phục "${doc.title}".'),
                              ),
                            );
                          }
                        },
                        icon: Icon(
                          Icons.restore_rounded,
                          color: colors.primary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Xóa vĩnh viễn',
                        onPressed: () =>
                            _confirmDeleteForever(context, ref, doc),
                        icon: Icon(
                          Icons.delete_forever_outlined,
                          color: colors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
