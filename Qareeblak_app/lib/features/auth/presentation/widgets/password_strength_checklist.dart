import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/auth_validators.dart';

/// Live strong-password checklist matching `src/app/login/user/page.tsx`.
class PasswordStrengthChecklist extends StatelessWidget {
  const PasswordStrengthChecklist({
    super.key,
    required this.password,
  });

  final String password;

  @override
  Widget build(BuildContext context) {
    final checks = AuthValidators.checkPassword(password);
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: qTheme.elevatedSurface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: qTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ChecklistRow(
            label: '8 أحرف على الأقل',
            passed: checks.minLength,
            theme: theme,
            muted: qTheme.textMuted,
          ),
          const SizedBox(height: 6),
          _ChecklistRow(
            label: 'حرف كبير (A-Z)',
            passed: checks.hasUpper,
            theme: theme,
            muted: qTheme.textMuted,
          ),
          const SizedBox(height: 6),
          _ChecklistRow(
            label: 'حرف صغير (a-z)',
            passed: checks.hasLower,
            theme: theme,
            muted: qTheme.textMuted,
          ),
          const SizedBox(height: 6),
          _ChecklistRow(
            label: 'رقم (0-9)',
            passed: checks.hasNumber,
            theme: theme,
            muted: qTheme.textMuted,
          ),
          const SizedBox(height: 6),
          _ChecklistRow(
            label: 'رمز خاص (!@#\$...)',
            passed: checks.hasSymbol,
            theme: theme,
            muted: qTheme.textMuted,
          ),
        ],
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.label,
    required this.passed,
    required this.theme,
    required this.muted,
  });

  final String label;
  final bool passed;
  final ThemeData theme;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          passed ? LucideIcons.circleCheck : LucideIcons.circleAlert,
          size: 15,
          color: passed ? AppColors.success : muted,
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: passed ? AppColors.success : muted,
            fontWeight: passed ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
