import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/domain/discovery_models.dart';
import '../../../explore/presentation/discovery_providers.dart';
import 'extra_service_modal.dart';

/// 3 quick-action extra services section matching
/// `src/components/home/ExtraServicesSection.tsx`, including automatic
/// resumption of pending intent after login redirect.
class ExtraServicesSection extends ConsumerStatefulWidget {
  const ExtraServicesSection({super.key});

  @override
  ConsumerState<ExtraServicesSection> createState() =>
      _ExtraServicesSectionState();
}

class _ExtraServicesSectionState extends ConsumerState<ExtraServicesSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeResumePendingIntent(ref.read(authSessionProvider));
    });
  }

  void _maybeResumePendingIntent(AuthSessionState session) {
    if (!mounted || !session.isAuthenticated || session.isGuest) return;
    final pending =
        ref.read(pendingExtraServiceProvider.notifier).consumeIfFresh();
    if (pending != null) {
      ExtraServiceModal.show(context, initialCategory: pending.category);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthSessionState>(authSessionProvider, (previous, next) {
      if ((previous == null || !previous.isAuthenticated || previous.isGuest) &&
          next.isAuthenticated &&
          !next.isGuest) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _maybeResumePendingIntent(next);
        });
      }
    });

    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: const Icon(
                LucideIcons.sparkles,
                color: AppColors.warning,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'خدمات إضافية وسريعة',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    'شحن كروت، توصيلات أفراد، وتوصيل طرود بكبسة زر',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _ExtraServiceCard(
          icon: LucideIcons.zap,
          accent: AppColors.warning,
          badgeText: 'خدمة سريعة ⚡',
          title: 'شحن كروت (كهرباء / مياه / غاز)',
          subtitle: 'اطلب مندوب يتولى استلام وشحن الكارت أو تعبئته في أسرع وقت.',
          ctaLabel: 'اطلب مندوب الآن',
          footerTag: 'بدون انتظار',
          onTap: () => ExtraServiceModal.show(
            context,
            initialCategory: ExtraServiceType.utility,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _ExtraServiceCard(
          icon: LucideIcons.car,
          accent: AppColors.info,
          badgeText: 'توصيلة 🚗',
          title: 'توصيلة مشوار (أفراد)',
          subtitle: 'توصيل داخل وخارج أسيوط الجديدة مع أفضل الكباتن والمناديب.',
          ctaLabel: 'اطلب مشوار الآن',
          footerTag: 'أمان وراحة',
          onTap: () => ExtraServiceModal.show(
            context,
            initialCategory: ExtraServiceType.ride,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _ExtraServiceCard(
          icon: LucideIcons.package,
          accent: AppColors.success,
          badgeText: 'نقل طرود 📦',
          title: 'توصيل طرد / غرض',
          subtitle: 'انقل أوراق، هدايا، أو أي غرض من مكانك لأي مكان آخر فوراً.',
          ctaLabel: 'إرسال طرد الآن',
          footerTag: 'تسليم مباشر',
          onTap: () => ExtraServiceModal.show(
            context,
            initialCategory: ExtraServiceType.parcel,
          ),
        ),
      ],
    );
  }
}

class _ExtraServiceCard extends StatelessWidget {
  const _ExtraServiceCard({
    required this.icon,
    required this.accent,
    required this.badgeText,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.footerTag,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String badgeText;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final String footerTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: BorderSide(color: accent.withValues(alpha: 0.28)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                accent.withValues(alpha: 0.08),
                theme.cardColor,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: Colors.white, size: 22),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      border: Border.all(color: accent.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      badgeText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: qTheme.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Divider(height: 1, color: qTheme.cardBorder),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ctaLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.chevronLeft, color: accent, size: 16),
                    ],
                  ),
                  Text(
                    footerTag,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: qTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
