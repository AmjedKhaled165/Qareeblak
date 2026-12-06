import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_toast.dart';
import 'auth_controller.dart';

/// Unified Partner & Provider Login screen matching `src/app/login/partner/page.tsx`:
/// 1. Tries `POST /halan/auth/login` for Halan Partner roles (Owner, Supervisor, Courier).
/// 2. Falls back to `POST /auth/login` for Service Providers / Admins.
/// 3. Blocks Customer accounts with clear Arabic error and redirects by role.
class PartnerLoginScreen extends ConsumerStatefulWidget {
  const PartnerLoginScreen({super.key});

  @override
  ConsumerState<PartnerLoginScreen> createState() => _PartnerLoginScreenState();
}

class _PartnerLoginScreenState extends ConsumerState<PartnerLoginScreen> {
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final identifier = _identifierCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (identifier.isEmpty || password.isEmpty) {
      setState(() => _localError = 'يرجى ملء جميع الحقول');
      return;
    }

    setState(() => _localError = null);
    ref.read(authControllerProvider.notifier).clearError();

    final role = await ref
        .read(authControllerProvider.notifier)
        .loginPartnerOrProvider(
          identifier: identifier,
          password: password,
        );

    if (!mounted || role == null) return;

    switch (role) {
      case UserRole.partnerOwner:
        AppToast.success('أهلاً بك يا مالك النظام 👋');
        context.go(AppRoutes.partnerOwner);
      case UserRole.partnerSupervisor:
        AppToast.success('أهلاً بك في لوحة المشرف 👋');
        context.go(AppRoutes.partnerManager);
      case UserRole.partnerCourier:
        AppToast.success('أهلاً بك يا كابتن 👋');
        context.go(AppRoutes.partnerDriver);
      case UserRole.admin:
        AppToast.success('أهلاً بك في لوحة المسؤول 🔐');
        context.go(AppRoutes.admin);
      case UserRole.provider:
        AppToast.success('أهلاً بك في لوحة تحكم مقدمي الخدمات! 💼');
        context.go(AppRoutes.providerDashboard);
      case UserRole.customer:
      case UserRole.guest:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final authState = ref.watch(authControllerProvider);
    final error = _localError ?? authState.error;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'العودة',
          onPressed: () => context.go(AppRoutes.login),
          icon: const Icon(LucideIcons.arrowRight),
        ),
        title: const Text('بوابة الشركاء'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                  side: BorderSide(color: qTheme.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                theme.colorScheme.primary.withValues(alpha: 0.25),
                                AppColors.violet.withValues(alpha: 0.16),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusXl,
                            ),
                            border: Border.all(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Image.asset(
                            'assets/images/logo.png',
                            errorBuilder: (_, _, _) => Icon(
                              LucideIcons.store,
                              size: 40,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'بوابة مقدمي الخدمة',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'سجل دخولك لإدارة الطلبات والخدمات',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: const [
                          _RoleChip(
                            label: 'أصحاب المحلات',
                            color: AppColors.primaryLight,
                          ),
                          _RoleChip(
                            label: 'الكوريرات',
                            color: AppColors.violet,
                          ),
                          _RoleChip(
                            label: 'المشرفين',
                            color: AppColors.secondary,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusSm,
                            ),
                            border: Border.all(
                              color: AppColors.error.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            '⚠️ $error',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      AppTextField(
                        controller: _identifierCtrl,
                        label: 'اسم المستخدم أو البريد الإلكتروني',
                        hintText: 'أدخل اسم المستخدم أو البريد الإلكتروني',
                        prefixIcon: LucideIcons.user,
                        forceLtr: true,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() => _localError = null),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppPasswordField(
                        controller: _passwordCtrl,
                        label: 'كلمة المرور',
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() => _localError = null),
                        onFieldSubmitted: (_) => _handleLogin(),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      AppPrimaryButton(
                        label: authState.isLoading
                            ? 'جاري الدخول...'
                            : 'تسجيل الدخول 🔐',
                        isLoading: authState.isLoading,
                        onPressed: _handleLogin,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        children: [
                          Text(
                            'لست شريكاً بعد؟',
                            style: theme.textTheme.bodyMedium,
                          ),
                          TextButton(
                            onPressed: () => context.push(AppRoutes.join),
                            child: const Text('انضم إلينا الآن'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.04),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}
