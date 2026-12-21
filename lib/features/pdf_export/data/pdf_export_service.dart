import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/services/isolate_runner.dart';
import '../../../core/utils/filename_sanitizer.dart';
import '../../documents/domain/document_models.dart';
import '../domain/pdf_export_options.dart';

final class _PdfJobPage {
  const _PdfJobPage({
    required this.rawBytes,
    required this.filterTypeName,
    required this.brightness,
    required this.contrast,
    required this.rotationQuarterTurns,
  });

  final Uint8List rawBytes;
  final String filterTypeName;
  final double brightness;
  final double contrast;
  final int rotationQuarterTurns;
}

final class _PdfBuildJob {
  const _PdfBuildJob({
    required this.pages,
    required this.paperSizeName,
    required this.maxDimension,
    required this.jpegQuality,
    required this.addMargin,
    required this.showPageNumbers,
    required this.autoOrientation,
  });

  final List<_PdfJobPage> pages;
  final String paperSizeName;
  final int maxDimension;
  final int jpegQuality;
  final bool addMargin;
  final bool showPageNumbers;
  final bool autoOrientation;
}

/// Builds multi-page PDF files inside a background Isolate on native platforms
/// (and asynchronously on Web) directly from `originalImagePath`.
class PdfExportService {
  const PdfExportService(this._storage);

  final FileStorageService _storage;

  Future<PdfExportResult> exportDocument({
    required String documentId,
    required List<DocumentPageItem> pages,
    required PdfExportOptions options,
  }) async {
    if (pages.isEmpty) {
      throw StateError('Tài liệu chưa có trang nào để xuất PDF.');
    }

    final sorted = [...pages]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final safePdfName = FilenameSanitizer.ensurePdfExtension(options.fileName);
    final exportsDir = await _storage.exportsDir(documentId);
    final outputPath = FileStorageService.joinPath(exportsDir, safePdfName);

    final jobPages = <_PdfJobPage>[];
    for (final page in sorted) {
      final rawBytes = await FileStorageService.readBytes(page.originalImagePath);
      jobPages.add(
        _PdfJobPage(
          rawBytes: rawBytes,
          filterTypeName: page.filterType.name,
          brightness: page.brightness,
          contrast: page.contrast,
          rotationQuarterTurns: page.rotationQuarterTurns,
        ),
      );
    }

    final job = _PdfBuildJob(
      pages: jobPages,
      paperSizeName: options.paperSize.name,
      maxDimension: options.compression.maxDimension,
      jpegQuality: options.compression.jpegQuality,
      addMargin: options.addMargin,
      showPageNumbers: options.showPageNumbers,
      autoOrientation: options.autoOrientation,
    );

    final pdfBytes = await runHeavyJob(() => _buildPdfBytes(job));
    await FileStorageService.writeBytes(outputPath, pdfBytes);
    await _storage.clearOldExports(documentId, keepPath: outputPath);

    return PdfExportResult(
      filePath: outputPath,
      byteLength: pdfBytes.length,
      pageCount: sorted.length,
    );
  }

  /// Exposed static helper so unit tests can build PDFs directly from temp files.
  static Future<Uint8List> buildPdfBytesForTesting({
    required List<DocumentPageItem> pages,
    required PdfExportOptions options,
  }) async {
    final sorted = [...pages]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final jobPages = <_PdfJobPage>[];
    for (final page in sorted) {
      final rawBytes = await FileStorageService.readBytes(page.originalImagePath);
      jobPages.add(
        _PdfJobPage(
          rawBytes: rawBytes,
          filterTypeName: page.filterType.name,
          brightness: page.brightness,
          contrast: page.contrast,
          rotationQuarterTurns: page.rotationQuarterTurns,
        ),
      );
    }
    final job = _PdfBuildJob(
      pages: jobPages,
      paperSizeName: options.paperSize.name,
      maxDimension: options.compression.maxDimension,
      jpegQuality: options.compression.jpegQuality,
      addMargin: options.addMargin,
      showPageNumbers: options.showPageNumbers,
      autoOrientation: options.autoOrientation,
    );
    return _buildPdfBytes(job);
  }

  static Future<Uint8List> _buildPdfBytes(_PdfBuildJob job) async {
    final doc = pw.Document();
    final paperSize = PdfPaperSize.fromName(job.paperSizeName);
    final totalPages = job.pages.length;

    for (var i = 0; i < totalPages; i++) {
      final page = job.pages[i];
      final processedBytes = ImageFilterService.processImageBytes(
        page.rawBytes,
        ImageProcessParams(
          filterType: DocumentFilterType.fromName(page.filterTypeName),
          brightness: page.brightness,
          contrast: page.contrast,
          rotationQuarterTurns: page.rotationQuarterTurns,
          maxDimension: job.maxDimension,
          jpegQuality: job.jpegQuality,
        ),
      );

      final decoded = img.decodeJpg(processedBytes);
      final imgW = (decoded?.width ?? 1000).toDouble();
      final imgH = (decoded?.height ?? 1414).toDouble();
      final isLandscape = imgW > imgH;

      final pageFormat = _resolvePageFormat(
        paperSize: paperSize,
        imgWidth: imgW,
        imgHeight: imgH,
        autoOrientation: job.autoOrientation,
        isLandscape: isLandscape,
      );

      final margin = job.addMargin ? 18.0 : 0.0;
      final bottomExtra = job.showPageNumbers ? 16.0 : 0.0;
      final pdfImage = pw.MemoryImage(processedBytes);

      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.fromLTRB(
            margin,
            margin,
            margin,
            margin + bottomExtra,
          ),
          build: (_) {
            return pw.Stack(
              fit: pw.StackFit.expand,
              children: [
                pw.Center(
                  child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
                ),
                if (job.showPageNumbers)
                  pw.Positioned(
                    left: 0,
                    right: 0,
                    bottom: -14,
                    child: pw.Center(
                      child: pw.Text(
                        '${i + 1} / $totalPages',
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    return doc.save();
  }

  static PdfPageFormat _resolvePageFormat({
    required PdfPaperSize paperSize,
    required double imgWidth,
    required double imgHeight,
    required bool autoOrientation,
    required bool isLandscape,
  }) {
    switch (paperSize) {
      case PdfPaperSize.a4:
        return (autoOrientation && isLandscape)
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
      case PdfPaperSize.letter:
        return (autoOrientation && isLandscape)
            ? PdfPageFormat.letter.landscape
            : PdfPageFormat.letter;
      case PdfPaperSize.auto:
        const targetLongEdge = 842.0;
        if (imgWidth >= imgHeight) {
          final h = targetLongEdge * (imgHeight / imgWidth);
          return PdfPageFormat(targetLongEdge, h);
        } else {
          final w = targetLongEdge * (imgWidth / imgHeight);
          return PdfPageFormat(w, targetLongEdge);
        }
    }
  }
}
