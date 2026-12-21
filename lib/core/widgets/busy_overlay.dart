import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Translucent modal overlay displaying live progress during heavy Isolate work.
class BusyOverlay extends StatelessWidget {
  const BusyOverlay({
    super.key,
    required this.visible,
    required this.message,
    this.progress,
  });

  final bool visible;
  final String message;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final colors = context.colors;

    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: colors.scrim,
          child: Center(
            child: Container(
              constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 3,
                      color: colors.primary,
                      backgroundColor: colors.primaryContainer,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
