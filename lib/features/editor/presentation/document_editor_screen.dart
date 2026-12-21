import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/permission_dialog.dart';
import '../../../core/widgets/platform_image.dart';
import '../../documents/application/documents_providers.dart';
import '../../documents/domain/document_models.dart';
import '../../pdf_export/presentation/export_pdf_sheet.dart';
import '../../scanner/application/scanner_controller.dart';
import '../application/editor_controller.dart';

class DocumentEditorScreen extends ConsumerStatefulWidget {
  const DocumentEditorScreen({
    super.key,
    required this.documentId,
  });

  final String documentId;

  @override
  ConsumerState<DocumentEditorScreen> createState() =>
      _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends ConsumerState<DocumentEditorScreen> {
  bool _multiSelectMode = false;
  final Set<String> _selectedPageIds = <String>{};

  void _toggleMultiSelect() {
    HapticFeedback.selectionClick();
    setState(() {
      _multiSelectMode = !_multiSelectMode;
      _selectedPageIds.clear();
    });
  }

  void _togglePageSelected(String pageId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedPageIds.contains(pageId)) {
        _selectedPageIds.remove(pageId);
      } else {
        _selectedPageIds.add(pageId);
      }
    });
  }

  Future<void> _renameDocument(DocumentSummary doc) async {
    final controller = TextEditingController(text: doc.title);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên tài liệu'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Tên tài liệu'),
          onSubmitted: (value) => Navigator.of(ctx).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (updated != null && updated.isNotEmpty && updated != doc.title) {
      await ref
          .read(documentRepositoryProvider)
          .renameDocument(doc.id, updated);
    }
  }

  Future<void> _showAddPagesSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Thêm trang vào tài liệu',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const Icon(Icons.document_scanner_outlined),
                title: const Text('Quét thêm bằng Camera'),
                subtitle: const Text('Tự động đóng khung viền bằng VisionKit'),
                onTap: () => Navigator.of(ctx).pop('camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Thêm từ Thư viện ảnh'),
                subtitle: const Text('Chọn nhiều ảnh có sẵn từ thiết bị'),
                onTap: () => Navigator.of(ctx).pop('gallery'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !mounted) return;
    final fromGallery = choice == 'gallery';
    final result = await ref
        .read(scannerControllerProvider.notifier)
        .captureAndSave(
          fromGallery: fromGallery,
          targetDocumentId: widget.documentId,
        );
    if (!mounted) return;

    switch (result) {
      case AppSuccess<String>():
        await HapticFeedback.mediumImpact();
      case AppCancelled<String>():
        break;
      case AppPermissionDenied<String>(:final message, :final isCamera):
        await showPermissionDeniedDialog(
          context,
          message: message,
          isCamera: isCamera,
        );
      case AppFailure<String>(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
    }
  }

  Future<void> _showGlobalFilterSheet(List<DocumentPageItem> pages) async {
    if (pages.isEmpty) return;
    final chosen = await showModalBottomSheet<DocumentFilterType>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Áp dụng bộ lọc cho toàn bộ trang',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Chọn 1 chế độ để áp dụng cho tất cả ${pages.length} trang.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              ...DocumentFilterType.values.map(
                (filter) => ListTile(
                  leading: Icon(_filterIcon(filter)),
                  title: Text(filter.displayName),
                  onTap: () => Navigator.of(ctx).pop(filter),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    await HapticFeedback.selectionClick();
    await ref.read(editorControllerProvider.notifier).applyFilterToAllPages(
          pages: pages,
          filterType: chosen,
          brightness: 0.0,
          contrast: 1.0,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã áp dụng "${chosen.displayName}" cho toàn bộ trang.'),
      ),
    );
  }

  Future<void> _confirmDeleteSelected(List<DocumentPageItem> pages) async {
    final targetIds = _multiSelectMode && _selectedPageIds.isNotEmpty
        ? _selectedPageIds.toList()
        : <String>[];
    if (targetIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy chọn ít nhất 1 trang để xóa.'),
        ),
      );
      return;
    }

    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa ${targetIds.length} trang?'),
        content: const Text(
          'Các trang đã chọn sẽ bị xóa khỏi tài liệu và không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await HapticFeedback.mediumImpact();
      await ref.read(editorControllerProvider.notifier).deleteMultiplePages(
            documentId: widget.documentId,
            pageIds: targetIds,
          );
      setState(() {
        _selectedPageIds.clear();
        _multiSelectMode = false;
      });
    }
  }

  Future<void> _rotateAction(List<DocumentPageItem> pages) async {
    if (pages.isEmpty) return;
    await HapticFeedback.selectionClick();
    final targets = _multiSelectMode && _selectedPageIds.isNotEmpty
        ? pages.where((p) => _selectedPageIds.contains(p.id)).toList()
        : pages;
    await ref
        .read(editorControllerProvider.notifier)
        .rotateMultiplePages90(targets);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final docAsync = ref.watch(documentByIdProvider(widget.documentId));
    final pagesAsync = ref.watch(documentPagesProvider(widget.documentId));
    final scannerState = ref.watch(scannerControllerProvider);
    final editorState = ref.watch(editorControllerProvider);

    final doc = docAsync.valueOrNull;
    final pages = pagesAsync.valueOrNull ?? const <DocumentPageItem>[];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: doc == null
            ? const Text('Tài liệu')
            : InkWell(
                onTap: () => _renameDocument(doc),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              doc.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: colors.textTertiary,
                          ),
                        ],
                      ),
                      Text(
                        _multiSelectMode
                            ? 'Đã chọn ${_selectedPageIds.length} trang'
                            : '${pages.length} trang · Nhấn giữ để sắp xếp',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
        actions: [
          if (pages.isNotEmpty)
            TextButton(
              onPressed: _toggleMultiSelect,
              child: Text(_multiSelectMode ? 'Xong' : 'Chọn'),
            ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: pagesAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  error: (err, _) => Center(
                    child: Text('Lỗi tải trang: $err'),
                  ),
                  data: (pageList) {
                    if (pageList.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xxl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.note_add_outlined,
                                size: 48,
                                color: colors.textTertiary,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'Tài liệu chưa có trang nào',
                                style: textTheme.titleLarge,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              FilledButton.icon(
                                onPressed: _showAddPagesSheet,
                                icon: const Icon(Icons.add_a_photo_outlined),
                                label: const Text('Thêm trang ngay'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final width = MediaQuery.sizeOf(context).width;
                    final crossAxisCount = width >= 720 ? 3 : 2;

                    return ReorderableGridView.count(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      crossAxisCount: crossAxisCount,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.72,
                      dragStartDelay: const Duration(milliseconds: 220),
                      onDragStart: (_) => HapticFeedback.mediumImpact(),
                      onReorder: (oldIndex, newIndex) async {
                        await HapticFeedback.lightImpact();
                        await ref
                            .read(editorControllerProvider.notifier)
                            .reorderPages(
                              documentId: widget.documentId,
                              currentPages: pageList,
                              oldIndex: oldIndex,
                              newIndex: newIndex,
                            );
                      },
                      footer: [
                        _AddPageGridTile(onTap: _showAddPagesSheet),
                      ],
                      children: [
                        for (var i = 0; i < pageList.length; i++)
                          _EditorPageTile(
                            key: ValueKey(pageList[i].id),
                            page: pageList[i],
                            displayNumber: i + 1,
                            multiSelectMode: _multiSelectMode,
                            selected: _selectedPageIds.contains(pageList[i].id),
                            onTap: () {
                              if (_multiSelectMode) {
                                _togglePageSelected(pageList[i].id);
                              } else {
                                context.push(
                                  '/document/${widget.documentId}/page/${pageList[i].id}',
                                );
                              }
                            },
                          ),
                      ],
                    );
                  },
                ),
              ),

              // Fixed Bottom Action Bar
              _EditorBottomBar(
                multiSelectMode: _multiSelectMode,
                onAddPage: _showAddPagesSheet,
                onRotate: () => _rotateAction(pages),
                onFilter: () => _showGlobalFilterSheet(pages),
                onDelete: () => _confirmDeleteSelected(pages),
                onExportPdf: doc == null || pages.isEmpty
                    ? null
                    : () => showExportPdfSheet(
                          context,
                          document: doc,
                          pages: pages,
                        ),
              ),
            ],
          ),
          BusyOverlay(
            visible: scannerState.isBusy || editorState.isBusy,
            message: scannerState.isBusy
                ? scannerState.statusMessage
                : editorState.message,
            progress: scannerState.isBusy
                ? scannerState.progress
                : editorState.progress,
          ),
        ],
      ),
    );
  }

  IconData _filterIcon(DocumentFilterType type) => switch (type) {
        DocumentFilterType.original => Icons.image_outlined,
        DocumentFilterType.magicColor => Icons.auto_awesome_rounded,
        DocumentFilterType.lighten => Icons.wb_sunny_outlined,
        DocumentFilterType.grayscale => Icons.contrast_rounded,
        DocumentFilterType.blackWhite => Icons.text_snippet_outlined,
      };
}

class _EditorPageTile extends StatelessWidget {
  const _EditorPageTile({
    super.key,
    required this.page,
    required this.displayNumber,
    required this.multiSelectMode,
    required this.selected,
    required this.onTap,
  });

  final DocumentPageItem page;
  final int displayNumber;
  final bool multiSelectMode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
              width: selected ? 2.2 : 1,
            ),
          ),
          padding: const EdgeInsets.all(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.thumbnailRadius),
                child: ColoredBox(
                  color: colors.surfaceSubtle,
                  child: RotatedBox(
                    quarterTurns: page.rotationQuarterTurns,
                    child: PlatformImage(
                      path: page.thumbnailPath,
                      fit: BoxFit.contain,
                      cacheWidth: 320,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.broken_image_outlined,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.badgeOverlay,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$displayNumber',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                        ),
                  ),
                ),
              ),
              if (page.filterType != DocumentFilterType.original)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      page.filterType.displayName,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colors.onPrimary,
                            fontSize: 9.5,
                          ),
                    ),
                  ),
                ),
              if (multiSelectMode)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: selected ? colors.primary : colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? colors.primary : colors.border,
                        width: 1.8,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: colors.onPrimary,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddPageGridTile extends StatelessWidget {
  const _AddPageGridTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceSubtle,
      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add_rounded,
                size: 36,
                color: colors.primary,
              ),
              const SizedBox(height: 6),
              Text(
                'Thêm trang',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colors.primary,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorBottomBar extends StatelessWidget {
  const _EditorBottomBar({
    required this.multiSelectMode,
    required this.onAddPage,
    required this.onRotate,
    required this.onFilter,
    required this.onDelete,
    required this.onExportPdf,
  });

  final bool multiSelectMode;
  final VoidCallback onAddPage;
  final VoidCallback onRotate;
  final VoidCallback onFilter;
  final VoidCallback onDelete;
  final VoidCallback? onExportPdf;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              _BottomToolButton(
                icon: Icons.add_a_photo_outlined,
                label: 'Thêm',
                onTap: onAddPage,
              ),
              _BottomToolButton(
                icon: Icons.rotate_right_rounded,
                label: 'Xoay 90°',
                onTap: onRotate,
              ),
              _BottomToolButton(
                icon: Icons.auto_awesome_outlined,
                label: 'Filter',
                onTap: onFilter,
              ),
              if (multiSelectMode)
                _BottomToolButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Xóa',
                  color: colors.danger,
                  onTap: onDelete,
                ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: onExportPdf,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text('Xuất PDF'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomToolButton extends StatelessWidget {
  const _BottomToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? context.colors.textPrimary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: effectiveColor),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: effectiveColor,
                      fontSize: 10.5,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
