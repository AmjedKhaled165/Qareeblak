import 'package:flutter/foundation.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/router/app_routes.dart';

/// In-app notification model matching `server/routes/notifications.js`.
@immutable
class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    this.referenceId,
    this.isRead = false,
    required this.createdAt,
  });

  final int id;
  final String userId;
  final String title;
  final String message;
  final String type; // 'chat_alert' | 'appointment_update' | 'status_update' | 'order_alert' | 'new_booking' | 'info'
  final String? referenceId;
  final bool isRead;
  final DateTime createdAt;

  NotificationModel copyWith({
    int? id,
    String? userId,
    String? title,
    String? message,
    String? type,
    String? referenceId,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      referenceId: referenceId ?? this.referenceId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Resolves deep-link GoRouter path based on notification [type],
  /// [referenceId], and the signed-in user's [role].
  String? resolveRoutePath({UserRole? role}) {
    final ref = referenceId?.trim();

    if (role == UserRole.provider) {
      if (type == 'chat_alert' && ref != null && ref.isNotEmpty) {
        return AppRoutes.providerDashboard;
      }
      if (type == 'appointment_update' ||
          type == 'appointment_negotiation' ||
          type == 'appointment_confirmed' ||
          type == 'status_update' ||
          type == 'order_status_update' ||
          type == 'order_alert' ||
          type == 'new_booking' ||
          type == 'new_order' ||
          type == 'booking_confirmed') {
        return AppRoutes.providerDashboard;
      }
    }

    if (role != null && role.isPartnerStaff) {
      if (ref != null &&
          ref.isNotEmpty &&
          (type == 'order_alert' ||
              type == 'status_update' ||
              type == 'order_status_update' ||
              type == 'new_booking' ||
              type == 'new_order')) {
        return AppRoutes.partnerOrderDetailPath(ref);
      }
      return AppRoutes.partnerRoot;
    }

    if (role == UserRole.admin) {
      if (type == 'order_alert' ||
          type == 'status_update' ||
          type == 'order_status_update' ||
          type == 'new_booking' ||
          type == 'new_order') {
        return AppRoutes.adminOrders;
      }
      return AppRoutes.admin;
    }

    if (ref == null || ref.isEmpty) return null;

    if (type == 'chat_alert') {
      return '/chat/${Uri.encodeComponent(ref)}';
    }

    if (type == 'appointment_update' ||
        type == 'appointment_negotiation' ||
        type == 'appointment_confirmed' ||
        type == 'status_update' ||
        type == 'order_status_update' ||
        type == 'order_alert' ||
        type == 'new_booking' ||
        type == 'new_order' ||
        type == 'booking_confirmed') {
      return '/track/${Uri.encodeComponent(ref)}';
    }

    return null;
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is int
        ? rawId
        : int.tryParse('$rawId') ?? DateTime.now().millisecondsSinceEpoch;
    final rawCreated = (json['created_at'] ?? json['createdAt'])?.toString();
    final createdAt = rawCreated != null
        ? (DateTime.tryParse(rawCreated) ?? DateTime.now())
        : DateTime.now();

    return NotificationModel(
      id: id,
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      title: (json['title'] ?? 'إشعار جديد').toString(),
      message: (json['message'] ?? '').toString(),
      type: (json['type'] ?? 'info').toString(),
      referenceId:
          (json['reference_id'] ?? json['referenceId'])?.toString(),
      isRead: json['is_read'] == true || json['isRead'] == true,
      createdAt: createdAt,
    );
  }
}
