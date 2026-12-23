import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../app/theme.dart';
import 'motion_widgets.dart';

/// Shows a soft Thai permission dialog with a shortcut to iOS Settings.
Future<void> showPermissionDeniedDialog(
  BuildContext context, {
  required String message,
  required bool isCamera,
}) async {
  final colors = context.colors;
  final title =
      isCamera ? 'ต้องการสิทธิ์เข้าถึงกล้อง' : 'ต้องการสิทธิ์เข้าถึงรูปภาพ';

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Center(
        child: PastelIconBadge(
          icon: isCamera
              ? PhosphorIconsDuotone.camera
              : PhosphorIconsDuotone.images,
          backgroundColor: colors.dangerContainer,
          iconColor: colors.danger,
          size: 56,
          iconSize: 28,
          radius: 18,
        ),
      ),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('ไว้ทีหลัง'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            openAppSettings();
          },
          child: const Text('เปิดการตั้งค่า'),
        ),
      ],
    ),
  );
}
