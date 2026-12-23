import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'isolate_runner.dart';

/// Normalized corner point in `[0.0 .. 1.0]` image space.
@immutable
final class NormPoint {
  const NormPoint(this.x, this.y);
  final double x;
  final double y;

  NormPoint clamped() => NormPoint(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));
}

/// Pure-Dart perspective warp (homography) & ID card composer.
/// Safe to execute inside `Isolate.run` on native platforms.
final class PerspectiveCropService {
  PerspectiveCropService._();

  /// Applies a 4-corner perspective warp (clockwise: topLeft, topRight,
  /// bottomRight, bottomLeft) to [rawBytes] inside a background Isolate.
  static Future<Uint8List> warpAsync({
    required Uint8List rawBytes,
    required List<NormPoint> corners,
    int jpegQuality = 92,
  }) {
    return runHeavyJob(
      () => warpBytes(
        rawBytes: rawBytes,
        corners: corners,
        jpegQuality: jpegQuality,
      ),
    );
  }

  /// Synchronous pure function suitable for Isolates and unit tests.
  static Uint8List warpBytes({
    required Uint8List rawBytes,
    required List<NormPoint> corners,
    int jpegQuality = 92,
  }) {
    if (corners.length != 4) {
      throw ArgumentError('ต้องเลือก 4 มุมเพื่อครอบตัดเอกสาร');
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('ไม่สามารถถอดรหัสรูปภาพสำหรับครอบตัดได้');
    }
    final src = img.bakeOrientation(decoded);
    final w = src.width.toDouble();
    final h = src.height.toDouble();

    final tl = (corners[0].x * (w - 1), corners[0].y * (h - 1));
    final tr = (corners[1].x * (w - 1), corners[1].y * (h - 1));
    final br = (corners[2].x * (w - 1), corners[2].y * (h - 1));
    final bl = (corners[3].x * (w - 1), corners[3].y * (h - 1));

    final topW = _dist(tl, tr);
    final botW = _dist(bl, br);
    final leftH = _dist(tl, bl);
    final rightH = _dist(tr, br);

    final outW = math.max(32, math.max(topW, botW).round());
    final outH = math.max(32, math.max(leftH, rightH).round());

    // Solve homography mapping destination rectangle -> source quad.
    final hMatrix = _computeHomography(
      src: [
        (0.0, 0.0),
        (outW - 1.0, 0.0),
        (outW - 1.0, outH - 1.0),
        (0.0, outH - 1.0),
      ],
      dst: [tl, tr, br, bl],
    );

    final out = img.Image(width: outW, height: outH);
    for (var y = 0; y < outH; y++) {
      for (var x = 0; x < outW; x++) {
        final denom = hMatrix[6] * x + hMatrix[7] * y + 1.0;
        final sx = (hMatrix[0] * x + hMatrix[1] * y + hMatrix[2]) / denom;
        final sy = (hMatrix[3] * x + hMatrix[4] * y + hMatrix[5]) / denom;

        final ix = sx.floor();
        final iy = sy.floor();
        if (ix >= 0 && iy >= 0 && ix < src.width - 1 && iy < src.height - 1) {
          final fx = sx - ix;
          final fy = sy - iy;
          final p00 = src.getPixel(ix, iy);
          final p10 = src.getPixel(ix + 1, iy);
          final p01 = src.getPixel(ix, iy + 1);
          final p11 = src.getPixel(ix + 1, iy + 1);

          final r = _bilerp(p00.r, p10.r, p01.r, p11.r, fx, fy);
          final g = _bilerp(p00.g, p10.g, p01.g, p11.g, fx, fy);
          final b = _bilerp(p00.b, p10.b, p01.b, p11.b, fx, fy);
          out.setPixelRgb(x, y, r, g, b);
        } else {
          final cx = sx.round().clamp(0, src.width - 1);
          final cy = sy.round().clamp(0, src.height - 1);
          final p = src.getPixel(cx, cy);
          out.setPixelRgb(x, y, p.r, p.g, p.b);
        }
      }
    }

    return Uint8List.fromList(img.encodeJpg(out, quality: jpegQuality));
  }

  /// Combines front & back ID card images neatly onto a single A4 white canvas.
  static Future<Uint8List> combineIdCardAsync({
    required Uint8List frontBytes,
    required Uint8List backBytes,
    int jpegQuality = 90,
  }) {
    return runHeavyJob(
      () => combineIdCardBytes(
        frontBytes: frontBytes,
        backBytes: backBytes,
        jpegQuality: jpegQuality,
      ),
    );
  }

  static Uint8List combineIdCardBytes({
    required Uint8List frontBytes,
    required Uint8List backBytes,
    int jpegQuality = 90,
  }) {
    // A4 portrait ratio ~1:1.414
    const canvasW = 1240;
    const canvasH = 1754;
    final canvas = img.Image(width: canvasW, height: canvasH);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

    final frontRaw = img.decodeImage(frontBytes);
    final backRaw = img.decodeImage(backBytes);
    if (frontRaw == null || backRaw == null) {
      throw const FormatException('ไม่สามารถถอดรหัสรูปด้านหน้าหรือด้านหลังได้');
    }

    final front = img.bakeOrientation(frontRaw);
    final back = img.bakeOrientation(backRaw);

    const maxCardW = 860;
    const maxCardH = 560;
    const gap = 120;

    final fResized = _fitInside(front, maxCardW, maxCardH);
    final bResized = _fitInside(back, maxCardW, maxCardH);

    final totalH = fResized.height + gap + bResized.height;
    final startY = (canvasH - totalH) ~/ 2;

    final fx = (canvasW - fResized.width) ~/ 2;
    final fy = startY;
    _drawCardBorder(canvas, fx, fy, fResized.width, fResized.height);
    img.compositeImage(canvas, fResized, dstX: fx, dstY: fy);

    final bx = (canvasW - bResized.width) ~/ 2;
    final by = fy + fResized.height + gap;
    _drawCardBorder(canvas, bx, by, bResized.width, bResized.height);
    img.compositeImage(canvas, bResized, dstX: bx, dstY: by);

    return Uint8List.fromList(img.encodeJpg(canvas, quality: jpegQuality));
  }

  static img.Image _fitInside(img.Image src, int maxW, int maxH) {
    final scale = math.min(maxW / src.width, maxH / src.height);
    final w = math.max(1, (src.width * scale).round());
    final h = math.max(1, (src.height * scale).round());
    return img.copyResize(
      src,
      width: w,
      height: h,
      interpolation: img.Interpolation.linear,
    );
  }

  static void _drawCardBorder(img.Image canvas, int x, int y, int w, int h) {
    img.drawRect(
      canvas,
      x1: math.max(0, x - 3),
      y1: math.max(0, y - 3),
      x2: math.min(canvas.width - 1, x + w + 2),
      y2: math.min(canvas.height - 1, y + h + 2),
      color: img.ColorRgb8(210, 214, 220),
      thickness: 2,
    );
  }

  static double _dist((double, double) a, (double, double) b) {
    final dx = a.$1 - b.$1;
    final dy = a.$2 - b.$2;
    return math.sqrt(dx * dx + dy * dy);
  }

  static int _bilerp(
    num p00,
    num p10,
    num p01,
    num p11,
    double fx,
    double fy,
  ) {
    final top = p00 + (p10 - p00) * fx;
    final bot = p01 + (p11 - p01) * fx;
    return (top + (bot - top) * fy).round().clamp(0, 255);
  }

  /// Solves 8×8 linear system via Gaussian elimination with partial pivoting.
  static List<double> _computeHomography({
    required List<(double, double)> src,
    required List<(double, double)> dst,
  }) {
    final a = List<List<double>>.generate(8, (_) => List<double>.filled(9, 0));

    for (var i = 0; i < 4; i++) {
      final (x, y) = src[i];
      final (u, v) = dst[i];

      a[2 * i][0] = x;
      a[2 * i][1] = y;
      a[2 * i][2] = 1;
      a[2 * i][6] = -u * x;
      a[2 * i][7] = -u * y;
      a[2 * i][8] = u;

      a[2 * i + 1][3] = x;
      a[2 * i + 1][4] = y;
      a[2 * i + 1][5] = 1;
      a[2 * i + 1][6] = -v * x;
      a[2 * i + 1][7] = -v * y;
      a[2 * i + 1][8] = v;
    }

    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var row = col + 1; row < 8; row++) {
        if (a[row][col].abs() > a[pivot][col].abs()) {
          pivot = row;
        }
      }
      final temp = a[col];
      a[col] = a[pivot];
      a[pivot] = temp;

      final div = a[col][col];
      if (div.abs() < 1e-12) continue;

      for (var j = col; j <= 8; j++) {
        a[col][j] /= div;
      }
      for (var row = 0; row < 8; row++) {
        if (row == col) continue;
        final factor = a[row][col];
        for (var j = col; j <= 8; j++) {
          a[row][j] -= factor * a[col][j];
        }
      }
    }

    return [for (var i = 0; i < 8; i++) a[i][8]];
  }
}
