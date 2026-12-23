import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/theme.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/motion_widgets.dart';
import '../application/documents_providers.dart';
import '../domain/document_models.dart';

/// Trash screen displaying soft-deleted documents (kept up to 30 days).
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  Future<void> _confirmEmptyTrash(BuildContext context, WidgetRef ref) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ล้างถังขยะทั้งหมด?'),
        content: const Text(
          'เอกสารทั้งหมดในถังขยะจะถูกลบอย่างถาวรและไม่สามารถกู้คืนได้',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบทั้งหมด'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await HapticFeedback.mediumImpact();
      final count = await ref.read(documentRepositoryProvider).emptyTrash();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ลบถาวรแล้ว $count เอกสาร')),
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
        title: const Text('ลบถาวร?'),
        content: Text('เอกสาร "${doc.title}" จะถูกลบออกจากเครื่องถาวร'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบถาวร'),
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
        title: const Text('ถังขยะ'),
        actions: [
          trashedAsync.maybeWhen(
            data: (items) => items.isEmpty
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => _confirmEmptyTrash(context, ref),
                    child: Text(
                      'ล้างถังขยะ',
                      style: TextStyle(color: colors.danger),
                    ),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: trashedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('เกิดข้อผิดพลาด: $err')),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FloatingEmptyBadge(
                      icon: PhosphorIconsDuotone.trash,
                      backgroundColor: colors.surfaceSubtle,
                      iconColor: colors.textTertiary,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('ถังขยะว่างเปล่า', style: textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      'เอกสารที่ลบจะถูกเก็บไว้ที่นี่ 30 วันก่อนถูกลบถาวรอัตโนมัติ',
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

              return StaggeredEntrance(
                index: index,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                    boxShadow: colors.softShadow,
                  ),
                  child: ListTile(
                    leading: PastelIconBadge(
                      icon: PhosphorIconsDuotone.fileText,
                      backgroundColor: colors.surfaceSubtle,
                      iconColor: colors.textSecondary,
                    ),
                    title: Text(
                      doc.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${doc.pageCount} หน้า · ลบเมื่อ $deletedDate'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'กู้คืน',
                          onPressed: () async {
                            await HapticFeedback.lightImpact();
                            await ref
                                .read(documentRepositoryProvider)
                                .restoreFromTrash(doc.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('กู้คืน "${doc.title}" แล้ว'),
                                ),
                              );
                            }
                          },
                          icon: PhosphorIcon(
                            PhosphorIconsBold.arrowCounterClockwise,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          tooltip: 'ลบถาวร',
                          onPressed: () =>
                              _confirmDeleteForever(context, ref, doc),
                          icon: PhosphorIcon(
                            PhosphorIconsRegular.trash,
                            color: colors.danger,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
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
