import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../../explore/domain/discovery_models.dart';
import '../domain/provider_dashboard_models.dart';

/// Repository powering `/provider-dashboard`: provider profile/status,
/// paginated bookings, booking status/appointment actions, provider-initiated
/// delivery orders, and services CRUD.
class ProviderDashboardRepository {
  ProviderDashboardRepository(this._dio);

  final DioClient _dio;

  Future<ProviderModel?> getProviderByEmail(String email) async {
    final res = await _dio.request<dynamic>(
      ApiEndpoints.providerByEmail(email),
    );
    final raw = res.data;
    if (raw is Map<String, dynamic>) {
      final inner = raw['provider'];
      if (inner is Map) {
        return ProviderModel.fromJson(Map<String, dynamic>.from(inner));
      }
      return ProviderModel.fromJson(raw);
    }
    if (raw is Map) {
      return ProviderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<ProviderModel?> getProviderById(String id) async {
    final res = await _dio.request<dynamic>(ApiEndpoints.providerById(id));
    final raw = res.data;
    if (raw is Map<String, dynamic>) {
      final inner = raw['provider'];
      if (inner is Map) {
        return ProviderModel.fromJson(Map<String, dynamic>.from(inner));
      }
      return ProviderModel.fromJson(raw);
    }
    if (raw is Map) {
      return ProviderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<bool> toggleOnlineStatus(bool isOnline) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.providerStatus,
      method: 'PUT',
      data: {'isOnline': isOnline},
    );
    final body = res.data ?? const <String, dynamic>{};
    if (body['isOnline'] is bool) return body['isOnline'] as bool;
    return isOnline;
  }

  Future<ProviderBookingsPage> getProviderBookings(
    String providerId, {
    int page = 1,
    int limit = 15,
    String? lastId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.bookingsByProvider(providerId),
      queryParameters: {
        'page': '$page',
        'limit': '$limit',
        'lastId': ?lastId,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawList = (body['bookings'] as List?) ?? const [];
    final bookings = rawList
        .whereType<Map>()
        .map((e) => ProviderBookingModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final pagination = body['pagination'] is Map
        ? Map<String, dynamic>.from(body['pagination'] as Map)
        : const <String, dynamic>{};

    return ProviderBookingsPage(
      bookings: bookings,
      page: (pagination['page'] as num?)?.toInt() ?? page,
      limit: (pagination['limit'] as num?)?.toInt() ?? limit,
      hasMore: pagination['hasMore'] == true,
      nextLastId: pagination['nextLastId']?.toString(),
    );
  }

  Future<void> updateBookingStatus(
    String bookingId,
    String status, {
    double? price,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.bookingStatus(bookingId),
      method: 'PATCH',
      data: {
        'status': status,
        'price': ?price,
      },
    );
  }

  Future<void> rescheduleBooking(String bookingId, DateTime newDate) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.bookingReschedule(bookingId),
      method: 'PATCH',
      data: {
        'newDate': newDate.toUtc().toIso8601String(),
        'updatedBy': 'provider',
      },
    );
  }

  Future<void> acceptAppointment(String bookingId) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.bookingAcceptAppointment(bookingId),
      method: 'PATCH',
      data: {'acceptedBy': 'provider'},
    );
  }

  Future<String> createProviderOrder(ProviderOrderPayload payload) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.providerOrders,
      method: 'POST',
      data: payload.toJson(),
    );
    final body = res.data ?? const <String, dynamic>{};
    return (body['id'] ?? '').toString();
  }

  Future<void> updateProviderOrder(
    String bookingId,
    ProviderOrderPayload payload,
  ) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.providerOrderById(bookingId),
      method: 'PUT',
      data: payload.toJson(),
    );
  }

  Future<void> updateProviderOrderStatus(
    String bookingId,
    String status,
  ) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.providerOrderStatus(bookingId),
      method: 'PATCH',
      data: {'status': status},
    );
  }

  Future<List<HalanOrderItem>> fetchLiveHalanItems({
    String? halanOrderId,
    required String bookingId,
  }) async {
    final path = halanOrderId != null && halanOrderId.isNotEmpty
        ? ApiEndpoints.halanOrderById(halanOrderId)
        : ApiEndpoints.halanTrackById(bookingId);

    try {
      final res = await _dio.request<Map<String, dynamic>>(path);
      final body = res.data ?? const <String, dynamic>{};
      final rawOrder = body['data'] ?? body['order'];
      if (rawOrder is! Map) return const [];
      final rawItems = rawOrder['items'];
      List<dynamic> decoded = const [];
      if (rawItems is List) {
        decoded = rawItems;
      } else if (rawItems is String && rawItems.trim().startsWith('[')) {
        final parsed = jsonDecode(rawItems);
        if (parsed is List) decoded = parsed;
      }
      return decoded
          .whereType<Map>()
          .map((e) => HalanOrderItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<ServiceItemModel>> getProviderServices(String providerId) async {
    final res = await _dio.request<dynamic>(
      ApiEndpoints.servicesByProvider(providerId),
    );
    final raw = res.data;
    final List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['services'] is List) {
      list = raw['services'] as List<dynamic>;
    } else {
      list = const [];
    }
    return list
        .whereType<Map>()
        .map((e) => ServiceItemModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ServiceItemModel> createService(ServiceMutationPayload payload) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.services,
      method: 'POST',
      data: payload.toJson(),
    );
    final body = res.data ?? const <String, dynamic>{};
    return ServiceItemModel(
      id: (body['id'] ?? DateTime.now().millisecondsSinceEpoch).toString(),
      name: payload.name,
      description: payload.description,
      price: payload.price,
      image: payload.image,
      offer: payload.offer,
    );
  }

  Future<ServiceItemModel> updateService(
    String serviceId,
    ServiceMutationPayload payload,
  ) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.serviceById(serviceId),
      method: 'PUT',
      data: payload.toJson(),
    );
    return ServiceItemModel(
      id: serviceId,
      name: payload.name,
      description: payload.description,
      price: payload.price,
      image: payload.image,
      offer: payload.offer,
    );
  }

  Future<void> deleteService(String serviceId) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.serviceById(serviceId),
      method: 'DELETE',
    );
  }

  /// Creates a linked Halan delivery order when provider accepts an app order.
  Future<String?> createHalanOrderForBooking(
    Map<String, dynamic> payload,
  ) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrders,
      method: 'POST',
      data: payload,
    );
    final body = res.data ?? const <String, dynamic>{};
    final data = body['data'];
    if (data is Map && data['id'] != null) {
      return data['id'].toString();
    }
    final order = body['order'];
    if (order is Map && order['id'] != null) {
      return order['id'].toString();
    }
    if (body['id'] != null) return body['id'].toString();
    return null;
  }

  /// Updates the linked Halan delivery order status (`PUT /halan/orders/:id`).
  Future<void> updateHalanOrderStatus(
    String halanOrderId,
    String status,
  ) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderById(halanOrderId),
      method: 'PUT',
      data: {'status': status},
    );
  }

  /// Publishes a ready Halan order to the courier pool (`POST /halan/orders/:id/publish`).
  Future<void> publishHalanOrder(String halanOrderId) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderPublish(halanOrderId),
      method: 'POST',
    );
  }

  /// Links an existing booking to its newly created Halan delivery order.
  Future<void> linkBookingHalanOrder(
    String bookingId,
    String halanOrderId,
  ) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.bookingById(bookingId),
      method: 'PUT',
      data: {'halanOrderId': int.tryParse(halanOrderId) ?? halanOrderId},
    );
  }

  /// Sends a notification to the booking's customer (`POST /notifications`).
  Future<void> sendCustomerNotification({
    required String userId,
    required String message,
    required String type,
    String? relatedId,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.notifications,
      method: 'POST',
      data: {
        'userId': userId,
        'message': message,
        'type': type,
        'relatedId': ?relatedId,
      },
    );
  }
}

final providerDashboardRepositoryProvider =
    Provider<ProviderDashboardRepository>((ref) {
  return ProviderDashboardRepository(ref.watch(dioClientProvider));
});
