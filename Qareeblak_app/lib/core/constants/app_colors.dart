import 'package:material_ui/material_ui.dart';

/// Exact brand, surface, text, and semantic color tokens extracted from
/// `src/app/globals.css`, `src/styles/globals.css`, and `src/styles/light-mode-colors.ts`.
class AppColors {
  AppColors._();

  // ===========================================================================
  // BRAND ACCENTS
  // ===========================================================================
  static const Color primaryLight = Color(0xFF4F46E5); // Indigo 600
  static const Color primaryDark = Color(0xFF6366F1); // Indigo 500
  static const Color primaryForeground = Color(0xFFFFFFFF);

  static const Color secondary = Color(0xFFF97316); // Partner Orange 500
  static const Color secondaryForeground = Color(0xFFFFFFFF);

  static const Color highlightLight = Color(0xFFFFCC18);
  static const Color highlightForegroundLight = Color(0xFF1E293B);
  static const Color highlightDark = Color(0xFFFED330);
  static const Color highlightForegroundDark = Color(0xFF0F172A);

  static const Color violet = Color(0xFF8B5CF6); // Violet 500
  static const Color violetDeep = Color(0xFF7C3AED); // Violet 600

  // ===========================================================================
  // LIGHT MODE PALETTE
  // ===========================================================================
  static const Color lightBackground = Color(0xFFF8FAFC); // Slate 50
  static const Color lightBackgroundPure = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightElevated = Color(0xFFF1F5F9); // Slate 100
  static const Color lightSecondarySurface = Color(0xFFF9FAFB); // Gray 50
  static const Color lightBorder = Color(0xFFE2E8F0); // Slate 200
  static const Color lightBorderLighter = Color(0xFFF1F5F9); // Slate 100
  static const Color lightTextPrimary = Color(0xFF0F172A); // Slate 900
  static const Color lightTextSecondary = Color(0xFF475569); // Slate 600
  static const Color lightTextTertiary = Color(0xFF64748B); // Slate 500
  static const Color lightTextMuted = Color(0xFF94A3B8); // Slate 400
  static const Color lightTextDisabled = Color(0xFFCBD5E1); // Slate 300

  // ===========================================================================
  // DARK MODE PALETTE
  // ===========================================================================
  static const Color darkBackground = Color(0xFF020617); // Slate 950
  static const Color darkCard = Color(0xFF0F172A); // Slate 900
  static const Color darkElevated = Color(0xFF1E293B); // Slate 800
  static const Color darkBorder = Color(0xFF1E293B); // Slate 800
  static const Color darkTextPrimary = Color(0xFFF8FAFC); // Slate 50
  static const Color darkTextSecondary = Color(0xFFCBD5E1); // Slate 300
  static const Color darkTextMuted = Color(0xFF94A3B8); // Slate 400
  static const Color darkCardForeground = Color(0xFFF1F5F9); // Slate 100

  // ===========================================================================
  // SEMANTIC & STATUS COLORS
  // ===========================================================================
  static const Color success = Color(0xFF10B981); // Emerald 500
  static const Color successSoft = Color(0xFFD1FAE5);
  static const Color successDarkText = Color(0xFF047857);

  static const Color warning = Color(0xFFF59E0B); // Amber 500
  static const Color warningSoft = Color(0xFFFEF3C7);
  static const Color warningDarkText = Color(0xFFB45309);

  static const Color error = Color(0xFFEF4444); // Red 500
  static const Color errorRose = Color(0xFFE11D48); // Rose 600
  static const Color errorSoft = Color(0xFFFEE2E2);
  static const Color errorDarkText = Color(0xFFB91C1C);

  static const Color info = Color(0xFF3B82F6); // Blue 500
  static const Color infoSoft = Color(0xFFDBEAFE);
  static const Color infoDarkText = Color(0xFF1E40AF);

  static const Color completionSoft = Color(0xFFEDE9FE);
  static const Color completionDarkText = Color(0xFF5B21B6);

  // ===========================================================================
  // BRAND GRADIENTS
  // ===========================================================================
  static const LinearGradient activeNavGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [violetDeep, primaryLight],
  );

  static const LinearGradient partnerHeaderGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [Color(0xFF0F172A), Color(0xFF1E1B4B)],
  );

  static const LinearGradient adminBadgeGradient = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [primaryLight, Color(0xFF9333EA)],
  );
}
