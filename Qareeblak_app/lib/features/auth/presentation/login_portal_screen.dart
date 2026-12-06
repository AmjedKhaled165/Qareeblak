import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_buttons.dart';

/// Role Portal Selection matching `src/app/login/page.tsx`:
/// Customer portal (`/login/user`) vs Service Provider / Partner portal (`/login/partner`).
class LoginPortalScreen extends ConsumerWidget {
  const LoginPortalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'العودة للرئيسية',
          onPressed: () => context.go(AppRoutes.home),
          icon: const Icon(LucideIcons.arrowRight),
        ),
        actions: [
          IconButton(
            tooltip: themeMode == ThemeMode.dark
                ? 'التبديل إلى الوضع النهاري'
                : 'التبديل إلى الوضع الليلي',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleTheme(),
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? LucideIcons.sun
                  : LucideIcons.moon,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: 64,
                    errorBuilder: (_, _, _) => Icon(
                      LucideIcons.sparkles,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                  ).animate().fadeIn(duration: 350.ms).scale(begin: const Offset(0.9, 0.9)),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '👋 أهلاً بك في قريبلك',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'سجل دخولك عشان تقدر تستفيد بكل المميزات',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),

                  // Customer Card
                  _PortalRoleCard(
                    title: 'أنا عميل',
                    description:
                        'عايز أطلب أكل، أحجز صيانة، أو أدور على خدمات في المدينة.',
                    ctaLabel: 'دخول كمستخدم',
                    icon: LucideIcons.user,
                    accentColor: theme.colorScheme.primary,
                    isSecondary: false,
                    onTap: () => context.push(AppRoutes.loginUser),
                  ).animate().fadeIn(delay: 80.ms).slideY(begin: 0.08),

                  const SizedBox(height: AppSpacing.lg),

                  // Unified Partner / Provider Card
                  _PortalRoleCard(
                    title: 'أنا مقدم خدمة',
                    description:
                        'صاحب مطعم، محل، أو صنايعي وعايز أدير شغلي وأستقبل طلبات.',
                    ctaLabel: 'دخول كشريك',
                    icon: LucideIcons.store,
                    accentColor: AppColors.secondary,
                    isSecondary: true,
                    onTap: () => context.push(AppRoutes.loginPartner),
                  ).animate().fadeIn(delay: 160.ms).slideY(begin: 0.08),

                  const SizedBox(height: AppSpacing.xl),
                  AppGhostButton(
                    label: 'العودة للرئيسية',
                    icon: LucideIcons.arrowRight,
                    expanded: false,
                    onPressed: () => context.go(AppRoutes.home),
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

class _PortalRoleCard extends StatelessWidget {
  const _PortalRoleCard({
    required this.title,
    required this.description,
    required this.ctaLabel,
    required this.icon,
    required this.accentColor,
    required this.isSecondary,
    required this.onTap,
  });

  final String title;
  final String description;
  final String ctaLabel;
  final IconData icon;
  final Color accentColor;
  final bool isSecondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
        side: BorderSide(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Icon(icon, size: 38, color: accentColor),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: qTheme.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (isSecondary)
                AppSecondaryButton(label: ctaLabel, onPressed: onTap)
              else
                AppPrimaryButton(label: ctaLabel, onPressed: onTap),
            ],
          ),
        ),
      ),
    );
  }
}
