import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/widgets/busy_overlay.dart';
import '../../../core/widgets/platform_image.dart';
import '../../documents/application/documents_providers.dart';
import '../../documents/domain/document_models.dart';
import '../application/editor_controller.dart';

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
  PageController? _pageController;
  int _currentIndex = 0;
  bool _initialized = false;
  bool _comparingOriginal = false;
  bool _isRendering = false;

  DocumentFilterType _filterType = DocumentFilterType.original;
  double _brightness = 0.0;
  double _contrast = 1.0;

  String? _loadedPageKey;
  Map<DocumentFilterType, Uint8List> _stripPreviews = const {};
  String? _renderedPath;

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _syncControlsWithPage(DocumentPageItem page) {
    final key = '${page.id}_${page.rotationQuarterTurns}';
    if (_loadedPageKey == key) return;
    _loadedPageKey = key;

    _filterType = page.filterType;
    _brightness = page.brightness;
    _contrast = page.contrast;
    _renderedPath = page.processedImagePath;

    _loadStripPreviews(page);
  }

  Future<void> _loadStripPreviews(DocumentPageItem page) async {
    try {
      final service = ref.read(imageFilterServiceProvider);
      final map = await service.buildFilterStripPreviews(
        originalPath: page.originalImagePath,
        rotationQuarterTurns: page.rotationQuarterTurns,
      );
      if (!mounted) return;
      if (_loadedPageKey == '${page.id}_${page.rotationQuarterTurns}') {
        setState(() => _stripPreviews = map);
      }
    } catch (_) {
      // Non-fatal: strip chips still display labels.
    }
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
        SnackBar(content: Text('Không thể áp dụng bộ lọc: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isRendering = false);
      }
    }
  }

  Future<void> _rotateCurrent(DocumentPageItem page) async {
    await HapticFeedback.selectionClick();
    await ref.read(editorControllerProvider.notifier).rotatePage90(page);
    if (!mounted) return;
    final rotatedPage = DocumentPageItem(
      id: page.id,
      documentId: page.documentId,
      orderIndex: page.orderIndex,
      originalImagePath: page.originalImagePath,
      processedImagePath: null,
      thumbnailPath: page.thumbnailPath,
      filterType: _filterType,
      brightness: _brightness,
      contrast: _contrast,
      rotationQuarterTurns: (page.rotationQuarterTurns + 1) % 4,
      createdAt: page.createdAt,
    );
    _loadedPageKey = null;
    setState(() => _renderedPath = null);
    await _applyFilterNow(rotatedPage);
  }

  Future<void> _deleteCurrent(
    List<DocumentPageItem> pages,
    DocumentPageItem page,
  ) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa trang này?'),
        content: const Text('Trang sẽ bị xóa vĩnh viễn khỏi tài liệu.'),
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
          'Đã áp dụng "${_filterType.displayName}" cho tất cả ${pages.length} trang.',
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
        body: Center(child: Text('Lỗi: $err')),
      ),
      data: (pages) {
        if (pages.isEmpty) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Không còn trang nào.')),
          );
        }

        if (!_initialized) {
          final foundIndex = pages.indexWhere(
            (p) => p.id == widget.initialPageId,
          );
          _currentIndex = foundIndex >= 0 ? foundIndex : 0;
          _pageController = PageController(initialPage: _currentIndex);
          _initialized = true;
        }

        if (_currentIndex >= pages.length) {
          _currentIndex = pages.length - 1;
        }

        final activePage = pages[_currentIndex];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncControlsWithPage(activePage);
        });

        return Scaffold(
          backgroundColor: colors.previewStage,
          appBar: AppBar(
            backgroundColor: colors.previewStage,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              'Trang ${_currentIndex + 1} / ${pages.length}',
              style: textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
            actions: [
              IconButton(
                tooltip: 'Xoay 90°',
                onPressed: () => _rotateCurrent(activePage),
                icon: const Icon(Icons.rotate_right_rounded),
              ),
              IconButton(
                tooltip: 'Xóa trang',
                onPressed: () => _deleteCurrent(pages, activePage),
                icon: Icon(Icons.delete_outline_rounded, color: colors.danger),
              ),
            ],
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  // Swipeable & Zoomable Page Canvas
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
                            });
                            _syncControlsWithPage(pages[index]);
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
                                    child: RotatedBox(
                                      quarterTurns: applyWidgetRotation
                                          ? page.rotationQuarterTurns
                                          : 0,
                                      child: PlatformImage(
                                        path: displayPath,
                                        fit: BoxFit.contain,
                                        gaplessPlayback: true,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                          Icons.broken_image_outlined,
                                          size: 48,
                                          color: Colors.white54,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (_comparingOriginal)
                          Positioned(
                            top: 12,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'Ảnh gốc',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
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

                  // Bottom Filter & Fine-Tuning Panel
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
                              'Nhấn giữ ảnh để so sánh Trước / Sau',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Horizontal Filter Thumbnail Strip
                            SizedBox(
                              height: 82,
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

                                  return InkWell(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _filterType = filter);
                                      _applyFilterNow(activePage);
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 64,
                                      child: Column(
                                        children: [
                                          Container(
                                            width: 56,
                                            height: 58,
                                            decoration: BoxDecoration(
                                              color: colors.surfaceSubtle,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: selected
                                                    ? colors.primary
                                                    : colors.border,
                                                width: selected ? 2.2 : 1,
                                              ),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: previewBytes != null
                                                ? Image.memory(
                                                    previewBytes,
                                                    fit: BoxFit.cover,
                                                  )
                                                : Icon(
                                                    Icons.image_outlined,
                                                    size: 20,
                                                    color: colors.textTertiary,
                                                  ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            filter.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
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

                            // Brightness slider
                            _AdjustmentSliderRow(
                              label: 'Độ sáng',
                              valueLabel:
                                  '${(_brightness * 100).round() >= 0 ? '+' : ''}${(_brightness * 100).round()}',
                              value: _brightness,
                              min: -0.4,
                              max: 0.4,
                              onChanged: (v) => setState(() => _brightness = v),
                              onChangeEnd: (_) => _applyFilterNow(activePage),
                            ),

                            // Contrast slider
                            _AdjustmentSliderRow(
                              label: 'Tương phản',
                              valueLabel: _contrast.toStringAsFixed(2),
                              value: _contrast,
                              min: 0.7,
                              max: 1.8,
                              onChanged: (v) => setState(() => _contrast = v),
                              onChangeEnd: (_) => _applyFilterNow(activePage),
                            ),

                            const SizedBox(height: 8),

                            // Reset + Apply to all actions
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
                                  child: const Text('Đặt lại gốc'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => _applyToAll(pages),
                                    icon: const Icon(
                                      Icons.done_all_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Áp dụng cho tất cả trang',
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
                visible: editorState.isBusy,
                message: editorState.message,
                progress: editorState.progress,
              ),
            ],
          ),
        );
      },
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
