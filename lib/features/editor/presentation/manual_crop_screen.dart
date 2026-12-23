import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/services/file_storage_service.dart';
import '../../../core/services/perspective_crop_service.dart';

/// Interactive 4-corner perspective crop screen with draggable handles & loupe.
/// Returns warped JPEG bytes on save, or `null` if user skips/cancels.
class ManualCropScreen extends StatefulWidget {
  const ManualCropScreen({
    super.key,
    required this.sourceImagePath,
    this.title = 'ครอบตัดเอกสาร',
    this.showSkipButton = true,
  });

  final String sourceImagePath;
  final String title;
  final bool showSkipButton;

  @override
  State<ManualCropScreen> createState() => _ManualCropScreenState();
}

class _ManualCropScreenState extends State<ManualCropScreen> {
  Uint8List? _rawBytes;
  ui.Image? _decodedUiImage;
  bool _isProcessing = false;
  int? _activeHandle;

  // Clockwise: TL, TR, BR, BL in normalized 0..1 image coordinates.
  List<NormPoint> _corners = const [
    NormPoint(0.06, 0.06),
    NormPoint(0.94, 0.06),
    NormPoint(0.94, 0.94),
    NormPoint(0.06, 0.94),
  ];

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _decodedUiImage?.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final bytes = await FileStorageService.readBytes(widget.sourceImagePath);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _rawBytes = bytes;
        _decodedUiImage = frame.image;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถโหลดรูปภาพสำหรับครอบตัดได้: $e')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  Rect _computeImageRect(Size boxSize, ui.Image image) {
    final imgAspect = image.width / image.height;
    final boxAspect = boxSize.width / boxSize.height;
    if (imgAspect > boxAspect) {
      final w = boxSize.width;
      final h = w / imgAspect;
      return Rect.fromLTWH(0, (boxSize.height - h) / 2, w, h);
    } else {
      final h = boxSize.height;
      final w = h * imgAspect;
      return Rect.fromLTWH((boxSize.width - w) / 2, 0, w, h);
    }
  }

  void _onPanStart(DragStartDetails details, Rect imgRect) {
    final pos = details.localPosition;
    int? nearest;
    var bestDist = 48.0;
    for (var i = 0; i < 4; i++) {
      final handle = Offset(
        imgRect.left + _corners[i].x * imgRect.width,
        imgRect.top + _corners[i].y * imgRect.height,
      );
      final d = (handle - pos).distance;
      if (d < bestDist) {
        bestDist = d;
        nearest = i;
      }
    }
    if (nearest != null) {
      HapticFeedback.selectionClick();
      setState(() => _activeHandle = nearest);
    }
  }

  void _onPanUpdate(DragUpdateDetails details, Rect imgRect) {
    final idx = _activeHandle;
    if (idx == null) return;
    final nx = ((details.localPosition.dx - imgRect.left) / imgRect.width)
        .clamp(0.0, 1.0);
    final ny = ((details.localPosition.dy - imgRect.top) / imgRect.height)
        .clamp(0.0, 1.0);
    final updated = [..._corners];
    updated[idx] = NormPoint(nx, ny);
    setState(() => _corners = updated);
  }

  void _onPanEnd(DragEndDetails _) {
    if (_activeHandle != null) {
      setState(() => _activeHandle = null);
    }
  }

  Future<void> _applyCrop() async {
    final bytes = _rawBytes;
    if (bytes == null || _isProcessing) return;
    setState(() => _isProcessing = true);
    await HapticFeedback.mediumImpact();

    try {
      final warped = await PerspectiveCropService.warpAsync(
        rawBytes: bytes,
        corners: _corners,
        jpegQuality: 92,
      );
      if (!mounted) return;
      Navigator.of(context).pop(warped);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถครอบตัดได้: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final image = _decodedUiImage;

    return Scaffold(
      backgroundColor: colors.previewStage,
      appBar: AppBar(
        backgroundColor: colors.previewStage,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.title,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(color: Colors.white),
        ),
        actions: [
          if (widget.showSkipButton)
            TextButton(
              onPressed:
                  _isProcessing ? null : () => Navigator.of(context).pop(null),
              child: const Text(
                'ข้าม',
                style: TextStyle(color: Colors.white70),
              ),
            ),
        ],
      ),
      body: image == null
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: LayoutBuilder(
                      builder: (ctx, constraints) {
                        final boxSize = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        final imgRect = _computeImageRect(boxSize, image);

                        return GestureDetector(
                          onPanStart: (d) => _onPanStart(d, imgRect),
                          onPanUpdate: (d) => _onPanUpdate(d, imgRect),
                          onPanEnd: _onPanEnd,
                          child: CustomPaint(
                            size: boxSize,
                            painter: _CropPainter(
                              image: image,
                              imageRect: imgRect,
                              corners: _corners,
                              activeHandle: _activeHandle,
                              accentColor: colors.primary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Row(
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white30),
                          ),
                          onPressed: _isProcessing
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _corners = const [
                                      NormPoint(0.0, 0.0),
                                      NormPoint(1.0, 0.0),
                                      NormPoint(1.0, 1.0),
                                      NormPoint(0.0, 1.0),
                                    ];
                                  });
                                },
                          icon: const Icon(Icons.fullscreen_rounded, size: 18),
                          label: const Text('ทั้งรูป'),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isProcessing ? null : _applyCrop,
                            icon: _isProcessing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.crop_rounded, size: 18),
                            label: Text(
                              _isProcessing ? 'กำลังครอบตัด...' : 'ใช้การครอบตัด',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter({
    required this.image,
    required this.imageRect,
    required this.corners,
    required this.activeHandle,
    required this.accentColor,
  });

  final ui.Image image;
  final Rect imageRect;
  final List<NormPoint> corners;
  final int? activeHandle;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final srcRect = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.drawImageRect(image, srcRect, imageRect, Paint());

    final pts = [
      for (final c in corners)
        Offset(
          imageRect.left + c.x * imageRect.width,
          imageRect.top + c.y * imageRect.height,
        ),
    ];

    final quad = Path()
      ..moveTo(pts[0].dx, pts[0].dy)
      ..lineTo(pts[1].dx, pts[1].dy)
      ..lineTo(pts[2].dx, pts[2].dy)
      ..lineTo(pts[3].dx, pts[3].dy)
      ..close();

    // Dim outside quad
    final outside = Path()
      ..addRect(imageRect)
      ..addPath(quad, Offset.zero)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );

    // Quad border
    canvas.drawPath(
      quad,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Draggable handles
    for (var i = 0; i < 4; i++) {
      final isActive = activeHandle == i;
      canvas.drawCircle(
        pts[i],
        isActive ? 16 : 12,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        pts[i],
        isActive ? 16 : 12,
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }

    // Magnifier loupe while dragging a corner
    if (activeHandle != null) {
      final idx = activeHandle!;
      final c = corners[idx];
      final loupeCenter = Offset(
        size.width / 2,
        math.max(48.0, pts[idx].dy - 92),
      );
      const loupeRadius = 42.0;

      canvas.save();
      final clip = Path()
        ..addOval(
          Rect.fromCircle(center: loupeCenter, radius: loupeRadius),
        );
      canvas.clipPath(clip);

      final cropSpanX = image.width * 0.14;
      final cropSpanY = image.height * 0.14;
      final centerX = c.x * image.width;
      final centerY = c.y * image.height;
      final loupeSrc = Rect.fromCenter(
        center: Offset(centerX, centerY),
        width: cropSpanX,
        height: cropSpanY,
      );
      final loupeDst = Rect.fromCircle(
        center: loupeCenter,
        radius: loupeRadius,
      );
      canvas.drawImageRect(image, loupeSrc, loupeDst, Paint());

      // Crosshair inside loupe
      final crossPaint = Paint()
        ..color = accentColor
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(loupeCenter.dx - 10, loupeCenter.dy),
        Offset(loupeCenter.dx + 10, loupeCenter.dy),
        crossPaint,
      );
      canvas.drawLine(
        Offset(loupeCenter.dx, loupeCenter.dy - 10),
        Offset(loupeCenter.dx, loupeCenter.dy + 10),
        crossPaint,
      );
      canvas.restore();

      canvas.drawCircle(
        loupeCenter,
        loupeRadius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CropPainter oldDelegate) => true;
}
