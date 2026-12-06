import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/notification_model.dart';
import '../notifications_provider.dart';

enum _NotificationFilter { all, unread }

/// Modal bottom sheet displaying customer/provider notifications with
/// filter chips, single & bulk read actions, and deep-link navigation.
class NotificationsSheet extends ConsumerStatefulWidget {
  const NotificationsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.78,
        child: NotificationsSheet(),
      ),
    );
  }

  @override
  ConsumerState<NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<NotificationsSheet> {
  _NotificationFilter _filter = _NotificationFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(notificationsProvider);
    final notifier = ref.read(notificationsProvider.notifier);

    final filtered = _filter == _NotificationFilter.unread
        ? state.items.where((n) => !n.isRead).toList()
        : state.items;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      child: Column(
        children: [
          // Drag handle + Header
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: qTheme.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'الإشعارات',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (state.unreadCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusPill,
                                ),
                              ),
                              child: Text(
                                '${state.unreadCount} جديد',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          if (state.unreadCount > 0)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: notifier.markAllAsRead,
                              icon: const Icon(LucideIcons.checkCheck, size: 15),
                              label: const Text(
                                'تحديد الكل كمقروء',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('الكل'),
                    selected: _filter == _NotificationFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _NotificationFilter.all),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ChoiceChip(
                    label: const Text('غير المقروءة'),
                    selected: _filter == _NotificationFilter.unread,
                    onSelected: (_) =>
                        setState(() => _filter = _NotificationFilter.unread),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: AppSpacing.md),

          // List
          Expanded(
            child: RefreshIndicator(
              onRefresh: notifier.refresh,
              child: state.isLoading && state.items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? ListView(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 56,
                                horizontal: AppSpacing.lg,
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    LucideIcons.bellOff,
                                    size: 42,
                                    color: qTheme.textMuted,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    _filter == _NotificationFilter.unread
                                        ? 'لا توجد إشعارات غير مقروءة'
                                        : 'لا توجد إشعارات',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: qTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            color: qTheme.cardBorder.withValues(alpha: 0.6),
                          ),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return _NotificationTile(
                              notification: item,
                              onTap: () => _handleTap(item),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleTap(NotificationModel notification) async {
    if (!notification.isRead) {
      await ref.read(notificationsProvider.notifier).markAsRead(notification.id);
    }
    if (!mounted) return;

    final role = ref.read(authSessionProvider).role;
    final route = notification.resolveRoutePath(role: role);
    if (route != null) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push(
        route,
        extra: notification.type == 'chat_alert'
            ? {'providerName': notification.title}
            : null,
      );
      return;
    }

    // Fallback details modal when notification has no navigable route
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(notification.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notification.message),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _formatRelativeTime(notification.createdAt),
              style: Theme.of(ctx).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  final NotificationModel notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final unread = !notification.isRead;
    final (IconData icon, Color accent) = _iconForType(notification.type);

    return InkWell(
      onTap: onTap,
      child: Container(
        color: unread
            ? theme.colorScheme.primary.withValues(alpha: 0.05)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: accent.withValues(alpha: 0.14),
              child: Icon(icon, size: 18, color: accent),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: unread ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                  if (notification.message.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      notification.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    _formatRelativeTime(notification.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: qTheme.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                margin: const EdgeInsetsDirectional.only(top: 6, start: 6),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  (IconData, Color) _iconForType(String type) {
    return switch (type) {
      'chat_alert' => (LucideIcons.messageSquare, AppColors.successDarkText),
      'appointment_update' => (LucideIcons.calendarClock, AppColors.info),
      'status_update' ||
      'order_alert' ||
      'new_booking' =>
        (LucideIcons.truck, AppColors.secondary),
      _ => (LucideIcons.bell, AppColors.primaryLight),
    };
  }
}

String _formatRelativeTime(DateTime createdAt) {
  final diff = DateTime.now().difference(createdAt.toLocal());
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
  final d = createdAt.toLocal();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
