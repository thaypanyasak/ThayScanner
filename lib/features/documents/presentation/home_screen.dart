import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/permission_dialog.dart';
import '../../pdf_export/presentation/export_pdf_sheet.dart';
import '../../scanner/application/scanner_controller.dart';
import '../application/documents_providers.dart';
import '../domain/document_models.dart';
import 'widgets/document_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _startScan({required bool fromGallery}) async {
    await HapticFeedback.selectionClick();
    final folderId = ref.read(selectedFolderIdProvider);
    final result = await ref
        .read(scannerControllerProvider.notifier)
        .captureAndSave(
          fromGallery: fromGallery,
          folderId: folderId,
        );

    if (!mounted) return;

    switch (result) {
      case AppSuccess<String>(:final value):
        await HapticFeedback.mediumImpact();
        if (!mounted) return;
        await context.push('/document/$value');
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

  Future<void> _handleDocumentAction(
    DocumentSummary doc,
    DocumentCardAction action,
    List<FolderItem> folders,
  ) async {
    switch (action) {
      case DocumentCardAction.rename:
        await _showRenameDialog(doc);
      case DocumentCardAction.moveFolder:
        await _showMoveFolderSheet(doc, folders);
      case DocumentCardAction.exportPdf:
        final pages =
            await ref.read(documentRepositoryProvider).getPages(doc.id);
        if (!mounted) return;
        if (pages.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tài liệu này chưa có trang nào để xuất PDF.'),
            ),
          );
          return;
        }
        await showExportPdfSheet(
          context,
          document: doc,
          pages: pages,
        );
      case DocumentCardAction.delete:
        await _confirmDeleteDocument(doc);
    }
  }

  Future<void> _showRenameDialog(DocumentSummary doc) async {
    final controller = TextEditingController(text: doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên tài liệu'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Nhập tên tài liệu'),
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

    if (newName != null && newName.isNotEmpty && newName != doc.title) {
      await ref
          .read(documentRepositoryProvider)
          .renameDocument(doc.id, newName);
    }
  }

  Future<void> _showMoveFolderSheet(
    DocumentSummary doc,
    List<FolderItem> folders,
  ) async {
    final colors = context.colors;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Di chuyển tới thư mục',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const Icon(Icons.folder_off_outlined),
                title: const Text('Không có thư mục'),
                trailing: doc.folderId == null
                    ? Icon(Icons.check_rounded, color: colors.primary)
                    : null,
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await ref
                      .read(documentRepositoryProvider)
                      .moveDocumentToFolder(doc.id, null);
                },
              ),
              ...folders.map(
                (folder) => ListTile(
                  leading: Icon(
                    Icons.folder_rounded,
                    color: AppTheme.parseHex(folder.colorHex),
                  ),
                  title: Text(folder.name),
                  trailing: doc.folderId == folder.id
                      ? Icon(Icons.check_rounded, color: colors.primary)
                      : null,
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await ref
                        .read(documentRepositoryProvider)
                        .moveDocumentToFolder(doc.id, folder.id);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteDocument(DocumentSummary doc) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tài liệu?'),
        content: Text(
          'Tài liệu "${doc.title}" và toàn bộ ${doc.pageCount} trang sẽ bị xóa vĩnh viễn.',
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

    if (confirmed == true) {
      await HapticFeedback.mediumImpact();
      await ref.read(documentRepositoryProvider).deleteDocument(doc.id);
    }
  }

  Future<void> _showCreateFolderDialog() async {
    final nameController = TextEditingController();
    var selectedHex = AppConstants.folderPaletteHex.first;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tạo thư mục mới'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Tên thư mục'),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: AppConstants.folderPaletteHex.map((hex) {
                  final color = AppTheme.parseHex(hex);
                  final isSelected = hex == selectedHex;
                  return InkWell(
                    onTap: () => setDialogState(() => selectedHex = hex),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(
                                color: Theme.of(ctx).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Tạo'),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    nameController.dispose();

    if (created == true && name.isNotEmpty) {
      await ref.read(documentRepositoryProvider).createFolder(
            name: name,
            colorHex: selectedHex,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final isGrid = ref.watch(isGridViewProvider);
    final selectedFolderId = ref.watch(selectedFolderIdProvider);
    final foldersAsync = ref.watch(foldersStreamProvider);
    final docsAsync = ref.watch(documentsStreamProvider);
    final scannerState = ref.watch(scannerControllerProvider);

    final folders = foldersAsync.valueOrNull ?? const <FolderItem>[];
    final folderMap = {for (final f in folders) f.id: f};

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // Top Header Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.document_scanner_rounded,
                          size: 20,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          AppConstants.appName,
                          style: textTheme.headlineMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: isGrid ? 'Xem dạng danh sách' : 'Xem dạng lưới',
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          ref.read(isGridViewProvider.notifier).state = !isGrid;
                        },
                        icon: Icon(
                          isGrid
                              ? Icons.view_list_rounded
                              : Icons.grid_view_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cài đặt',
                        onPressed: () => context.push('/settings'),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                    ],
                  ),
                ),

                // Search bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      ref.read(searchQueryProvider.notifier).state = value;
                    },
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm tài liệu...',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: colors.textTertiary,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Xóa tìm kiếm',
                              onPressed: () {
                                _searchController.clear();
                                ref.read(searchQueryProvider.notifier).state = '';
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            )
                          : null,
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.sm),

                // Folder Filter Chips
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _FolderFilterChip(
                        label: 'Tất cả',
                        selected: selectedFolderId == null,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(selectedFolderIdProvider.notifier).state =
                              null;
                        },
                      ),
                      const SizedBox(width: 8),
                      ...folders.map(
                        (folder) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _FolderFilterChip(
                            label: folder.name,
                            dotColor: AppTheme.parseHex(folder.colorHex),
                            selected: selectedFolderId == folder.id,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(selectedFolderIdProvider.notifier)
                                  .state = folder.id;
                            },
                          ),
                        ),
                      ),
                      ActionChip(
                        avatar: Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        label: Text(
                          'Thư mục',
                          style: textTheme.labelLarge?.copyWith(
                            fontSize: 13,
                            color: colors.primary,
                          ),
                        ),
                        onPressed: _showCreateFolderDialog,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xs),

                // Document Grid / List Content
                Expanded(
                  child: docsAsync.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    error: (err, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 40,
                              color: colors.danger,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Không thể tải danh sách tài liệu',
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$err',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    data: (docs) {
                      if (docs.isEmpty) {
                        return _EmptyHomeState(
                          isFiltered:
                              _searchController.text.trim().isNotEmpty ||
                                  selectedFolderId != null,
                          onScan: () => _startScan(fromGallery: false),
                        );
                      }

                      if (isGrid) {
                        final width = MediaQuery.sizeOf(context).width;
                        final crossAxisCount = width >= 720 ? 3 : 2;
                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.72,
                          ),
                          itemCount: docs.length,
                          itemBuilder: (_, index) {
                            final doc = docs[index];
                            return DocumentCard(
                              document: doc,
                              folder: doc.folderId != null
                                  ? folderMap[doc.folderId]
                                  : null,
                              isGrid: true,
                              onTap: () => context.push('/document/${doc.id}'),
                              onAction: (action) =>
                                  _handleDocumentAction(doc, action, folders),
                            );
                          },
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
                        itemCount: docs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, index) {
                          final doc = docs[index];
                          return DocumentCard(
                            document: doc,
                            folder: doc.folderId != null
                                ? folderMap[doc.folderId]
                                : null,
                            isGrid: false,
                            onTap: () => context.push('/document/${doc.id}'),
                            onAction: (action) =>
                                _handleDocumentAction(doc, action, folders),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Floating bottom Scan & Import bar
          Positioned(
            right: 16,
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: colors.surface,
                  elevation: 4,
                  shadowColor: Colors.black.withValues(alpha: 0.14),
                  shape: StadiumBorder(
                    side: BorderSide(color: colors.border),
                  ),
                  child: InkWell(
                    onTap: () => _startScan(fromGallery: true),
                    customBorder: const StadiumBorder(),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Icon(
                            Icons.photo_library_outlined,
                            size: 20,
                            color: colors.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Nhập ảnh',
                            style: textTheme.labelLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: colors.primary,
                  elevation: 6,
                  shadowColor: colors.primary.withValues(alpha: 0.35),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    onTap: () => _startScan(fromGallery: false),
                    customBorder: const StadiumBorder(),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.document_scanner_rounded,
                            size: 21,
                            color: colors.onPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Quét ngay',
                            style: textTheme.labelLarge?.copyWith(
                              color: colors.onPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          BusyOverlay(
            visible: scannerState.isBusy,
            message: scannerState.statusMessage,
            progress: scannerState.progress,
          ),
        ],
      ),
    );
  }
}

class _FolderFilterChip extends StatelessWidget {
  const _FolderFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      avatar: dotColor != null
          ? Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            )
          : null,
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 13,
              color: selected ? colors.onPrimaryContainer : colors.textPrimary,
            ),
      ),
      side: BorderSide(
        color: selected ? colors.primary.withValues(alpha: 0.35) : colors.border,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _EmptyHomeState extends StatelessWidget {
  const _EmptyHomeState({
    required this.isFiltered,
    required this.onScan,
  });

  final bool isFiltered;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                isFiltered
                    ? Icons.search_off_rounded
                    : Icons.document_scanner_outlined,
                size: 40,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              isFiltered
                  ? 'Không tìm thấy tài liệu'
                  : 'Chưa có tài liệu nào',
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isFiltered
                  ? 'Thử đổi từ khóa tìm kiếm hoặc chọn thư mục khác.'
                  : 'Quét giấy tờ, hợp đồng hoặc hóa đơn nhanh chóng và xuất PDF sắc nét.',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (!isFiltered) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.document_scanner_rounded, size: 20),
                label: const Text('Quét tài liệu đầu tiên'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
