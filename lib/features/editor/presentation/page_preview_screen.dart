import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_result.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/services/ocr_service.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/motion_widgets.dart';
import '../../../core/widgets/permission_dialog.dart';
import '../../../core/widgets/platform_image.dart';
import '../../documents/application/documents_providers.dart';
import '../../documents/domain/document_models.dart';
import '../../pdf_export/data/pdf_export_service.dart';
import '../../scanner/application/scanner_controller.dart';
import '../application/editor_controller.dart';
import '../domain/page_overlay.dart';
import 'manual_crop_screen.dart';
import 'page_overlay_editor.dart';
import 'signature_pad_screen.dart';

class PagePreviewScreen extends ConsumerStatefulWidget {
  const PagePreviewScreen({
    super.key,
    required this.documentId,
    required this.initialPageId,
  });

  final String documentId;
  final String initialPageId;

  @override
  ConsumerState<PagePreviewScreen> createState() => _PagePreviewScreenState();
}

class _PagePreviewScreenState extends ConsumerState<PagePreviewScreen> {
  static const _uuid = Uuid();
  PageController? _pageController;
  Timer? _debounceTimer;
  int _currentIndex = 0;
  bool _initialized = false;
  bool _comparingOriginal = false;
  bool _isRendering = false;
  bool _isRunningOcr = false;

  DocumentFilterType _filterType = DocumentFilterType.original;
  double _brightness = 0.0;
  double _contrast = 1.0;

  String? _loadedPageKey;
  Map<DocumentFilterType, Uint8List> _stripPreviews = const {};
  String? _renderedPath;
  String? _selectedOverlayId;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _pageController?.dispose();
    super.dispose();
  }

  void _syncControlsWithPage(DocumentPageItem page, List<DocumentPageItem> all) {
    final key =
        '${page.id}_${page.rotationQuarterTurns}_${page.originalImagePath}';
    if (_loadedPageKey == key) return;
    _loadedPageKey = key;

    _filterType = page.filterType;
    _brightness = page.brightness;
    _contrast = page.contrast;
    _renderedPath = page.processedImagePath;

    _loadStripPreviews(page);
    // Pre-cache adjacent page for silky swiping.
    if (_currentIndex + 1 < all.length) {
      _preCachePage(all[_currentIndex + 1]);
    }
  }

  Future<void> _preCachePage(DocumentPageItem next) async {
    if (next.processedImagePath != null) return;
    try {
      final storage = ref.read(fileStorageServiceProvider);
      final dir = await storage.processedDir(next.documentId);
      await ref.read(imageFilterServiceProvider).renderToCache(
            pageId: next.id,
            originalPath: next.originalImagePath,
            outputDir: dir,
            params: next.toProcessParams(maxDimension: 1280, jpegQuality: 84),
          );
    } catch (_) {
      // Non-fatal pre-cache.
    }
  }

  Future<void> _loadStripPreviews(DocumentPageItem page) async {
    try {
      final service = ref.read(imageFilterServiceProvider);
      final map = await service.buildFilterStripPreviews(
        originalPath: page.originalImagePath,
        rotationQuarterTurns: page.rotationQuarterTurns,
      );
      if (!mounted) return;
      if (_loadedPageKey ==
          '${page.id}_${page.rotationQuarterTurns}_${page.originalImagePath}') {
        setState(() => _stripPreviews = map);
      }
    } catch (_) {
      // Labels remain visible even if preview fails.
    }
  }

  void _scheduleFilterRender(DocumentPageItem page) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 50), () {
      if (mounted) _applyFilterNow(page);
    });
  }

  Future<void> _applyFilterNow(DocumentPageItem page) async {
    setState(() => _isRendering = true);
    try {
      final path =
          await ref.read(editorControllerProvider.notifier).applyFilterToPage(
                page: page,
                filterType: _filterType,
                brightness: _brightness,
                contrast: _contrast,
              );
      if (!mounted) return;
      setState(() => _renderedPath = path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถใช้ฟิลเตอร์ได้: $e')),
      );
    } finally {
      if (mounted) setState(() => _isRendering = false);
    }
  }

  Future<void> _rotateCurrent(DocumentPageItem page) async {
    await HapticFeedback.selectionClick();
    await ref.read(editorControllerProvider.notifier).rotatePage90(page);
    if (!mounted) return;
    _loadedPageKey = null;
    setState(() => _renderedPath = null);
    await _applyFilterNow(
      DocumentPageItem(
        id: page.id,
        documentId: page.documentId,
        orderIndex: page.orderIndex,
        originalImagePath: page.originalImagePath,
        preCropImagePath: page.preCropImagePath,
        processedImagePath: null,
        thumbnailPath: page.thumbnailPath,
        filterType: _filterType,
        brightness: _brightness,
        contrast: _contrast,
        rotationQuarterTurns: (page.rotationQuarterTurns + 1) % 4,
        overlaysJson: page.overlaysJson,
        ocrText: page.ocrText,
        createdAt: page.createdAt,
      ),
    );
  }

  Future<void> _openManualCrop(DocumentPageItem page) async {
    final source = page.preCropImagePath ?? page.originalImagePath;
    final croppedBytes = await Navigator.of(context).push<Uint8List?>(
      MaterialPageRoute(
        builder: (_) => ManualCropScreen(
          sourceImagePath: source,
          title: 'ครอบตัดใหม่',
        ),
      ),
    );
    if (croppedBytes == null || !mounted) return;
    setState(() => _isRendering = true);
    try {
      await ref.read(editorControllerProvider.notifier).saveCroppedPageBytes(
            page: page,
            croppedBytes: croppedBytes,
          );
      _loadedPageKey = null;
      if (mounted) {
        setState(() => _renderedPath = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('อัปเดตพื้นที่ครอบตัดแล้ว')),
        );
      }
    } finally {
      if (mounted) setState(() => _isRendering = false);
    }
  }

  Future<void> _replacePage(DocumentPageItem page) async {
    final choice = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('เปลี่ยนรูปภาพหน้านี้', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                leading: const PhosphorIcon(PhosphorIconsDuotone.scan),
                title: const Text('ถ่ายใหม่ด้วยกล้อง'),
                onTap: () => Navigator.of(ctx).pop(false),
              ),
              ListTile(
                leading: const PhosphorIcon(PhosphorIconsDuotone.images),
                title: const Text('เลือกจากคลังรูปภาพ'),
                onTap: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final scanner = ref.read(documentScannerServiceProvider);
    final res = choice
        ? await scanner.importFromGallery(maxPages: 1)
        : await scanner.scanFromCamera(maxPages: 1);
    if (!mounted) return;

    switch (res) {
      case AppSuccess<List<String>>(:final value) when value.isNotEmpty:
        setState(() => _isRendering = true);
        try {
          await ref.read(editorControllerProvider.notifier).replacePageFromPath(
                page: page,
                newSourcePath: value.first,
                cleanIfPluginTemp: !choice,
              );
          _loadedPageKey = null;
          if (mounted) {
            setState(() => _renderedPath = null);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('เปลี่ยนรูปภาพหน้านี้เรียบร้อยแล้ว')),
            );
          }
        } finally {
          if (mounted) setState(() => _isRendering = false);
        }
      case AppPermissionDenied<List<String>>(:final message, :final isCamera):
        await showPermissionDeniedDialog(
          context,
          message: message,
          isCamera: isCamera,
        );
      case AppFailure<List<String>>(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      default:
        break;
    }
  }

  Future<void> _addSignature(DocumentPageItem page) async {
    final pngBytes = await Navigator.of(context).push<Uint8List?>(
      MaterialPageRoute(builder: (_) => const SignaturePadScreen()),
    );
    if (pngBytes == null || !mounted) return;

    final storage = ref.read(fileStorageServiceProvider);
    final sigDir = await storage.signaturesDir();
    final sigId = _uuid.v4();
    final sigPath = FileStorageService.joinPath(sigDir, '$sigId.png');
    await FileStorageService.writeBytes(sigPath, pngBytes);

    final newOverlay = PageOverlay(
      id: sigId,
      type: PageOverlayType.signature,
      x: 0.52,
      y: 0.72,
      width: 0.36,
      height: 0.14,
      signaturePath: sigPath,
    );
    final updated = [...page.overlays, newOverlay];
    await ref.read(documentRepositoryProvider).updatePageOverlays(
          documentId: page.documentId,
          pageId: page.id,
          overlaysJson: PageOverlay.encodeList(updated),
        );
    if (mounted) setState(() => _selectedOverlayId = sigId);
  }

  Future<void> _addRedact(DocumentPageItem page, RedactStyle style) async {
    final ov = PageOverlay(
      id: _uuid.v4(),
      type: PageOverlayType.redact,
      x: 0.2,
      y: 0.42,
      width: 0.45,
      height: 0.08,
      redactStyle: style,
    );
    final updated = [...page.overlays, ov];
    await ref.read(documentRepositoryProvider).updatePageOverlays(
          documentId: page.documentId,
          pageId: page.id,
          overlaysJson: PageOverlay.encodeList(updated),
        );
    if (mounted) setState(() => _selectedOverlayId = ov.id);
  }

  Future<void> _updateOverlay(
    DocumentPageItem page,
    PageOverlay updatedOverlay,
  ) async {
    final updated = [
      for (final o in page.overlays)
        if (o.id == updatedOverlay.id) updatedOverlay else o,
    ];
    await ref.read(documentRepositoryProvider).updatePageOverlays(
          documentId: page.documentId,
          pageId: page.id,
          overlaysJson: PageOverlay.encodeList(updated),
        );
  }

  Future<void> _deleteOverlay(DocumentPageItem page, String overlayId) async {
    final updated = page.overlays.where((o) => o.id != overlayId).toList();
    await ref.read(documentRepositoryProvider).updatePageOverlays(
          documentId: page.documentId,
          pageId: page.id,
          overlaysJson: PageOverlay.encodeList(updated),
        );
    if (mounted) setState(() => _selectedOverlayId = null);
  }

  Future<void> _runOcr(DocumentPageItem page) async {
    setState(() => _isRunningOcr = true);
    try {
      final res =
          await const PlatformOcrService().recognizeText(page.originalImagePath);
      if (!mounted) return;
      switch (res) {
        case AppSuccess<String>(:final value):
          await ref.read(documentRepositoryProvider).updatePageOcrText(
                documentId: page.documentId,
                pageId: page.id,
                ocrText: value,
              );
          if (!mounted) return;
          await _showOcrSheet(value);
        case AppFailure<String>(:final message):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        default:
          break;
      }
    } finally {
      if (mounted) setState(() => _isRunningOcr = false);
    }
  }

  Future<void> _showOcrSheet(String text) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ข้อความที่สแกนได้ (OCR)',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(child: SelectableText(text)),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (!mounted) return;
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('คัดลอกข้อความแล้ว')),
                  );
                },
                icon: const PhosphorIcon(PhosphorIconsBold.copy, size: 18),
                label: const Text('คัดลอกทั้งหมด'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _savePageToGallery(DocumentPageItem page) async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('การบันทึกลงคลังรูปภาพรองรับเฉพาะ iOS / Android'),
        ),
      );
      return;
    }
    setState(() => _isRendering = true);
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: false);
      if (!hasAccess) {
        final ok = await Gal.requestAccess(toAlbum: false);
        if (!ok) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('ยังไม่ได้รับสิทธิ์บันทึกรูปภาพ')),
            );
          }
          return;
        }
      }
      final bytes = await PdfExportService.renderSinglePageBytes(page);
      await Gal.putImageBytes(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกรูปภาพลงคลังเรียบร้อยแล้ว')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถบันทึกรูปภาพได้: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isRendering = false);
    }
  }

  Future<void> _deleteCurrent(
    List<DocumentPageItem> pages,
    DocumentPageItem page,
  ) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบหน้านี้?'),
        content: const Text('หน้านี้จะถูกลบออกจากเอกสารอย่างถาวร'),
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
    if (confirmed != true || !mounted) return;

    await HapticFeedback.mediumImpact();
    await ref.read(editorControllerProvider.notifier).deletePage(
          documentId: widget.documentId,
          pageId: page.id,
        );
    if (!mounted) return;
    if (pages.length <= 1) {
      Navigator.of(context).pop();
    } else if (_currentIndex >= pages.length - 1) {
      setState(() {
        _currentIndex = (pages.length - 2).clamp(0, pages.length - 2);
        _loadedPageKey = null;
      });
    }
  }

  Future<void> _applyToAll(List<DocumentPageItem> pages) async {
    await HapticFeedback.mediumImpact();
    await ref.read(editorControllerProvider.notifier).applyFilterToAllPages(
          pages: pages,
          filterType: _filterType,
          brightness: _brightness,
          contrast: _contrast,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'ใช้ฟิลเตอร์ "${_filterType.displayName}" กับทั้ง ${pages.length} หน้าแล้ว',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final pagesAsync = ref.watch(documentPagesProvider(widget.documentId));
    final editorState = ref.watch(editorControllerProvider);

    return pagesAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('เกิดข้อผิดพลาด: $err')),
      ),
      data: (pages) {
        if (pages.isEmpty) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('ไม่มีหน้าเอกสารเหลืออยู่')),
          );
        }

        if (!_initialized) {
          final foundIndex =
              pages.indexWhere((p) => p.id == widget.initialPageId);
          _currentIndex = foundIndex >= 0 ? foundIndex : 0;
          _pageController = PageController(initialPage: _currentIndex);
          _initialized = true;
        }
        if (_currentIndex >= pages.length) {
          _currentIndex = pages.length - 1;
        }

        final activePage = pages[_currentIndex];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncControlsWithPage(activePage, pages);
        });

        return Scaffold(
          backgroundColor: colors.previewStage,
          appBar: AppBar(
            backgroundColor: colors.previewStage,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              'หน้า ${_currentIndex + 1} / ${pages.length}',
              style: textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
            actions: [
              IconButton(
                tooltip: 'หมุน 90°',
                onPressed: () => _rotateCurrent(activePage),
                icon: const PhosphorIcon(
                  PhosphorIconsRegular.arrowClockwise,
                  color: Colors.white,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'เครื่องมือหน้า',
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                icon: const PhosphorIcon(
                  PhosphorIconsBold.dotsThree,
                  color: Colors.white,
                ),
                onSelected: (v) {
                  if (v == 'crop') {
                    _openManualCrop(activePage);
                  } else if (v == 'replace') {
                    _replacePage(activePage);
                  } else if (v == 'sign') {
                    _addSignature(activePage);
                  } else if (v == 'redact_black') {
                    _addRedact(activePage, RedactStyle.black);
                  } else if (v == 'redact_blur') {
                    _addRedact(activePage, RedactStyle.blur);
                  } else if (v == 'ocr') {
                    _runOcr(activePage);
                  } else if (v == 'save_gallery') {
                    _savePageToGallery(activePage);
                  } else if (v == 'delete') {
                    _deleteCurrent(pages, activePage);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'crop',
                    child: _MenuRow(PhosphorIconsRegular.crop, 'ครอบตัดใหม่'),
                  ),
                  const PopupMenuItem(
                    value: 'replace',
                    child: _MenuRow(
                      PhosphorIconsRegular.arrowsClockwise,
                      'ถ่ายใหม่ / เปลี่ยนรูป',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'sign',
                    child: _MenuRow(
                      PhosphorIconsDuotone.penNib,
                      'เพิ่มลายเซ็น',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'redact_black',
                    child: _MenuRow(
                      PhosphorIconsRegular.eyeSlash,
                      'ปิดทับสีดำ',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'redact_blur',
                    child: _MenuRow(
                      PhosphorIconsRegular.drop,
                      'เบลอข้อมูลสำคัญ',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'ocr',
                    child: _MenuRow(
                      PhosphorIconsDuotone.textT,
                      'อ่านข้อความ (OCR)',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'save_gallery',
                    child: _MenuRow(
                      PhosphorIconsRegular.downloadSimple,
                      'บันทึกลงคลังรูปภาพ',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        PhosphorIcon(
                          PhosphorIconsRegular.trash,
                          size: 18,
                          color: colors.danger,
                        ),
                        const SizedBox(width: 10),
                        Text('ลบหน้านี้', style: TextStyle(color: colors.danger)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        PageView.builder(
                          controller: _pageController,
                          itemCount: pages.length,
                          onPageChanged: (index) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _currentIndex = index;
                              _loadedPageKey = null;
                              _stripPreviews = const {};
                              _renderedPath = pages[index].processedImagePath;
                              _selectedOverlayId = null;
                            });
                            _syncControlsWithPage(pages[index], pages);
                          },
                          itemBuilder: (_, index) {
                            final page = pages[index];
                            final isCurrent = index == _currentIndex;
                            final displayPath =
                                (_comparingOriginal && isCurrent)
                                    ? page.originalImagePath
                                    : ((isCurrent
                                            ? _renderedPath
                                            : page.processedImagePath) ??
                                        page.originalImagePath);

                            final applyWidgetRotation = displayPath ==
                                    page.originalImagePath ||
                                (_comparingOriginal && isCurrent);

                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedOverlayId = null),
                              onLongPressStart: (_) {
                                HapticFeedback.selectionClick();
                                setState(() => _comparingOriginal = true);
                              },
                              onLongPressEnd: (_) {
                                setState(() => _comparingOriginal = false);
                              },
                              child: InteractiveViewer(
                                minScale: 1.0,
                                maxScale: 4.0,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Stack(
                                      fit: StackFit.loose,
                                      children: [
                                        Hero(
                                          tag: index == 0
                                              ? 'doc-cover-${page.documentId}'
                                              : 'page-thumb-${page.id}',
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            child: RotatedBox(
                                              key: ValueKey(
                                                '${displayPath}_$applyWidgetRotation',
                                              ),
                                              quarterTurns: applyWidgetRotation
                                                  ? page.rotationQuarterTurns
                                                  : 0,
                                              child: PlatformImage(
                                                path: displayPath,
                                                fit: BoxFit.contain,
                                                gaplessPlayback: true,
                                                errorBuilder: (_, __, ___) =>
                                                    const PhosphorIcon(
                                                  PhosphorIconsDuotone.imageBroken,
                                                  size: 48,
                                                  color: Colors.white54,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (!_comparingOriginal)
                                          Positioned.fill(
                                            child: PageOverlayLayer(
                                              overlays: page.overlays,
                                              selectedOverlayId: isCurrent
                                                  ? _selectedOverlayId
                                                  : null,
                                              editable: isCurrent,
                                              onSelect: (id) => setState(
                                                () => _selectedOverlayId = id,
                                              ),
                                              onUpdate: (ov) =>
                                                  _updateOverlay(page, ov),
                                              onDelete: (id) =>
                                                  _deleteOverlay(page, id),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: AnimatedSlide(
                              offset: _comparingOriginal
                                  ? Offset.zero
                                  : const Offset(0, -0.4),
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: AnimatedOpacity(
                                opacity: _comparingOriginal ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 150),
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.pillRadius,
                                      ),
                                    ),
                                    child: const Text(
                                      'ต้นฉบับ',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_isRendering)
                          const Positioned(
                            top: 12,
                            right: 16,
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Soft Bottom Filter & Tuning Sheet
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppSpacing.sheetRadius),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'กดค้างที่รูปเพื่อเทียบก่อน–หลัง',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 84,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: DocumentFilterType.values.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 10),
                                itemBuilder: (_, index) {
                                  final filter =
                                      DocumentFilterType.values[index];
                                  final selected = filter == _filterType;
                                  final previewBytes = _stripPreviews[filter];

                                  return CuteTapBounce(
                                    onTap: () {
                                      setState(() => _filterType = filter);
                                      _applyFilterNow(activePage);
                                    },
                                    child: SizedBox(
                                      width: 66,
                                      child: Column(
                                        children: [
                                          AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 180,
                                            ),
                                            width: 56,
                                            height: 58,
                                            decoration: BoxDecoration(
                                              color: colors.surfaceSubtle,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: selected
                                                    ? colors.primary
                                                    : colors.border,
                                                width: selected ? 2.4 : 1,
                                              ),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: previewBytes != null
                                                ? Image.memory(
                                                    previewBytes,
                                                    fit: BoxFit.cover,
                                                  )
                                                : PhosphorIcon(
                                                    PhosphorIconsDuotone.image,
                                                    size: 20,
                                                    color: colors.textTertiary,
                                                  ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            filter.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                textTheme.labelSmall?.copyWith(
                                              fontSize: 10.5,
                                              color: selected
                                                  ? colors.primary
                                                  : colors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 6),
                            _AdjustmentSliderRow(
                              label: 'ความสว่าง',
                              valueLabel:
                                  '${(_brightness * 100).round() >= 0 ? '+' : ''}${(_brightness * 100).round()}',
                              value: _brightness,
                              min: -0.4,
                              max: 0.4,
                              onChanged: (v) {
                                setState(() => _brightness = v);
                                _scheduleFilterRender(activePage);
                              },
                              onChangeEnd: (_) => _applyFilterNow(activePage),
                            ),
                            _AdjustmentSliderRow(
                              label: 'ความคมชัด',
                              valueLabel: _contrast.toStringAsFixed(2),
                              value: _contrast,
                              min: 0.7,
                              max: 1.8,
                              onChanged: (v) {
                                setState(() => _contrast = v);
                                _scheduleFilterRender(activePage);
                              },
                              onChangeEnd: (_) => _applyFilterNow(activePage),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _filterType = DocumentFilterType.original;
                                      _brightness = 0.0;
                                      _contrast = 1.0;
                                    });
                                    _applyFilterNow(activePage);
                                  },
                                  child: const Text('รีเซ็ต'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => _applyToAll(pages),
                                    icon: const PhosphorIcon(
                                      PhosphorIconsBold.checks,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'ใช้กับทุกหน้า',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              BusyOverlay(
                visible: editorState.isBusy || _isRunningOcr,
                message: _isRunningOcr
                    ? 'กำลังอ่านข้อความด้วย Apple Vision...'
                    : editorState.message,
                progress: _isRunningOcr ? null : editorState.progress,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);
  final Object icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        PhosphorIcon(icon, size: 18),
        const SizedBox(width: 10),
        Text(label),
      ],
    );
  }
}

class _AdjustmentSliderRow extends StatelessWidget {
  const _AdjustmentSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              activeColor: colors.primary,
              inactiveColor: colors.border,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            valueLabel,
            textAlign: TextAlign.end,
            style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
          ),
        ),
      ],
    );
  }
}
