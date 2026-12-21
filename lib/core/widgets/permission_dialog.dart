import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme.dart';

/// Shows a clear Vietnamese permission dialog with a shortcut to iOS Settings.
Future<void> showPermissionDeniedDialog(
  BuildContext context, {
  required String message,
  required bool isCamera,
}) async {
  final colors = context.colors;
  final title =
      isCamera ? 'Cần quyền truy cập Camera' : 'Cần quyền truy cập Ảnh';

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        isCamera ? Icons.camera_alt_outlined : Icons.photo_library_outlined,
        color: colors.danger,
        size: 32,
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
          child: const Text('Để sau'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            openAppSettings();
          },
          child: const Text('Mở Cài đặt'),
        ),
      ],
    ),
  );
}
