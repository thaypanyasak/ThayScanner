import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/file_storage_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/filename_sanitizer.dart';
import '../../documents/domain/document_models.dart';
import '../../settings/application/settings_controller.dart';
import '../data/pdf_export_service.dart';
import '../domain/pdf_export_options.dart';

final pdfExportServiceProvider = Provider<PdfExportService>((ref) {
  return PdfExportService(ref.watch(fileStorageServiceProvider));
});

Future<void> showExportPdfSheet(
  BuildContext context, {
  required DocumentSummary document,
  required List<DocumentPageItem> pages,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ExportPdfSheet(document: document, pages: pages),
  );
}

class ExportPdfSheet extends ConsumerStatefulWidget {
  const ExportPdfSheet({
    super.key,
    required this.document,
    required this.pages,
  });

  final DocumentSummary document;
  final List<DocumentPageItem> pages;

  @override
  ConsumerState<ExportPdfSheet> createState() => _ExportPdfSheetState();
}

class _ExportPdfSheetState extends ConsumerState<ExportPdfSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _watermarkController;
  late PdfPaperSize _paperSize;
  late PdfCompressionPreset _compression;
  bool _addMargin = true;
  bool _showPageNumbers = false;
  bool _autoOrientation = true;
  bool _watermarkEnabled = false;
  double _watermarkOpacity = 0.22;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    final defaults = ref.read(settingsControllerProvider);
    _nameController = TextEditingController(
      text: FilenameSanitizer.sanitize(widget.document.title),
    );
    _watermarkController = TextEditingController(text: 'สำเนา');
    _paperSize = defaults.defaultPaperSize;
    _compression = defaults.defaultCompression;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _watermarkController.dispose();
    super.dispose();
  }

  PdfExportOptions _buildOptions() {
    return PdfExportOptions(
      fileName: _nameController.text,
      paperSize: _paperSize,
      compression: _compression,
      addMargin: _addMargin,
      showPageNumbers: _showPageNumbers,
      autoOrientation: _autoOrientation,
      watermarkEnabled: _watermarkEnabled,
      watermarkText: _watermarkController.text,
      watermarkOpacity: _watermarkOpacity,
    );
  }

  Future<PdfExportResult?> _generatePdf() async {
    setState(() => _isExporting = true);
    try {
      final result = await ref.read(pdfExportServiceProvider).exportDocument(
            documentId: widget.document.id,
            pages: widget.pages,
            options: _buildOptions(),
          );
      await ref
          .read(documentRepositoryProvider)
          .updateLastExportedPdf(widget.document.id, result.filePath);
      return result;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถส่งออก PDF ได้: $e')),
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _previewPdf() async {
    await HapticFeedback.selectionClick();
    final result = await _generatePdf();
    if (result == null || !mounted) return;

    final bytes = await FileStorageService.readBytes(result.filePath);
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: Text(
              'ตัวอย่างไฟล์ PDF',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            actions: [
              if (!kIsWeb)
                IconButton(
                  tooltip: 'เปิดด้วยแอปอื่น',
                  onPressed: () => OpenFilex.open(result.filePath),
                  icon: const PhosphorIcon(PhosphorIconsRegular.arrowSquareOut),
                ),
            ],
          ),
          body: PdfPreview(
            build: (_) async => bytes,
            pdfFileName: FilenameSanitizer.ensurePdfExtension(
              _nameController.text,
            ),
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
          ),
        ),
      ),
    );
  }

  Future<void> _sharePdf() async {
    await HapticFeedback.mediumImpact();
    final result = await _generatePdf();
    if (result == null || !mounted) return;

    final safeName = FilenameSanitizer.ensurePdfExtension(_nameController.text);
    if (kIsWeb) {
      final bytes = await FileStorageService.readBytes(result.filePath);
      await Printing.sharePdf(bytes: bytes, filename: safeName);
    } else {
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(result.filePath, mimeType: 'application/pdf')],
          subject: safeName,
          sharePositionOrigin:
              box != null ? box.localToGlobal(Offset.zero) & box.size : null,
        ),
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'ส่งออก PDF สำเร็จ (${result.pageCount} หน้า · ${DateFormatter.formatFileSize(result.byteLength)})',
        ),
      ),
    );
  }

  Future<void> _saveAllImagesToGallery() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('การบันทึกลงคลังรูปภาพรองรับเฉพาะ iOS / Android'),
        ),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: false);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: false);
        if (!granted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('ยังไม่ได้รับสิทธิ์บันทึกรูปภาพ')),
            );
          }
          return;
        }
      }

      for (final page in widget.pages) {
        final bytes = await PdfExportService.renderSinglePageBytes(page);
        await Gal.putImageBytes(bytes);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('บันทึก ${widget.pages.length} รูปลงคลังเรียบร้อยแล้ว'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถบันทึกรูปภาพได้: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeFileName =
        FilenameSanitizer.ensurePdfExtension(_nameController.text);
    final estimatedBytes =
        _buildOptions().estimateBytesForPages(widget.pages.length);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('ส่งออกและแชร์ PDF', style: textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${widget.pages.length} หน้า · ประมาณ ~${DateFormatter.formatFileSize(estimatedBytes)} · $safeFileName',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),

            TextField(
              controller: _nameController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'ชื่อไฟล์ PDF',
                suffixText: '.pdf',
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            Text('ขนาดกระดาษ', style: textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<PdfPaperSize>(
              segments: PdfPaperSize.values
                  .map(
                    (size) => ButtonSegment(
                      value: size,
                      label: Text(size.displayName),
                    ),
                  )
                  .toList(),
              selected: {_paperSize},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() => _paperSize = s.first);
              },
            ),
            const SizedBox(height: AppSpacing.md),

            Text('คุณภาพไฟล์', style: textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<PdfCompressionPreset>(
              segments: PdfCompressionPreset.values
                  .map(
                    (preset) => ButtonSegment(
                      value: preset,
                      label: Text(preset.label),
                    ),
                  )
                  .toList(),
              selected: {_compression},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() => _compression = s.first);
              },
            ),
            const SizedBox(height: 4),
            Text(
              '${_compression.subtitle} · ประมาณ ~${DateFormatter.formatFileSize(estimatedBytes)}',
              style: textTheme.bodySmall?.copyWith(color: colors.textTertiary),
            ),
            const SizedBox(height: AppSpacing.xs),

            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('เพิ่มขอบขาวรอบหน้า'),
              value: _addMargin,
              onChanged: (v) => setState(() => _addMargin = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('แสดงเลขหน้า (1 / N)'),
              value: _showPageNumbers,
              onChanged: (v) => setState(() => _showPageNumbers = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('หมุนแนวตั้ง / แนวนอนอัตโนมัติ'),
              value: _autoOrientation,
              onChanged: (v) => setState(() => _autoOrientation = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('ใส่ลายน้ำคาดเฉียง'),
              subtitle: const Text('แนะนำสำหรับสำเนาบัตรประชาชนและเอกสารสำคัญ'),
              value: _watermarkEnabled,
              onChanged: (v) => setState(() => _watermarkEnabled = v),
            ),

            if (_watermarkEnabled) ...[
              TextField(
                controller: _watermarkController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'ข้อความลายน้ำ',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: PdfExportOptions.watermarkPresets
                    .map(
                      (preset) => ActionChip(
                        label: Text(preset),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _watermarkController.text = preset);
                        },
                      ),
                    )
                    .toList(),
              ),
              Row(
                children: [
                  Text('ความโปร่งใส:', style: textTheme.bodySmall),
                  Expanded(
                    child: Slider(
                      value: _watermarkOpacity,
                      min: 0.08,
                      max: 0.55,
                      onChanged: (v) => setState(() => _watermarkOpacity = v),
                    ),
                  ),
                  Text(
                    '${(_watermarkOpacity * 100).round()}%',
                    style: textTheme.labelSmall,
                  ),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.md),

            if (_isExporting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                    SizedBox(width: 12),
                    Text('กำลังสร้างไฟล์ PDF...'),
                  ],
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _previewPdf,
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.eye,
                        size: 18,
                      ),
                      label: const Text('ดูตัวอย่าง'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _sharePdf,
                      icon: const PhosphorIcon(
                        PhosphorIconsBold.export,
                        size: 18,
                      ),
                      label: const Text('แชร์ PDF'),
                    ),
                  ),
                ],
              ),
              if (!kIsWeb) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _saveAllImagesToGallery,
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.downloadSimple,
                    size: 18,
                  ),
                  label: Text(
                    'บันทึกทั้ง ${widget.pages.length} รูปลงคลังภาพ',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
