import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/theme.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/file_storage_service.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/motion_widgets.dart';
import '../../../core/widgets/permission_dialog.dart';
import '../../pdf_export/presentation/export_pdf_sheet.dart';
import '../../scanner/application/scanner_controller.dart';
import '../../settings/application/settings_controller.dart';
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
  final ScrollController _scrollController = ScrollController();
  bool _dockVisible = true;
  bool _mergeMode = false;
  final List<String> _selectedMergeIds = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    final dir = _scrollController.position.userScrollDirection;
    if (dir == ScrollDirection.reverse && _dockVisible) {
      setState(() => _dockVisible = false);
    } else if (dir == ScrollDirection.forward && !_dockVisible) {
      setState(() => _dockVisible = true);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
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

  Future<void> _startIdCardScan() async {
    final colors = context.colors;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'รวมบัตรประชาชนหน้า–หลัง',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'เลือก 2 รูป (ด้านหน้าและด้านหลัง) เพื่อจัดวางลงหน้า A4 อย่างสวยงาม',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: PastelIconBadge(
                  icon: PhosphorIconsDuotone.images,
                  backgroundColor: colors.primaryContainer,
                  iconColor: colors.primary,
                ),
                title: const Text('เลือก 2 รูปจากคลังรูปภาพ'),
                onTap: () => Navigator.of(ctx).pop(true),
              ),
              ListTile(
                leading: PastelIconBadge(
                  icon: PhosphorIconsDuotone.scan,
                  backgroundColor: colors.cutePinkContainer,
                  iconColor: colors.cutePink,
                ),
                title: const Text('ถ่ายด้วยกล้อง VisionKit'),
                onTap: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final scanner = ref.read(documentScannerServiceProvider);
    final picked = choice
        ? await scanner.importFromGallery(maxPages: 2)
        : await scanner.scanFromCamera(maxPages: 2);
    if (!mounted) return;

    if (picked is AppSuccess<List<String>> && picked.value.length >= 2) {
      final frontBytes = await FileStorageService.readBytes(picked.value[0]);
      final backBytes = await FileStorageService.readBytes(picked.value[1]);
      final res = await ref
          .read(scannerControllerProvider.notifier)
          .createIdCardDocument(
            frontBytes: frontBytes,
            backBytes: backBytes,
            folderId: ref.read(selectedFolderIdProvider),
          );
      if (!choice) {
        final storage = ref.read(fileStorageServiceProvider);
        for (final path in picked.value) {
          await storage.deletePluginTempFileIfSafe(path);
        }
      }
      if (!mounted) return;
      if (res is AppSuccess<String>) {
        await HapticFeedback.mediumImpact();
        if (mounted) await context.push('/document/${res.value}');
      } else if (res is AppFailure<String>) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message)),
        );
      }
    } else if (picked is AppSuccess<List<String>>) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเลือกให้ครบ 2 รูป (ด้านหน้าและด้านหลัง)'),
        ),
      );
    } else if (picked is AppPermissionDenied<List<String>>) {
      await showPermissionDeniedDialog(
        context,
        message: picked.message,
        isCamera: picked.isCamera,
      );
    }
  }

  Future<void> _showSortSheet() async {
    final current = ref.read(settingsControllerProvider).sortOrder;
    final colors = context.colors;
    final picked = await showModalBottomSheet<DocumentSortOrder>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('จัดเรียงเอกสาร', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              ...DocumentSortOrder.values.map(
                (order) => ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  title: Text(order.displayName),
                  trailing: order == current
                      ? PhosphorIcon(
                          PhosphorIconsBold.check,
                          color: colors.primary,
                          size: 18,
                        )
                      : null,
                  onTap: () => Navigator.of(ctx).pop(order),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) {
      await HapticFeedback.selectionClick();
      await ref.read(settingsControllerProvider.notifier).setSortOrder(picked);
    }
  }

  Future<void> _performMerge() async {
    if (_selectedMergeIds.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกอย่างน้อย 2 เอกสารเพื่อรวม')),
      );
      return;
    }

    final titleController = TextEditingController(text: 'เอกสารที่รวมแล้ว');
    var deleteOriginals = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('รวม ${_selectedMergeIds.length} เอกสาร'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'ชื่อเอกสารใหม่'),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ลบเอกสารต้นฉบับหลังรวมเสร็จ'),
                value: deleteOriginals,
                onChanged: (v) =>
                    setDialogState(() => deleteOriginals = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('รวมเลย'),
            ),
          ],
        ),
      ),
    );

    final title = titleController.text.trim();
    titleController.dispose();
    if (confirmed != true || !mounted) return;

    await HapticFeedback.mediumImpact();
    final newDocId = await ref.read(documentRepositoryProvider).mergeDocuments(
          sourceDocumentIds: [..._selectedMergeIds],
          newTitle: title.isEmpty ? 'เอกสารที่รวมแล้ว' : title,
          folderId: ref.read(selectedFolderIdProvider),
          deleteOriginals: deleteOriginals,
        );
    if (!mounted) return;
    setState(() {
      _mergeMode = false;
      _selectedMergeIds.clear();
    });
    await context.push('/document/$newDocId');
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
            const SnackBar(content: Text('เอกสารนี้ยังไม่มีหน้าสำหรับส่งออก PDF')),
          );
          return;
        }
        await showExportPdfSheet(context, document: doc, pages: pages);
      case DocumentCardAction.delete:
        await _moveToTrashWithUndo(doc);
    }
  }

  Future<void> _moveToTrashWithUndo(DocumentSummary doc) async {
    await HapticFeedback.mediumImpact();
    final repo = ref.read(documentRepositoryProvider);
    await repo.moveToTrash(doc.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ย้าย "${doc.title}" ไปที่ถังขยะแล้ว'),
        action: SnackBarAction(
          label: 'เลิกทำ',
          onPressed: () => repo.restoreFromTrash(doc.id),
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(DocumentSummary doc) async {
    final controller = TextEditingController(text: doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เปลี่ยนชื่อเอกสาร'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'กรอกชื่อเอกสาร'),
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

    if (newName != null && newName.isNotEmpty && newName != doc.title) {
      await ref.read(documentRepositoryProvider).renameDocument(doc.id, newName);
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
              Text('ย้ายไปโฟลเดอร์', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const PhosphorIcon(PhosphorIconsRegular.folderDashed),
                title: const Text('ไม่มีโฟลเดอร์'),
                trailing: doc.folderId == null
                    ? PhosphorIcon(
                        PhosphorIconsBold.check,
                        color: colors.primary,
                      )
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
                  leading: PhosphorIcon(
                    PhosphorIconsFill.folder,
                    color: AppTheme.parseHex(folder.colorHex),
                  ),
                  title: Text(folder.name),
                  trailing: doc.folderId == folder.id
                      ? PhosphorIcon(
                          PhosphorIconsBold.check,
                          color: colors.primary,
                        )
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

  Future<void> _showFolderFormDialog({FolderItem? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    var selectedHex = existing?.colorHex ?? AppConstants.folderPaletteHex.first;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'โฟลเดอร์ใหม่' : 'แก้ไขโฟลเดอร์',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'ชื่อโฟลเดอร์'),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: AppConstants.folderPaletteHex.map((hex) {
                  final color = AppTheme.parseHex(hex);
                  final isSelected = hex == selectedHex;
                  return CuteTapBounce(
                    onTap: () => setDialogState(() => selectedHex = hex),
                    child: Container(
                      width: 34,
                      height: 34,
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
                          ? const Center(
                              child: PhosphorIcon(
                                PhosphorIconsBold.check,
                                size: 15,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('delete'),
                child: Text(
                  'ลบ',
                  style: TextStyle(color: ctx.colors.danger),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: Text(existing == null ? 'สร้าง' : 'บันทึก'),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    nameController.dispose();

    final repo = ref.read(documentRepositoryProvider);
    if (action == 'save' && name.isNotEmpty) {
      if (existing == null) {
        await repo.createFolder(name: name, colorHex: selectedHex);
      } else {
        await repo.updateFolder(
          folderId: existing.id,
          name: name,
          colorHex: selectedHex,
        );
      }
    } else if (action == 'delete' && existing != null) {
      await repo.deleteFolder(existing.id);
      if (ref.read(selectedFolderIdProvider) == existing.id) {
        ref.read(selectedFolderIdProvider.notifier).state = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                // Cute Minimal Top Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                  child: Row(
                    children: [
                      PastelIconBadge(
                        icon: PhosphorIconsDuotone.scan,
                        backgroundColor: colors.primaryContainer,
                        iconColor: colors.primary,
                        size: 40,
                        iconSize: 22,
                        radius: 14,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _mergeMode
                              ? 'เลือก ${_selectedMergeIds.length} เอกสาร'
                              : AppConstants.appName,
                          style: textTheme.headlineMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_mergeMode) ...[
                        FilledButton(
                          onPressed: _performMerge,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(64, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: const Text('รวม'),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'ยกเลิก',
                          onPressed: () => setState(() {
                            _mergeMode = false;
                            _selectedMergeIds.clear();
                          }),
                          icon: const PhosphorIcon(PhosphorIconsRegular.x),
                        ),
                      ] else ...[
                        AnimatedThemeToggle(
                          isDark: isDark,
                          onToggle: () {
                            ref
                                .read(settingsControllerProvider.notifier)
                                .setThemeMode(
                                  isDark ? ThemeMode.light : ThemeMode.dark,
                                );
                          },
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'จัดเรียง',
                          onPressed: _showSortSheet,
                          icon: const PhosphorIcon(
                            PhosphorIconsRegular.arrowsDownUp,
                          ),
                        ),
                        IconButton(
                          tooltip: isGrid ? 'มุมมองรายการ' : 'มุมมองตาราง',
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref.read(isGridViewProvider.notifier).state =
                                !isGrid;
                          },
                          icon: PhosphorIcon(
                            isGrid
                                ? PhosphorIconsRegular.listBullets
                                : PhosphorIconsRegular.squaresFour,
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'เพิ่มเติม',
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          icon: const PhosphorIcon(
                            PhosphorIconsBold.dotsThreeVertical,
                          ),
                          onSelected: (value) {
                            if (value == 'merge') {
                              setState(() {
                                _mergeMode = true;
                                _selectedMergeIds.clear();
                              });
                            } else if (value == 'id_card') {
                              _startIdCardScan();
                            } else if (value == 'trash') {
                              context.push('/trash');
                            } else if (value == 'settings') {
                              context.push('/settings');
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'id_card',
                              child: Row(
                                children: [
                                  PhosphorIcon(
                                    PhosphorIconsDuotone.identificationCard,
                                    size: 19,
                                  ),
                                  SizedBox(width: 10),
                                  Text('รวมบัตรประชาชน 2 ด้าน'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'merge',
                              child: Row(
                                children: [
                                  PhosphorIcon(
                                    PhosphorIconsRegular.intersect,
                                    size: 19,
                                  ),
                                  SizedBox(width: 10),
                                  Text('รวมหลายเอกสาร'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'trash',
                              child: Row(
                                children: [
                                  PhosphorIcon(
                                    PhosphorIconsRegular.trash,
                                    size: 19,
                                  ),
                                  SizedBox(width: 10),
                                  Text('ถังขยะ'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'settings',
                              child: Row(
                                children: [
                                  PhosphorIcon(
                                    PhosphorIconsDuotone.gearSix,
                                    size: 19,
                                  ),
                                  SizedBox(width: 10),
                                  Text('การตั้งค่า'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // Soft Search bar (title + OCR text)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
                      boxShadow: colors.softShadow,
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        ref.read(searchQueryProvider.notifier).state = value;
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: 'ค้นหาเอกสาร...',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(left: 14, right: 8),
                          child: PhosphorIcon(
                            PhosphorIconsRegular.magnifyingGlass,
                            size: 19,
                            color: colors.textTertiary,
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'ล้างคำค้นหา',
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(searchQueryProvider.notifier).state =
                                      '';
                                  setState(() {});
                                },
                                icon: const PhosphorIcon(
                                  PhosphorIconsBold.x,
                                  size: 16,
                                ),
                              )
                            : null,
                      ),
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
                        label: 'ทั้งหมด',
                        selected: selectedFolderId == null,
                        onTap: () {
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
                              ref
                                  .read(selectedFolderIdProvider.notifier)
                                  .state = folder.id;
                            },
                            onLongPress: () =>
                                _showFolderFormDialog(existing: folder),
                          ),
                        ),
                      ),
                      CuteTapBounce(
                        onTap: () => _showFolderFormDialog(),
                        child: Container(
                          height: 36,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: colors.cutePinkContainer,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.pillRadius),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PhosphorIcon(
                                PhosphorIconsBold.plus,
                                size: 14,
                                color: colors.cutePink,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'โฟลเดอร์ใหม่',
                                style: textTheme.labelLarge?.copyWith(
                                  fontSize: 12.5,
                                  color: colors.cutePink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xs),

                // Morphing Grid <-> List Content
                Expanded(
                  child: docsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text('ไม่สามารถโหลดเอกสารได้: $err'),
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

                      return AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        child: isGrid
                            ? _buildGrid(docs, folderMap, colors)
                            : _buildList(docs, folderMap, colors),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          if (!_mergeMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 14 + MediaQuery.paddingOf(context).bottom,
              child: Center(
                child: FloatingPillDock(
                  visible: _dockVisible,
                  onImportGallery: () => _startScan(fromGallery: true),
                  onScanCamera: () => _startScan(fromGallery: false),
                ),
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

  Widget _buildGrid(
    List<DocumentSummary> docs,
    Map<String, FolderItem> folderMap,
    AppColors colors,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = width >= 720 ? 3 : 2;
    return GridView.builder(
      key: const ValueKey('grid-view'),
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.72,
      ),
      itemCount: docs.length,
      itemBuilder: (_, index) {
        final doc = docs[index];
        final selectedForMerge = _selectedMergeIds.contains(doc.id);
        return StaggeredEntrance(
          index: index,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DocumentCard(
                document: doc,
                folder: doc.folderId != null ? folderMap[doc.folderId] : null,
                isGrid: true,
                onTap: () {
                  if (_mergeMode) {
                    setState(() {
                      if (selectedForMerge) {
                        _selectedMergeIds.remove(doc.id);
                      } else {
                        _selectedMergeIds.add(doc.id);
                      }
                    });
                  } else {
                    context.push('/document/${doc.id}');
                  }
                },
                onAction: (action) => _handleDocumentAction(
                  doc,
                  action,
                  folderMap.values.toList(),
                ),
              ),
              if (_mergeMode)
                Positioned(
                  top: 8,
                  right: 8,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor:
                        selectedForMerge ? colors.primary : colors.surface,
                    child: selectedForMerge
                        ? Text(
                            '${_selectedMergeIds.indexOf(doc.id) + 1}',
                            style: TextStyle(
                              color: colors.onPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildList(
    List<DocumentSummary> docs,
    Map<String, FolderItem> folderMap,
    AppColors colors,
  ) {
    return ListView.separated(
      key: const ValueKey('list-view'),
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
      itemCount: docs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final doc = docs[index];
        final selectedForMerge = _selectedMergeIds.contains(doc.id);
        return StaggeredEntrance(
          index: index,
          child: Stack(
            children: [
              DocumentCard(
                document: doc,
                folder: doc.folderId != null ? folderMap[doc.folderId] : null,
                isGrid: false,
                onTap: () {
                  if (_mergeMode) {
                    setState(() {
                      if (selectedForMerge) {
                        _selectedMergeIds.remove(doc.id);
                      } else {
                        _selectedMergeIds.add(doc.id);
                      }
                    });
                  } else {
                    context.push('/document/${doc.id}');
                  }
                },
                onAction: (action) => _handleDocumentAction(
                  doc,
                  action,
                  folderMap.values.toList(),
                ),
              ),
              if (_mergeMode)
                Positioned(
                  top: 8,
                  right: 8,
                  child: CircleAvatar(
                    radius: 12,
                    backgroundColor: selectedForMerge
                        ? colors.primary
                        : colors.surfaceSubtle,
                    child: selectedForMerge
                        ? Text(
                            '${_selectedMergeIds.indexOf(doc.id) + 1}',
                            style: TextStyle(
                              color: colors.onPrimary,
                              fontSize: 11,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FolderFilterChip extends StatelessWidget {
  const _FolderFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.dotColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CuteTapBounce(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 36,
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? colors.primaryContainer : colors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
          border: Border.all(
            color: selected
                ? colors.primary.withValues(alpha: 0.4)
                : colors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 12.5,
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.textPrimary,
                  ),
            ),
          ],
        ),
      ),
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
            FloatingEmptyBadge(
              icon: isFiltered
                  ? PhosphorIconsDuotone.magnifyingGlass
                  : PhosphorIconsDuotone.files,
              backgroundColor:
                  isFiltered ? colors.cutePinkContainer : colors.primaryContainer,
              iconColor: isFiltered ? colors.cutePink : colors.primary,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              isFiltered ? 'ไม่พบเอกสารที่ค้นหา' : 'ยังไม่มีเอกสารเลย',
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isFiltered
                  ? 'ลองเปลี่ยนคำค้นหาหรือเลือกโฟลเดอร์อื่นดูนะ'
                  : 'สแกนเอกสาร สัญญา หรือใบเสร็จได้ง่าย ๆ แล้วส่งออกเป็น PDF คมชัดทันที',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (!isFiltered) ...[
              const SizedBox(height: AppSpacing.lg),
              CuteTapBounce(
                onTap: onScan,
                child: FilledButton.icon(
                  onPressed: onScan,
                  icon: const PhosphorIcon(PhosphorIconsBold.scan, size: 19),
                  label: const Text('สแกนเอกสารฉบับแรก'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
