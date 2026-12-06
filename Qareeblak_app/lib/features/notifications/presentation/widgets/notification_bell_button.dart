import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../notifications_provider.dart';
import 'notifications_sheet.dart';

/// Header bell icon displaying unread notifications badge for authenticated non-guest users.
class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canReceiveNotifications = ref.watch(
      authSessionProvider.select((s) => s.isAuthenticated && !s.isGuest),
    );
    if (!canReceiveNotifications) {
      return const SizedBox.shrink();
    }

    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final label = unreadCount > 9 ? '9+' : '$unreadCount';

    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () {
        ref.read(notificationsProvider.notifier).refresh();
        NotificationsSheet.show(context);
      },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(LucideIcons.bell),
          if (unreadCount > 0)
            PositionedDirectional(
              top: -5,
              start: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
