import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../providers/courier_tracking_provider.dart';

/// Mandatory 24-hour GPS activation overlay for Halan couriers matching
/// `src/components/partner/tracking-guard.tsx`.
class TrackingGuard extends ConsumerWidget {
  const TrackingGuard({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCourier = ref.watch(
      authSessionProvider.select((s) => s.role == UserRole.partnerCourier),
    );
    final tracking = ref.watch(courierTrackingProvider);

    final shouldBlock = isCourier &&
        (!tracking.isTracking || tracking.isExpired);

    if (!shouldBlock) {
      return child;
    }

    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Stack(
      children: [
        IgnorePointer(child: child),
        Positioned.fill(
          child: Container(
            color: AppColors.darkBackground.withValues(alpha: 0.94),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 36,
                        backgroundColor:
                            AppColors.violet.withValues(alpha: 0.14),
                        child: const Icon(
                          LucideIcons.mapPin,
                          size: 36,
                          color: AppColors.violet,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'تنشيط الموقع مطلوب',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'لبدء العمل واستخدام التطبيق، يجب عليك تنشيط خدمة الموقع. سيظل التتبع نشطاً لمدة 24 ساعة لضمان استلام الطلبات.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.violetDeep,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 52),
                      ),
                      onPressed: tracking.isActivating
                          ? null
                          : () => ref
                              .read(courierTrackingProvider.notifier)
                              .startTracking(),
                      icon: tracking.isActivating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.navigation, size: 20),
                      label: Text(
                        tracking.isActivating
                            ? 'جارٍ التفعيل...'
                            : 'تنشيط الموقع وبدء العمل',
                      ),
                    ),
                    if (tracking.errorMessage != null &&
                        tracking.errorMessage!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        tracking.errorMessage!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.errorDarkText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'لا يمكن استخدام التطبيق بدون تفعيل الموقع',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: qTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
