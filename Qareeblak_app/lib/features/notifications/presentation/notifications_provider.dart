import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/notifications_repository.dart';
import '../domain/notification_model.dart';

/// Immutable notification inbox state.
@immutable
class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.isLoading = false,
    this.errorMessage,
  });

  final List<NotificationModel> items;
  final int unreadCount;
  final bool isLoading;
  final String? errorMessage;

  NotificationsState copyWith({
    List<NotificationModel>? items,
    int? unreadCount,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Checks whether a `new-notification` socket payload is addressed to the active session user.
@visibleForTesting
bool matchesNotificationRecipient(
  Map<String, dynamic> map, {
  String? userId,
  String? displayId,
}) {
  final targetUserId = map['userId']?.toString().trim();
  final targetEncodedId = map['encodedUserId']?.toString().trim();
  final hasTargetUserId = targetUserId != null && targetUserId.isNotEmpty;
  final hasTargetEncodedId =
      targetEncodedId != null && targetEncodedId.isNotEmpty;
  if (!hasTargetUserId && !hasTargetEncodedId) return true;

  final known = <String>{
    if (userId != null && userId.trim().isNotEmpty) userId.trim(),
    if (displayId != null && displayId.trim().isNotEmpty) displayId.trim(),
  };
  if (known.isEmpty) return false;

  return (hasTargetUserId && known.contains(targetUserId)) ||
      (hasTargetEncodedId && known.contains(targetEncodedId));
}

/// Manages real-time `new-notification` socket events & REST notification center.
class NotificationsNotifier extends Notifier<NotificationsState> {
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  NotificationsState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    final auth = ref.watch(
      authSessionProvider.select(
        (s) => (s.isAuthenticated, s.isGuest, s.userId, s.displayId),
      ),
    );
    final socket = ref.read(socketServiceProvider);

    void onNewNotification(dynamic raw) {
      if (!_isAlive(generation) || raw is! Map) return;
      final map = Map<String, dynamic>.from(raw);
      if (!matchesNotificationRecipient(
        map,
        userId: auth.$3,
        displayId: auth.$4,
      )) {
        return;
      }

      final payload = map['notification'];
      final notifMap = payload is Map
          ? Map<String, dynamic>.from(payload)
          : map;
      final notif = NotificationModel.fromJson(notifMap);

      final current = state.items;
      if (current.any((n) => n.id == notif.id)) return;

      state = state.copyWith(
        items: [notif, ...current],
        unreadCount: notif.isRead ? state.unreadCount : state.unreadCount + 1,
      );

      AppToast.info('${notif.title}: ${notif.message}');
    }

    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
      socket.off('new-notification', onNewNotification);
    });

    if (!auth.$1 || auth.$2) {
      return const NotificationsState();
    }

    socket.on('new-notification', onNewNotification);

    Future.microtask(refresh);
    return const NotificationsState();
  }

  Future<void> refresh() async {
    final generation = _lifecycleGeneration;
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) return;

    state = state.copyWith(isLoading: true, clearError: true);
    final repo = ref.read(notificationsRepositoryProvider);

    try {
      final results = await Future.wait([
        repo.getNotifications(),
        repo.getUnreadCount(),
      ]);
      if (!_isAlive(generation)) return;

      final list = results[0] as List<NotificationModel>;
      final count = results[1] as int;
      state = state.copyWith(
        items: list,
        unreadCount: count,
        isLoading: false,
      );
    } catch (e) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل الإشعارات',
      );
    }
  }

  Future<void> markAsRead(int id) async {
    final idx = state.items.indexWhere((n) => n.id == id);
    final wasUnread = idx != -1 && !state.items[idx].isRead;

    if (idx != -1 && wasUnread) {
      final updated = List<NotificationModel>.from(state.items);
      updated[idx] = updated[idx].copyWith(isRead: true);
      state = state.copyWith(
        items: updated,
        unreadCount: (state.unreadCount - 1).clamp(0, 9999),
      );
    }

    try {
      await ref.read(notificationsRepositoryProvider).markAsRead(id);
    } catch (_) {}
  }

  Future<void> markAllAsRead() async {
    if (state.unreadCount == 0 && state.items.every((n) => n.isRead)) return;

    final updated = state.items.map((n) => n.copyWith(isRead: true)).toList();
    state = state.copyWith(items: updated, unreadCount: 0);

    try {
      await ref.read(notificationsRepositoryProvider).markAllAsRead();
      AppToast.success('تم تحديد جميع الإشعارات كمقروءة');
    } catch (_) {}
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, NotificationsState>(
  NotificationsNotifier.new,
);

final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider).unreadCount;
});
