import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../app/theme.dart';

/// Respects system accessibility `disableAnimations`.
bool _reducedMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// Tactile springy bounce wrapper for cards, pill buttons, chips, and icon buttons.
/// Compresses to `scale: 0.94` on press and springs back with `Curves.easeOutBack`.
class CuteTapBounce extends StatefulWidget {
  const CuteTapBounce({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.94,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final bool haptic;

  @override
  State<CuteTapBounce> createState() => _CuteTapBounceState();
}

class _CuteTapBounceState extends State<CuteTapBounce> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null && widget.onLongPress == null;
    if (disabled) return widget.child;

    final reduce = _reducedMotion(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) {
        _setPressed(false);
        if (widget.haptic) HapticFeedback.selectionClick();
        widget.onTap?.call();
      },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _setPressed(false);
              if (widget.haptic) HapticFeedback.mediumImpact();
              widget.onLongPress?.call();
            },
      child: AnimatedScale(
        scale: _pressed && !reduce ? widget.scaleDown : 1.0,
        duration: Duration(milliseconds: reduce ? 0 : (_pressed ? 95 : 180)),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Animated Sun <-> Moon theme toggle with 90-degree rotation + scale transition.
class AnimatedThemeToggle extends StatelessWidget {
  const AnimatedThemeToggle({
    super.key,
    required this.isDark,
    required this.onToggle,
  });

  final bool isDark;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reduce = _reducedMotion(context);

    return CuteTapBounce(
      onTap: onToggle,
      scaleDown: 0.88,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
          boxShadow: colors.softShadow,
        ),
        child: Center(
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: reduce ? 0 : 280),
            transitionBuilder: (child, anim) {
              return RotationTransition(
                turns: Tween<double>(begin: -0.25, end: 0.0).animate(
                  CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                ),
                child: ScaleTransition(scale: anim, child: child),
              );
            },
            child: PhosphorIcon(
              isDark ? PhosphorIconsFill.moonStars : PhosphorIconsFill.sun,
              key: ValueKey(isDark),
              size: 19,
              color: isDark ? colors.primary : colors.warning,
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating glassmorphism pill dock for primary actions (`นำเข้ารูปภาพ` & `สแกนทันที`).
/// Softly compacts when scrolling down and bounces back up when idle/scrolling up.
class FloatingPillDock extends StatelessWidget {
  const FloatingPillDock({
    super.key,
    required this.visible,
    required this.onImportGallery,
    required this.onScanCamera,
  });

  final bool visible;
  final VoidCallback onImportGallery;
  final VoidCallback onScanCamera;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduce = _reducedMotion(context);

    return AnimatedSlide(
      offset: visible ? Offset.zero : const Offset(0, 0.35),
      duration: Duration(milliseconds: reduce ? 0 : 240),
      curve: Curves.easeOutCubic,
      child: AnimatedScale(
        scale: visible ? 1.0 : 0.90,
        duration: Duration(milliseconds: reduce ? 0 : 240),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: Duration(milliseconds: reduce ? 0 : 180),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: isDark ? 0.78 : 0.84),
                  borderRadius: BorderRadius.circular(AppSpacing.pillRadius),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : colors.border.withValues(alpha: 0.9),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.shadowColor.withValues(alpha: 0.14),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CuteTapBounce(
                      onTap: onImportGallery,
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle.withValues(alpha: 0.9),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.pillRadius),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PhosphorIcon(
                              PhosphorIconsRegular.images,
                              size: 19,
                              color: colors.textPrimary,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'นำเข้ารูปภาพ',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    CuteTapBounce(
                      onTap: onScanCamera,
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.pillRadius),
                          boxShadow: [
                            BoxShadow(
                              color: colors.primary.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PhosphorIcon(
                              PhosphorIconsBold.scan,
                              size: 19,
                              color: colors.onPrimary,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'สแกนทันที',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(color: colors.onPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Staggered entrance animation (fade + 16px slide up + 0.96 -> 1.0 scale).
/// Only animates the first 10 items so long lists stay at 120fps.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (widget.index >= 10) {
      _shown = true;
      return;
    }
    Future<void>.delayed(
      Duration(milliseconds: 28 * widget.index),
      () {
        if (mounted) setState(() => _shown = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_reducedMotion(context) || widget.index >= 10) {
      return widget.child;
    }

    return AnimatedOpacity(
      opacity: _shown ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.06),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: _shown ? 1.0 : 0.96,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Gentle floating bobbing badge for Empty States (±5px).
class FloatingEmptyBadge extends StatefulWidget {
  const FloatingEmptyBadge({
    super.key,
    required this.icon,
    this.backgroundColor,
    this.iconColor,
  });

  final Object icon;
  final Color? backgroundColor;
  final Color? iconColor;

  @override
  State<FloatingEmptyBadge> createState() => _FloatingEmptyBadgeState();
}

class _FloatingEmptyBadgeState extends State<FloatingEmptyBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reduce = _reducedMotion(context);

    final badge = Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? colors.primaryContainer,
        borderRadius: BorderRadius.circular(30),
        boxShadow: colors.softShadow,
      ),
      child: Center(
        child: PhosphorIcon(
          widget.icon,
          size: 46,
          color: widget.iconColor ?? colors.primary,
        ),
      ),
    );

    if (reduce) return badge;

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) {
        final offsetY = -5.0 + (_controller.value * 10.0);
        return Transform.translate(
          offset: Offset(0, offsetY),
          child: child,
        );
      },
      child: badge,
    );
  }
}

/// Pastel circular/rounded icon badge used in Settings, Sheets, and Headers.
class PastelIconBadge extends StatelessWidget {
  const PastelIconBadge({
    super.key,
    required this.icon,
    required this.backgroundColor,
    required this.iconColor,
    this.size = 38,
    this.iconSize = 20,
    this.radius = 12,
  });

  final Object icon;
  final Color backgroundColor;
  final Color iconColor;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: PhosphorIcon(icon, size: iconSize, color: iconColor),
      ),
    );
  }
}
