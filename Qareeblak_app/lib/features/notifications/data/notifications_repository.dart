import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../domain/notification_model.dart';

/// Repository for `/api/notifications/*` endpoints.
class NotificationsRepository {
  NotificationsRepository(this._dio);

  final DioClient _dio;

  Future<List<NotificationModel>> getNotifications({
    bool unreadOnly = false,
  }) async {
    final res = await _dio.request<dynamic>(
      ApiEndpoints.notifications,
      queryParameters: {
        if (unreadOnly) 'unread': 'true',
      },
    );
    final raw = res.data;
    final List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['notifications'] is List) {
      list = raw['notifications'] as List<dynamic>;
    } else {
      list = const [];
    }

    return list
        .whereType<Map>()
        .map((e) => NotificationModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<int> getUnreadCount() async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.notificationsUnreadCount,
    );
    final body = res.data ?? const <String, dynamic>{};
    return (body['count'] as num?)?.toInt() ??
        int.tryParse('${body['count'] ?? 0}') ??
        0;
  }

  Future<void> markAsRead(int id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.notificationRead(id.toString()),
      method: 'PATCH',
    );
  }

  Future<void> markAllAsRead() async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.notificationsReadAll,
      method: 'PATCH',
    );
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  return NotificationsRepository(ref.watch(dioClientProvider));
});
