import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';

/// Smooth transparent PNG signature pad with Black / Blue / Red ink colors.
/// Returns encoded transparent PNG bytes, or `null` if cancelled.
class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key});

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _currentStroke;
  Color _inkColor = const Color(0xFF101828);
  bool _saving = false;

  static const _inkPalette = [
    Color(0xFF1E2430), // Black ink
    Color(0xFF5B7CFA), // Blue ink
    Color(0xFFEF5350), // Red ink
  ];

  void _clear() {
    HapticFeedback.selectionClick();
    setState(() {
      _strokes.clear();
      _currentStroke = null;
    });
  }

  Future<void> _save() async {
    if (_strokes.isEmpty || _saving) return;
    setState(() => _saving = true);
    await HapticFeedback.mediumImpact();

    try {
      const exportW = 600.0;
      const exportH = 260.0;

      // Compute tight bounding box of strokes to center signature nicely.
      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = double.negativeInfinity;
      var maxY = double.negativeInfinity;
      for (final stroke in _strokes) {
        for (final pt in stroke) {
          if (pt.dx < minX) minX = pt.dx;
          if (pt.dy < minY) minY = pt.dy;
          if (pt.dx > maxX) maxX = pt.dx;
          if (pt.dy > maxY) maxY = pt.dy;
        }
      }

      final spanW = (maxX - minX).clamp(10.0, 10000.0);
      final spanH = (maxY - minY).clamp(10.0, 10000.0);
      final scale = ((exportW - 40) / spanW) < ((exportH - 40) / spanH)
          ? (exportW - 40) / spanW
          : (exportH - 40) / spanH;
      final offsetX = (exportW - spanW * scale) / 2 - minX * scale;
      final offsetY = (exportH - spanH * scale) / 2 - minY * scale;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..color = _inkColor
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      for (final stroke in _strokes) {
        if (stroke.length < 2) continue;
        final path = Path()
          ..moveTo(
            stroke.first.dx * scale + offsetX,
            stroke.first.dy * scale + offsetY,
          );
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(
            stroke[i].dx * scale + offsetX,
            stroke[i].dy * scale + offsetY,
          );
        }
        canvas.drawPath(path, paint);
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(exportW.toInt(), exportH.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (!mounted) return;
      Navigator.of(context).pop(byteData?.buffer.asUint8List());
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถบันทึกลายเซ็นได้: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('วาดลายเซ็นอิเล็กทรอนิกส์'),
        actions: [
          TextButton(
            onPressed: _strokes.isEmpty ? null : _clear,
            child: const Text('ล้าง'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'เซ็นชื่อในกรอบด้านล่าง (พื้นหลังโปร่งใสเมื่อวางบน PDF)',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                    border: Border.all(color: colors.border, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: GestureDetector(
                    onPanStart: (d) {
                      final stroke = [d.localPosition];
                      setState(() {
                        _currentStroke = stroke;
                        _strokes.add(stroke);
                      });
                    },
                    onPanUpdate: (d) {
                      setState(() => _currentStroke?.add(d.localPosition));
                    },
                    onPanEnd: (_) => _currentStroke = null,
                    child: CustomPaint(
                      painter: _SignaturePainter(
                        strokes: _strokes,
                        color: _inkColor,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'สีหมึก:',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(width: 12),
                  ..._inkPalette.map((color) {
                    final selected = color == _inkColor;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _inkColor = color);
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: colors.primary, width: 3)
                                : Border.all(color: colors.border),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: _strokes.isEmpty || _saving ? null : _save,
                icon: const Icon(Icons.check_rounded, size: 20),
                label: Text(_saving ? 'กำลังบันทึก...' : 'บันทึกลายเซ็น'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter({
    required this.strokes,
    required this.color,
  });

  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
