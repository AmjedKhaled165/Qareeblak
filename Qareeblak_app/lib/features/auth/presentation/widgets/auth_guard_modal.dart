import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';

/// Reusable authentication prompt modal matching
/// `src/components/features/auth-guard-modal.tsx`.
class AuthGuardModal extends StatelessWidget {
  const AuthGuardModal({
    super.key,
    required this.onLogin,
  });

  final VoidCallback onLogin;

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onLogin,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => AuthGuardModal(onLogin: onLogin),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.lock,
                color: AppColors.info,
                size: 32,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'يجب تسجيل الدخول',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'عذراً، لا يمكنك إتمام هذا الإجراء بدون حساب.\nسجل دخولك الآن واستمتع بكل خدماتنا! 🚀',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: qTheme.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppPrimaryButton(
              label: 'تسجيل الدخول / إنشاء حساب',
              icon: LucideIcons.logIn,
              onPressed: () {
                Navigator.of(context).pop();
                onLogin();
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            AppGhostButton(
              label: 'إلغاء',
              expanded: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
