import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:smart_scan/core/services/image_filter_service.dart';
import 'package:smart_scan/features/documents/domain/document_models.dart';
import 'package:smart_scan/features/pdf_export/data/pdf_export_service.dart';
import 'package:smart_scan/features/pdf_export/domain/pdf_export_options.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('smart_scan_pdf_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('exports valid multi-page PDF with mixed rotations and filters', () async {
    final pages = <DocumentPageItem>[];
    final now = DateTime.now();

    for (var i = 0; i < 3; i++) {
      final canvas = img.Image(width: 160, height: 220);
      img.fill(canvas, color: img.ColorRgb8(250, 250, 250));
      img.fillRect(
        canvas,
        x1: 20,
        y1: 30,
        x2: 140,
        y2: 45,
        color: img.ColorRgb8(20, 20, 20),
      );
      final file = File(p.join(tempDir.path, 'page_$i.jpg'))
        ..writeAsBytesSync(img.encodeJpg(canvas, quality: 90));

      pages.add(
        DocumentPageItem(
          id: 'p-$i',
          documentId: 'doc-pdf',
          orderIndex: i,
          originalImagePath: file.path,
          processedImagePath: null,
          thumbnailPath: file.path,
          filterType: i == 1
              ? DocumentFilterType.blackWhite
              : i == 2
                  ? DocumentFilterType.magicColor
                  : DocumentFilterType.original,
          brightness: 0.0,
          contrast: 1.0,
          rotationQuarterTurns: i % 2, // mix portrait & landscape
          createdAt: now,
        ),
      );
    }

    final bytes = await PdfExportService.buildPdfBytesForTesting(
      pages: pages,
      options: const PdfExportOptions(
        fileName: 'Test Document',
        paperSize: PdfPaperSize.a4,
        compression: PdfCompressionPreset.balanced,
        addMargin: true,
        showPageNumbers: true,
        autoOrientation: true,
      ),
    );

    expect(bytes.length, greaterThan(500));
    final header = ascii.decode(bytes.sublist(0, 4));
    expect(header, '%PDF');
  });
}
