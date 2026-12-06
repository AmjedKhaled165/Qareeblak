import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

enum AppToastType { success, error, info, warning }

/// Global toast helper matching `src/components/providers/ToastProvider.tsx`
/// including 1200ms duplicate-message deduplication and RTL accent styling.
class AppToast {
  AppToast._();

  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static final Map<String, DateTime> _recentMessages = <String, DateTime>{};
  static const Duration _dedupeWindow = Duration(milliseconds: 1200);

  static void show(
    String message, {
    AppToastType type = AppToastType.info,
    Duration duration = const Duration(milliseconds: 4200),
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    final key = '${type.name}:$trimmed';
    final now = DateTime.now();
    final previous = _recentMessages[key];
    if (previous != null && now.difference(previous) < _dedupeWindow) {
      return;
    }
    _recentMessages[key] = now;

    final messenger = messengerKey.currentState;
    if (messenger == null) return;

    final (Color accent, IconData icon, String heading) = switch (type) {
      AppToastType.success => (
          AppColors.success,
          LucideIcons.circleCheck,
          'تم بنجاح',
        ),
      AppToastType.error => (
          AppColors.error,
          LucideIcons.circleAlert,
          'تنبيه',
        ),
      AppToastType.warning => (
          AppColors.warning,
          LucideIcons.triangleAlert,
          'تحذير',
        ),
      AppToastType.info => (AppColors.info, LucideIcons.info, 'معلومة'),
    };

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          backgroundColor: Colors.transparent,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          content: Builder(
            builder: (context) {
              final theme = Theme.of(context);
              final isDark = theme.brightness == Brightness.dark;
              return Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkCard : AppColors.lightCard,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkBorder
                        : AppColors.lightBorder,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 6, color: accent),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, color: accent, size: 22),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      heading,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      trimmed,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    messenger.hideCurrentSnackBar(),
                                icon: const Icon(LucideIcons.x, size: 16),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
  }

  static void success(String message) =>
      show(message, type: AppToastType.success);

  static void error(String message) =>
      show(message, type: AppToastType.error);

  static void info(String message) => show(message, type: AppToastType.info);

  static void warning(String message) =>
      show(message, type: AppToastType.warning);
}
