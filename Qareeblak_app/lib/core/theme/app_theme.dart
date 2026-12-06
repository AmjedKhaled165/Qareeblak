import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

/// Custom theme extension for Qareeblak-specific tokens not present in Material [ColorScheme].
@immutable
class QareeblakThemeExtension extends ThemeExtension<QareeblakThemeExtension> {
  const QareeblakThemeExtension({
    required this.secondary,
    required this.highlight,
    required this.highlightForeground,
    required this.cardBorder,
    required this.elevatedSurface,
    required this.textSecondary,
    required this.textMuted,
    required this.shimmerBase,
    required this.shimmerHighlight,
    required this.glassBackground,
    required this.isDark,
  });

  final Color secondary;
  final Color highlight;
  final Color highlightForeground;
  final Color cardBorder;
  final Color elevatedSurface;
  final Color textSecondary;
  final Color textMuted;
  final Color shimmerBase;
  final Color shimmerHighlight;
  final Color glassBackground;
  final bool isDark;

  static const light = QareeblakThemeExtension(
    secondary: AppColors.secondary,
    highlight: AppColors.highlightLight,
    highlightForeground: AppColors.highlightForegroundLight,
    cardBorder: AppColors.lightBorder,
    elevatedSurface: AppColors.lightElevated,
    textSecondary: AppColors.lightTextSecondary,
    textMuted: AppColors.lightTextMuted,
    shimmerBase: Color(0xFFE2E8F0),
    shimmerHighlight: Color(0xFFF8FAFC),
    glassBackground: Color(0xE6FFFFFF),
    isDark: false,
  );

  static const dark = QareeblakThemeExtension(
    secondary: AppColors.secondary,
    highlight: AppColors.highlightDark,
    highlightForeground: AppColors.highlightForegroundDark,
    cardBorder: AppColors.darkBorder,
    elevatedSurface: AppColors.darkElevated,
    textSecondary: AppColors.darkTextSecondary,
    textMuted: AppColors.darkTextMuted,
    shimmerBase: Color(0xFF1E293B),
    shimmerHighlight: Color(0xFF334155),
    glassBackground: Color(0xD90F172A),
    isDark: true,
  );

  @override
  QareeblakThemeExtension copyWith({
    Color? secondary,
    Color? highlight,
    Color? highlightForeground,
    Color? cardBorder,
    Color? elevatedSurface,
    Color? textSecondary,
    Color? textMuted,
    Color? shimmerBase,
    Color? shimmerHighlight,
    Color? glassBackground,
    bool? isDark,
  }) {
    return QareeblakThemeExtension(
      secondary: secondary ?? this.secondary,
      highlight: highlight ?? this.highlight,
      highlightForeground: highlightForeground ?? this.highlightForeground,
      cardBorder: cardBorder ?? this.cardBorder,
      elevatedSurface: elevatedSurface ?? this.elevatedSurface,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
      glassBackground: glassBackground ?? this.glassBackground,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  QareeblakThemeExtension lerp(
    covariant ThemeExtension<QareeblakThemeExtension>? other,
    double t,
  ) {
    if (other is! QareeblakThemeExtension) return this;
    return QareeblakThemeExtension(
      secondary: Color.lerp(secondary, other.secondary, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      highlightForeground: Color.lerp(
        highlightForeground,
        other.highlightForeground,
        t,
      )!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
      glassBackground: Color.lerp(glassBackground, other.glassBackground, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension QareeblakThemeContext on BuildContext {
  QareeblakThemeExtension get qTheme =>
      Theme.of(this).extension<QareeblakThemeExtension>() ??
      QareeblakThemeExtension.dark;
}

class AppTheme {
  AppTheme._();

  static TextTheme _buildCairoTextTheme(
    TextTheme base, {
    required Color primaryText,
    required Color secondaryText,
  }) {
    final cairo = GoogleFonts.cairoTextTheme(base);
    return cairo.copyWith(
      displayLarge: cairo.displayLarge?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w900,
      ),
      displayMedium: cairo.displayMedium?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w900,
      ),
      headlineLarge: cairo.headlineLarge?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: cairo.headlineMedium?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w800,
      ),
      headlineSmall: cairo.headlineSmall?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: cairo.titleLarge?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: cairo.titleMedium?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w700,
      ),
      titleSmall: cairo.titleSmall?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: cairo.bodyLarge?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
      bodyMedium: cairo.bodyMedium?.copyWith(
        color: secondaryText,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
      bodySmall: cairo.bodySmall?.copyWith(
        color: secondaryText,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: cairo.labelLarge?.copyWith(
        color: primaryText,
        fontWeight: FontWeight.w700,
      ),
      labelMedium: cairo.labelMedium?.copyWith(
        color: secondaryText,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: cairo.labelSmall?.copyWith(
        color: secondaryText,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static ThemeData get lightTheme {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.primaryLight,
      onPrimary: AppColors.primaryForeground,
      secondary: AppColors.secondary,
      onSecondary: AppColors.secondaryForeground,
      tertiary: AppColors.violet,
      onTertiary: Colors.white,
      error: AppColors.error,
      onError: Colors.white,
      surface: AppColors.lightCard,
      onSurface: AppColors.lightTextPrimary,
      surfaceContainerHighest: AppColors.lightElevated,
      onSurfaceVariant: AppColors.lightTextSecondary,
      outline: AppColors.lightBorder,
      outlineVariant: AppColors.lightBorderLighter,
    );

    final textTheme = _buildCairoTextTheme(
      ThemeData.light().textTheme,
      primaryText: AppColors.lightTextPrimary,
      secondaryText: AppColors.lightTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      fontFamily: GoogleFonts.cairo().fontFamily,
      textTheme: textTheme,
      extensions: const [QareeblakThemeExtension.light],
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightCard.withValues(alpha: 0.92),
        foregroundColor: AppColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.lightTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: const BorderSide(color: AppColors.lightBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightCard,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        hintStyle: GoogleFonts.cairo(
          color: AppColors.lightTextMuted,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(
            color: AppColors.primaryLight,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.error, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryLight,
          foregroundColor: AppColors.primaryForeground,
          minimumSize: const Size(double.infinity, AppSpacing.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightTextPrimary,
          minimumSize: const Size(double.infinity, AppSpacing.buttonHeight),
          side: const BorderSide(color: AppColors.lightBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkCard,
        contentTextStyle: GoogleFonts.cairo(
          color: AppColors.darkTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.primaryDark,
      onPrimary: AppColors.primaryForeground,
      secondary: AppColors.secondary,
      onSecondary: AppColors.secondaryForeground,
      tertiary: AppColors.violet,
      onTertiary: Colors.white,
      error: AppColors.error,
      onError: Colors.white,
      surface: AppColors.darkCard,
      onSurface: AppColors.darkTextPrimary,
      surfaceContainerHighest: AppColors.darkElevated,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.darkBorder,
      outlineVariant: Color(0xFF334155),
    );

    final textTheme = _buildCairoTextTheme(
      ThemeData.dark().textTheme,
      primaryText: AppColors.darkTextPrimary,
      secondaryText: AppColors.darkTextSecondary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      fontFamily: GoogleFonts.cairo().fontFamily,
      textTheme: textTheme,
      extensions: const [QareeblakThemeExtension.dark],
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBackground.withValues(alpha: 0.9),
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.darkTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: const BorderSide(color: AppColors.darkBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkCard,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        hintStyle: GoogleFonts.cairo(
          color: AppColors.darkTextMuted,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(
            color: AppColors.primaryDark,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.error, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryDark,
          foregroundColor: AppColors.primaryForeground,
          minimumSize: const Size(double.infinity, AppSpacing.buttonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkTextPrimary,
          minimumSize: const Size(double.infinity, AppSpacing.buttonHeight),
          side: const BorderSide(color: AppColors.darkBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkElevated,
        contentTextStyle: GoogleFonts.cairo(
          color: AppColors.darkTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
      ),
    );
  }
}
