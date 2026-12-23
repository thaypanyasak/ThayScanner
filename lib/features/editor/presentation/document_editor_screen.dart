import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/motion_widgets.dart';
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
        title: const Text('เปลี่ยนชื่อเอกสาร'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ชื่อเอกสาร'),
          onSubmitted: (value) => Navigator.of(ctx).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('บันทึก'),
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
    final colors = context.colors;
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
                'เพิ่มหน้าในเอกสาร',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: PastelIconBadge(
                  icon: PhosphorIconsDuotone.scan,
                  backgroundColor: colors.primaryContainer,
                  iconColor: colors.primary,
                ),
                title: const Text('สแกนเพิ่มด้วยกล้อง'),
                subtitle: const Text('ตรวจจับขอบกระดาษอัตโนมัติด้วย VisionKit'),
                onTap: () => Navigator.of(ctx).pop('camera'),
              ),
              ListTile(
                leading: PastelIconBadge(
                  icon: PhosphorIconsDuotone.images,
                  backgroundColor: colors.cutePinkContainer,
                  iconColor: colors.cutePink,
                ),
                title: const Text('เพิ่มจากคลังรูปภาพ'),
                subtitle: const Text('เลือกหลายรูปที่มีอยู่ในเครื่องได้ทันที'),
                onTap: () => Navigator.of(ctx).pop('gallery'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !mounted) return;
    final result = await ref
        .read(scannerControllerProvider.notifier)
        .captureAndSave(
          fromGallery: choice == 'gallery',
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
                'ใช้ฟิลเตอร์กับทุกหน้า',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'เลือกรูปแบบที่ต้องการใช้กับทั้ง ${pages.length} หน้า',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              ...DocumentFilterType.values.map(
                (filter) => ListTile(
                  leading: PhosphorIcon(_filterIcon(filter), size: 22),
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
        content: Text('ใช้ฟิลเตอร์ "${chosen.displayName}" กับทุกหน้าแล้ว'),
      ),
    );
  }

  Future<void> _confirmDeleteSelected(List<DocumentPageItem> pages) async {
    final targetIds = _multiSelectMode && _selectedPageIds.isNotEmpty
        ? _selectedPageIds.toList()
        : <String>[];
    if (targetIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกอย่างน้อย 1 หน้าเพื่อลบ')),
      );
      return;
    }

    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ลบ ${targetIds.length} หน้า?'),
        content: const Text(
          'หน้าที่เลือกจะถูกลบออกจากเอกสารและไม่สามารถกู้คืนได้',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบ'),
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
            ? const Text('เอกสาร')
            : InkWell(
                onTap: () => _renameDocument(doc),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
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
                          const SizedBox(width: 5),
                          PhosphorIcon(
                            PhosphorIconsRegular.pencilSimple,
                            size: 15,
                            color: colors.textTertiary,
                          ),
                        ],
                      ),
                      Text(
                        _multiSelectMode
                            ? 'เลือกแล้ว ${_selectedPageIds.length} หน้า'
                            : '${pages.length} หน้า · กดค้างเพื่อจัดเรียง',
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
              child: Text(_multiSelectMode ? 'เสร็จสิ้น' : 'เลือก'),
            ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: pagesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) =>
                      Center(child: Text('เกิดข้อผิดพลาด: $err')),
                  data: (pageList) {
                    if (pageList.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xxl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FloatingEmptyBadge(
                                icon: PhosphorIconsDuotone.notePencil,
                                backgroundColor: colors.primaryContainer,
                                iconColor: colors.primary,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'ยังไม่มีหน้าในเอกสารนี้',
                                style: textTheme.titleLarge,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              CuteTapBounce(
                                onTap: _showAddPagesSheet,
                                child: FilledButton.icon(
                                  onPressed: _showAddPagesSheet,
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.plus,
                                    size: 18,
                                  ),
                                  label: const Text('เพิ่มหน้าเลย'),
                                ),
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
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.72,
                      dragStartDelay: const Duration(milliseconds: 200),
                      dragWidgetBuilder: (index, child) => Transform.rotate(
                        angle: 0.015,
                        child: Transform.scale(
                          scale: 1.05,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.cardRadius),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: child,
                          ),
                        ),
                      ),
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
                            isFirst: i == 0,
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

  Object _filterIcon(DocumentFilterType type) => switch (type) {
        DocumentFilterType.original => PhosphorIconsDuotone.image,
        DocumentFilterType.magicColor => PhosphorIconsDuotone.sparkle,
        DocumentFilterType.lighten => PhosphorIconsDuotone.sun,
        DocumentFilterType.grayscale => PhosphorIconsDuotone.circleHalf,
        DocumentFilterType.blackWhite => PhosphorIconsDuotone.fileText,
      };
}

class _EditorPageTile extends StatelessWidget {
  const _EditorPageTile({
    super.key,
    required this.page,
    required this.displayNumber,
    required this.isFirst,
    required this.multiSelectMode,
    required this.selected,
    required this.onTap,
  });

  final DocumentPageItem page;
  final int displayNumber;
  final bool isFirst;
  final bool multiSelectMode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final imageChild = ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.thumbnailRadius),
      child: ColoredBox(
        color: colors.surfaceSubtle,
        child: PlatformImage(
          path: page.thumbnailPath,
          fit: BoxFit.contain,
          cacheWidth: 360,
          errorBuilder: (_, __, ___) => PhosphorIcon(
            PhosphorIconsDuotone.imageBroken,
            color: colors.textTertiary,
          ),
        ),
      ),
    );

    return CuteTapBounce(
      onTap: onTap,
      scaleDown: 0.96,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          border: selected
              ? Border.all(color: colors.primary, width: 2.2)
              : null,
          boxShadow: colors.softShadow,
        ),
        padding: const EdgeInsets.all(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: isFirst
                  ? 'doc-cover-${page.documentId}'
                  : 'page-thumb-${page.id}',
              child: imageChild,
            ),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: colors.badgeOverlay,
                  borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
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
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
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
                      ? Center(
                          child: PhosphorIcon(
                            PhosphorIconsBold.check,
                            size: 14,
                            color: colors.onPrimary,
                          ),
                        )
                      : null,
                ),
              ),
          ],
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
    return CuteTapBounce(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PastelIconBadge(
              icon: PhosphorIconsDuotone.plusCircle,
              backgroundColor: colors.primaryContainer,
              iconColor: colors.primary,
              size: 48,
              iconSize: 28,
              radius: 16,
            ),
            const SizedBox(height: 8),
            Text(
              'เพิ่มหน้า',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                  ),
            ),
          ],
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
        boxShadow: colors.softShadow,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              _BottomToolButton(
                icon: PhosphorIconsRegular.plusCircle,
                label: 'เพิ่ม',
                onTap: onAddPage,
              ),
              _BottomToolButton(
                icon: PhosphorIconsRegular.arrowClockwise,
                label: 'หมุน',
                onTap: onRotate,
              ),
              _BottomToolButton(
                icon: PhosphorIconsRegular.sparkle,
                label: 'ฟิลเตอร์',
                onTap: onFilter,
              ),
              if (multiSelectMode)
                _BottomToolButton(
                  icon: PhosphorIconsRegular.trash,
                  label: 'ลบ',
                  color: colors.danger,
                  onTap: onDelete,
                ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: CuteTapBounce(
                  onTap: onExportPdf,
                  child: FilledButton.icon(
                    onPressed: onExportPdf,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    icon: const PhosphorIcon(
                      PhosphorIconsBold.filePdf,
                      size: 18,
                    ),
                    label: const Text('ส่งออก PDF'),
                  ),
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
      child: CuteTapBounce(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PhosphorIcon(icon, size: 21, color: effectiveColor),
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
