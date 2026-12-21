import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

/// Generates a crisp rotated Vietnamese watermark PNG stamp using Flutter's
/// native text renderer (guaranteeing exact diacritics offline on every PDF viewer).
final class WatermarkRenderer {
  WatermarkRenderer._();

  static Future<Uint8List?> renderWatermarkStampPng({
    required String text,
    required double fontSize,
    required double opacity,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return null;

    const canvasW = 800.0;
    const canvasH = 800.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final painter = TextPainter(
      text: TextSpan(
        text: cleaned,
        style: TextStyle(
          fontSize: fontSize.clamp(18, 96),
          fontWeight: FontWeight.w700,
          color: Color.fromRGBO(120, 128, 140, opacity.clamp(0.05, 0.8)),
          letterSpacing: 2.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: canvasW * 0.9);

    canvas.translate(canvasW / 2, canvasH / 2);
    canvas.rotate(-0.55); // ~ -31.5° diagonal watermark

    // Tile lightly across page
    final stepX = (painter.width + 120).clamp(240.0, 620.0);
    final stepY = (painter.height + 160).clamp(200.0, 460.0);
    for (var y = -canvasH; y <= canvasH; y += stepY) {
      for (var x = -canvasW; x <= canvasW; x += stepX) {
        painter.paint(
          canvas,
          Offset(x - painter.width / 2, y - painter.height / 2),
        );
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(canvasW.toInt(), canvasH.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return byteData?.buffer.asUint8List();
  }

  /// Composites signature, redact rectangles, and optional watermark PNG directly
  /// onto [baseImage] (pure Dart, safe inside Isolate).
  static img.Image compositeOverlaysAndWatermark({
    required img.Image baseImage,
    required List<Map<String, dynamic>> overlays,
    required Map<String, Uint8List> signatureBytesMap,
    Uint8List? watermarkPng,
  }) {
    final out = baseImage;
    final w = out.width;
    final h = out.height;

    for (final map in overlays) {
      final type = map['type'] as String? ?? '';
      final x = ((map['x'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
      final y = ((map['y'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
      final ow = ((map['width'] as num?)?.toDouble() ?? 0.2).clamp(0.01, 1.0);
      final oh = ((map['height'] as num?)?.toDouble() ?? 0.1).clamp(0.01, 1.0);

      final px = (x * w).round();
      final py = (y * h).round();
      final pw = (ow * w).round().clamp(1, w);
      final ph = (oh * h).round().clamp(1, h);

      if (type == 'redact') {
        final style = map['redactStyle'] as String? ?? 'black';
        final x2 = (px + pw).clamp(0, w - 1);
        final y2 = (py + ph).clamp(0, h - 1);
        if (style == 'white') {
          img.fillRect(
            out,
            x1: px,
            y1: py,
            x2: x2,
            y2: y2,
            color: img.ColorRgb8(255, 255, 255),
          );
        } else if (style == 'blur') {
          // Strong mosaic blur for privacy redaction
          final sub = img.copyCrop(out, x: px, y: py, width: x2 - px + 1, height: y2 - py + 1);
          final blurred = img.gaussianBlur(sub, radius: 14);
          img.compositeImage(out, blurred, dstX: px, dstY: py);
        } else {
          img.fillRect(
            out,
            x1: px,
            y1: py,
            x2: x2,
            y2: y2,
            color: img.ColorRgb8(18, 18, 22),
          );
        }
      } else if (type == 'signature') {
        final sigPath = map['signaturePath'] as String?;
        final rawSig = sigPath != null ? signatureBytesMap[sigPath] : null;
        if (rawSig != null) {
          final sigImg = img.decodePng(rawSig);
          if (sigImg != null) {
            final resized = img.copyResize(
              sigImg,
              width: pw,
              height: ph,
              interpolation: img.Interpolation.linear,
            );
            img.compositeImage(out, resized, dstX: px, dstY: py);
          }
        }
      }
    }

    if (watermarkPng != null) {
      final stamp = img.decodePng(watermarkPng);
      if (stamp != null) {
        final resizedStamp = img.copyResize(
          stamp,
          width: w,
          height: h,
          interpolation: img.Interpolation.linear,
        );
        img.compositeImage(out, resizedStamp, dstX: 0, dstY: 0);
      }
    }

    return out;
  }
}
