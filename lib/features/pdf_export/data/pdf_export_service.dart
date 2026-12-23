import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/services/isolate_runner.dart';
import '../../../core/services/native_image_bridge.dart';
import '../../../core/services/watermark_renderer.dart';
import '../../../core/utils/filename_sanitizer.dart';
import '../../documents/domain/document_models.dart';
import '../../editor/domain/page_overlay.dart';
import '../domain/pdf_export_options.dart';

final class _PdfJobPage {
  const _PdfJobPage({
    required this.rawBytes,
    required this.filterTypeName,
    required this.brightness,
    required this.contrast,
    required this.rotationQuarterTurns,
    required this.overlays,
    required this.signatureBytesMap,
  });

  final Uint8List rawBytes;
  final String filterTypeName;
  final double brightness;
  final double contrast;
  final int rotationQuarterTurns;
  final List<Map<String, dynamic>> overlays;
  final Map<String, Uint8List> signatureBytesMap;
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
    this.watermarkPng,
  });

  final List<_PdfJobPage> pages;
  final String paperSizeName;
  final int maxDimension;
  final int jpegQuality;
  final bool addMargin;
  final bool showPageNumbers;
  final bool autoOrientation;
  final Uint8List? watermarkPng;
}

/// High-speed PDF builder:
/// - On **iOS** (when no overlays require Dart composition): calls native Swift
///   parallel **`UIGraphicsPDFRenderer`** with Core Text Thai watermarks & page numbers.
/// - Otherwise (or on Android / Web / tests): runs pure-Dart Isolate engine.
class PdfExportService {
  const PdfExportService(this._storage);

  final FileStorageService _storage;

  Future<PdfExportResult> exportDocument({
    required String documentId,
    required List<DocumentPageItem> pages,
    required PdfExportOptions options,
  }) async {
    if (pages.isEmpty) {
      throw StateError('ยังไม่มีหน้าเอกสารสำหรับส่งออก PDF');
    }

    final sorted = [...pages]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final safePdfName = FilenameSanitizer.ensurePdfExtension(options.fileName);
    final exportsDir = await _storage.exportsDir(documentId);
    final outputPath = FileStorageService.joinPath(exportsDir, safePdfName);

    final hasOverlays = sorted.any((p) => p.overlays.isNotEmpty);
    if (NativeImageBridge.isSupported && !hasOverlays) {
      final nativeResult = await NativeImageBridge.exportPdfNative(
        pages: sorted
            .map(
              (p) => {
                'originalPath': p.originalImagePath,
                'cachedProcessedPath': p.processedImagePath,
                'filterType': p.filterType.name,
                'brightness': p.brightness,
                'contrast': p.contrast,
                'sharpness': 0.25,
                'rotationQuarterTurns': p.rotationQuarterTurns,
              },
            )
            .toList(),
        outputPath: outputPath,
        paperSize: options.paperSize.name,
        maxDimension: options.compression.maxDimension,
        jpegQuality: options.compression.jpegQuality,
        addMargin: options.addMargin,
        showPageNumbers: options.showPageNumbers,
        autoOrientation: options.autoOrientation,
        watermarkText: options.watermarkEnabled ? options.watermarkText : null,
        watermarkOpacity: options.watermarkOpacity,
        watermarkFontSize: options.watermarkFontSize,
      );
      if (nativeResult != null) {
        await _storage.clearOldExports(documentId, keepPath: nativeResult.filePath);
        return PdfExportResult(
          filePath: nativeResult.filePath,
          byteLength: nativeResult.byteLength,
          pageCount: sorted.length,
        );
      }
    }

    Uint8List? watermarkPng;
    if (options.watermarkEnabled && options.watermarkText.trim().isNotEmpty) {
      watermarkPng = await WatermarkRenderer.renderWatermarkStampPng(
        text: options.watermarkText,
        fontSize: options.watermarkFontSize,
        opacity: options.watermarkOpacity,
      );
    }

    final jobPages = await _prepareJobPages(sorted);
    final job = _PdfBuildJob(
      pages: jobPages,
      paperSizeName: options.paperSize.name,
      maxDimension: options.compression.maxDimension,
      jpegQuality: options.compression.jpegQuality,
      addMargin: options.addMargin,
      showPageNumbers: options.showPageNumbers,
      autoOrientation: options.autoOrientation,
      watermarkPng: watermarkPng,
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

  static Future<Uint8List> renderSinglePageBytes(
    DocumentPageItem page, {
    int maxDimension = 2480,
    int jpegQuality = 92,
  }) async {
    final prepared = await _prepareJobPages([page]);
    final jp = prepared.first;
    return runHeavyJob(() {
      final filtered = ImageFilterService.processImageBytes(
        jp.rawBytes,
        ImageProcessParams(
          filterType: DocumentFilterType.fromName(jp.filterTypeName),
          brightness: jp.brightness,
          contrast: jp.contrast,
          rotationQuarterTurns: jp.rotationQuarterTurns,
          maxDimension: maxDimension,
          jpegQuality: 95,
        ),
      );
      if (jp.overlays.isEmpty) return filtered;
      final decoded = img.decodeJpg(filtered);
      if (decoded == null) return filtered;
      final composited = WatermarkRenderer.compositeOverlaysAndWatermark(
        baseImage: decoded,
        overlays: jp.overlays,
        signatureBytesMap: jp.signatureBytesMap,
      );
      return Uint8List.fromList(img.encodeJpg(composited, quality: jpegQuality));
    });
  }

  static Future<Uint8List> buildPdfBytesForTesting({
    required List<DocumentPageItem> pages,
    required PdfExportOptions options,
    Uint8List? watermarkPng,
  }) async {
    final sorted = [...pages]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    final jobPages = await _prepareJobPages(sorted);
    final job = _PdfBuildJob(
      pages: jobPages,
      paperSizeName: options.paperSize.name,
      maxDimension: options.compression.maxDimension,
      jpegQuality: options.compression.jpegQuality,
      addMargin: options.addMargin,
      showPageNumbers: options.showPageNumbers,
      autoOrientation: options.autoOrientation,
      watermarkPng: watermarkPng,
    );
    return _buildPdfBytes(job);
  }

  static Future<List<_PdfJobPage>> _prepareJobPages(
    List<DocumentPageItem> sorted,
  ) async {
    final result = <_PdfJobPage>[];
    for (final page in sorted) {
      final rawBytes = await FileStorageService.readBytes(page.originalImagePath);
      final overlays = page.overlays;
      final sigBytes = <String, Uint8List>{};
      for (final ov in overlays) {
        if (ov.type == PageOverlayType.signature &&
            ov.signaturePath != null &&
            !sigBytes.containsKey(ov.signaturePath)) {
          if (await FileStorageService.fileExistsWithContent(ov.signaturePath!)) {
            sigBytes[ov.signaturePath!] =
                await FileStorageService.readBytes(ov.signaturePath!);
          }
        }
      }
      result.add(
        _PdfJobPage(
          rawBytes: rawBytes,
          filterTypeName: page.filterType.name,
          brightness: page.brightness,
          contrast: page.contrast,
          rotationQuarterTurns: page.rotationQuarterTurns,
          overlays: overlays.map((o) => o.toJson()).toList(),
          signatureBytesMap: sigBytes,
        ),
      );
    }
    return result;
  }

  static Future<Uint8List> _buildPdfBytes(_PdfBuildJob job) async {
    final doc = pw.Document();
    final paperSize = PdfPaperSize.fromName(job.paperSizeName);
    final totalPages = job.pages.length;

    for (var i = 0; i < totalPages; i++) {
      final page = job.pages[i];
      var processedBytes = ImageFilterService.processImageBytes(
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

      final hasOverlays = page.overlays.isNotEmpty || job.watermarkPng != null;
      final decoded = img.decodeJpg(processedBytes);
      if (hasOverlays && decoded != null) {
        final composited = WatermarkRenderer.compositeOverlaysAndWatermark(
          baseImage: decoded,
          overlays: page.overlays,
          signatureBytesMap: page.signatureBytesMap,
          watermarkPng: job.watermarkPng,
        );
        processedBytes = Uint8List.fromList(
          img.encodeJpg(composited, quality: job.jpegQuality),
        );
      }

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
