import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Soft Minimal & Cute pastel color extension mirroring `docs/design/MASTER.md`.
@immutable
final class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.accent,
    required this.accentText,
    required this.cutePink,
    required this.cutePinkContainer,
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.danger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.warning,
    required this.scrim,
    required this.badgeOverlay,
    required this.previewStage,
    required this.shadowColor,
  });

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color accent;
  final Color accentText;
  final Color cutePink;
  final Color cutePinkContainer;
  final Color background;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color danger;
  final Color dangerContainer;
  final Color onDangerContainer;
  final Color warning;
  final Color scrim;
  final Color badgeOverlay;
  final Color previewStage;
  final Color shadowColor;

  static const AppColors light = AppColors(
    primary: Color(0xFF5B7CFA),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFEEF2FF),
    onPrimaryContainer: Color(0xFF364FC7),
    accent: Color(0xFF34C7A9),
    accentText: Color(0xFF158C75),
    cutePink: Color(0xFFFF8BA7),
    cutePinkContainer: Color(0xFFFFF0F4),
    background: Color(0xFFF8F7F4),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF2F1EC),
    border: Color(0xFFECEAE4),
    textPrimary: Color(0xFF1E2430),
    textSecondary: Color(0xFF7A8291),
    textTertiary: Color(0xFF8C94A3),
    danger: Color(0xFFEF5350),
    dangerContainer: Color(0xFFFEECEC),
    onDangerContainer: Color(0xFFC62828),
    warning: Color(0xFFD97706),
    scrim: Color(0x661E2430),
    badgeOverlay: Color(0xB31E2430),
    previewStage: Color(0xFF151821),
    shadowColor: Color(0x141E2430),
  );

  static const AppColors dark = AppColors(
    primary: Color(0xFF8BA2FF),
    onPrimary: Color(0xFF111834),
    primaryContainer: Color(0xFF232B4A),
    onPrimaryContainer: Color(0xFFD0DAFF),
    accent: Color(0xFF56DFC4),
    accentText: Color(0xFF56DFC4),
    cutePink: Color(0xFFFFA6BE),
    cutePinkContainer: Color(0xFF38222A),
    background: Color(0xFF12141B),
    surface: Color(0xFF1B1E28),
    surfaceSubtle: Color(0xFF232734),
    border: Color(0xFF2E3342),
    textPrimary: Color(0xFFF3F4F8),
    textSecondary: Color(0xFF9AA2B2),
    textTertiary: Color(0xFF7D8596),
    danger: Color(0xFFFF7B7B),
    dangerContainer: Color(0xFF3D2024),
    onDangerContainer: Color(0xFFFFB4B4),
    warning: Color(0xFFFBBF24),
    scrim: Color(0x99000000),
    badgeOverlay: Color(0xC212141B),
    previewStage: Color(0xFF0A0C10),
    shadowColor: Color(0x38000000),
  );

  List<BoxShadow> get softShadow => [
        BoxShadow(
          color: shadowColor,
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  @override
  AppColors copyWith({
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? accent,
    Color? accentText,
    Color? cutePink,
    Color? cutePinkContainer,
    Color? background,
    Color? surface,
    Color? surfaceSubtle,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? danger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? warning,
    Color? scrim,
    Color? badgeOverlay,
    Color? previewStage,
    Color? shadowColor,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      cutePink: cutePink ?? this.cutePink,
      cutePinkContainer: cutePinkContainer ?? this.cutePinkContainer,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      warning: warning ?? this.warning,
      scrim: scrim ?? this.scrim,
      badgeOverlay: badgeOverlay ?? this.badgeOverlay,
      previewStage: previewStage ?? this.previewStage,
      shadowColor: shadowColor ?? this.shadowColor,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer:
          Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      cutePink: Color.lerp(cutePink, other.cutePink, t)!,
      cutePinkContainer:
          Color.lerp(cutePinkContainer, other.cutePinkContainer, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      onDangerContainer:
          Color.lerp(onDangerContainer, other.onDangerContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      badgeOverlay: Color.lerp(badgeOverlay, other.badgeOverlay, t)!,
      previewStage: Color.lerp(previewStage, other.previewStage, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
    );
  }
}

/// Soft rounded geometry tokens.
final class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  static const double cardRadius = 22;
  static const double buttonRadius = 18;
  static const double pillRadius = 999;
  static const double inputRadius = 18;
  static const double thumbnailRadius = 14;
  static const double sheetRadius = 28;
  static const double minTouchTarget = 44;
}

final class AppTheme {
  AppTheme._();

  static const String fontFamily = 'NotoSansThai';

  static ThemeData get light => _buildTheme(Brightness.light, AppColors.light);
  static ThemeData get dark => _buildTheme(Brightness.dark, AppColors.dark);

  static Color parseHex(String hex, {Color fallback = const Color(0xFF5B7CFA)}) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    } else if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }

  static ThemeData _buildTheme(Brightness brightness, AppColors c) {
    final isDark = brightness == Brightness.dark;
    final overlayStyle = isDark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: c.background,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: c.background,
          );

    // Generous line-height (1.38 - 1.45) guarantees Thai tone marks never clip.
    final textTheme = TextTheme(
      headlineMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 23,
        fontWeight: FontWeight.w700,
        height: 1.38,
        letterSpacing: -0.2,
        color: c.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.40,
        color: c.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.42,
        color: c.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: c.textPrimary,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.42,
        color: c.textSecondary,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: c.textPrimary,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: c.textSecondary,
      ),
    );

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.onPrimaryContainer,
      secondary: c.accent,
      onSecondary: c.onPrimary,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.textPrimary,
      outline: c.border,
      outlineVariant: c.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.background,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: overlayStyle,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: c.textPrimary, size: 22),
      ),
      cardTheme: CardTheme(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: c.textTertiary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
          borderSide: BorderSide(color: c.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          elevation: 0,
          minimumSize: const Size(AppSpacing.minTouchTarget, 48),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.buttonRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          minimumSize: const Size(AppSpacing.minTouchTarget, 48),
          side: BorderSide(color: c.border),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.buttonRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          minimumSize: const Size(
            AppSpacing.minTouchTarget,
            AppSpacing.minTouchTarget,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            AppSpacing.minTouchTarget,
            AppSpacing.minTouchTarget,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.sheetRadius),
          ),
        ),
        showDragHandle: true,
        dragHandleColor: c.border,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? c.surfaceSubtle : c.textPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.primaryContainer,
        side: BorderSide(color: c.border),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: const StadiumBorder(),
      ),
    );
  }
}

extension AppColorsBuildContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
