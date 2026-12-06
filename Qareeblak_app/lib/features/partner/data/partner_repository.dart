import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../domain/partner_models.dart';

/// Comprehensive repository covering all `/api/halan/*` Partner Owner,
/// Supervisor, Courier, Products & Delivery Orders endpoints.
class PartnerRepository {
  PartnerRepository(this._dio);

  final DioClient _dio;
  HalanOrdersPage? _lastOrdersPagination;

  // ---------------------------------------------------------------------------
  // USERS, TEAM & DAILY SESSIONS
  // ---------------------------------------------------------------------------

  Future<List<HalanUserModel>> getUsers({
    String? role,
    String? supervisorId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUsers,
      queryParameters: {
        'role': ?role,
        'supervisorId': ?supervisorId,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final raw = (body['data'] as List?) ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => HalanUserModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<HalanUserModel?> getUserById(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserById(id),
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanUserModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<HalanUserModel> registerMember({
    required String name,
    required String username,
    String? email,
    String? phone,
    required String password,
    required String role, // 'supervisor' | 'courier'
    String? supervisorId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanRegister,
      method: 'POST',
      data: {
        'name': name.trim(),
        'username': username.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'role': role,
        if (supervisorId != null && supervisorId.trim().isNotEmpty)
          'supervisorId': supervisorId.trim(),
      },
    );
    final rawUser = res.data?['user'] ?? res.data?['data'];
    if (rawUser is Map) {
      return HalanUserModel.fromJson(Map<String, dynamic>.from(rawUser));
    }
    return HalanUserModel(
      id: '',
      name: name,
      username: username,
      email: email,
      phone: phone,
      role: role,
    );
  }

  Future<void> assignCourier({
    required String userId,
    required String supervisorId,
    required String action, // 'add' | 'remove'
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserAssign,
      method: 'POST',
      data: {
        'userId': int.tryParse(userId) ?? userId,
        'supervisorId': int.tryParse(supervisorId) ?? supervisorId,
        'action': action,
      },
    );
  }

  Future<void> updateAvailability(String userId, bool isAvailable) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserAvailability(userId),
      method: 'PATCH',
      data: {'isAvailable': isAvailable},
    );
  }

  Future<void> updateCourierStatus(String userId, String courierStatus) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserCourierStatus(userId),
      method: 'PATCH',
      data: {'courierStatus': courierStatus},
    );
  }

  Future<HalanUserModel?> updateProfile(
    String userId,
    Map<String, dynamic> updates,
  ) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserById(userId),
      method: 'PUT',
      data: updates,
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanUserModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<void> deleteUser(String userId) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserById(userId),
      method: 'DELETE',
    );
  }

  Future<List<CourierSessionModel>> getDailySessions({
    String? courierId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserSessions,
      queryParameters: {
        'courierId': ?courierId,
      },
    );
    final raw = (res.data?['data'] as List?) ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => CourierSessionModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> startDailySession() async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanUserStartSession,
      method: 'POST',
    );
  }

  // ---------------------------------------------------------------------------
  // SHARED PRODUCTS CATALOG
  // ---------------------------------------------------------------------------

  Future<List<HalanProductModel>> getProducts() async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanProducts,
    );
    final raw = (res.data?['data'] as List?) ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => HalanProductModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<HalanProductModel> createProduct(String name) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanProducts,
      method: 'POST',
      data: {'name': name.trim()},
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanProductModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return HalanProductModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.trim(),
    );
  }

  Future<void> deleteProduct(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanProductById(id),
      method: 'DELETE',
    );
  }

  // ---------------------------------------------------------------------------
  // DELIVERY ORDERS & LOGISTICS OPERATIONS (Phase 5A + 5B)
  // ---------------------------------------------------------------------------

  Future<List<HalanOrderModel>> getOrders({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrders,
      queryParameters: {
        'status': ?status,
        'source': ?source,
        'courierId': ?courierId,
        'supervisorId': ?supervisorId,
        if (page != null) 'page': '$page',
        if (limit != null) 'limit': '$limit',
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final raw = (body['data'] as List?) ?? const [];
    final orders = raw
        .whereType<Map>()
        .map((e) => HalanOrderModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final pagination = body['pagination'] is Map
        ? Map<String, dynamic>.from(body['pagination'] as Map)
        : body;
    final total = _parsePaginationInt(
      pagination['total'] ?? body['total'] ?? orders.length,
      orders.length,
    );
    final currentPage = _parsePaginationInt(
      pagination['page'] ?? body['page'] ?? page ?? 1,
      page ?? 1,
    );
    final pageLimit = _parsePaginationInt(
      pagination['limit'] ?? body['limit'] ?? limit ?? 50,
      limit ?? 50,
    );
    final totalPages = _parsePaginationInt(
      pagination['totalPages'] ??
          body['totalPages'] ??
          (pageLimit > 0 ? ((total + pageLimit - 1) ~/ pageLimit) : 1),
      1,
    );
    _lastOrdersPagination = HalanOrdersPage(
      orders: orders,
      total: total,
      page: currentPage,
      limit: pageLimit,
      totalPages: totalPages < 1 ? 1 : totalPages,
    );
    return orders;
  }

  Future<HalanOrdersPage> getOrdersPage({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    _lastOrdersPagination = null;
    final orders = await getOrders(
      status: status,
      source: source,
      courierId: courierId,
      supervisorId: supervisorId,
      page: page,
      limit: limit,
    );
    final cached = _lastOrdersPagination;
    if (cached != null) return cached;
    return HalanOrdersPage(
      orders: orders,
      total: orders.length,
      page: page ?? 1,
      limit: limit ?? 50,
      totalPages: 1,
    );
  }

  static int _parsePaginationInt(dynamic value, int fallback) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  Future<HalanOrderModel?> getOrderById(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderById(id),
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<CreateHalanOrderResult> createOrder(
    Map<String, dynamic> payload,
  ) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrders,
      method: 'POST',
      data: payload,
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawData = body['data'];

    if (rawData is Map) {
      final dataMap = Map<String, dynamic>.from(rawData);
      final isSplit =
          dataMap['splitMode'] == true || body['splitMode'] == true;
      final rawBookings =
          dataMap['bookingIds'] ?? body['bookingIds'] ?? const [];
      final bookingIds = rawBookings is List
          ? rawBookings.map((e) => e.toString()).toList()
          : const <String>[];
      final orderMap = dataMap['order'] is Map
          ? Map<String, dynamic>.from(dataMap['order'] as Map)
          : dataMap;
      return CreateHalanOrderResult(
        order: orderMap['id'] != null ? HalanOrderModel.fromJson(orderMap) : null,
        splitMode: isSplit,
        bookingIds: bookingIds,
        message: body['message']?.toString(),
      );
    }

    return CreateHalanOrderResult(
      splitMode: body['splitMode'] == true,
      message: body['message']?.toString(),
    );
  }

  Future<HalanOrderModel?> updateOrder(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderById(id),
      method: 'PUT',
      data: payload,
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<HalanOrderModel?> updateOrderMeta(
    String id, {
    String? supervisorId,
    String? source,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderMeta(id),
      method: 'PATCH',
      data: {
        if (supervisorId != null)
          'supervisor_id': supervisorId.isEmpty ? null : supervisorId,
        'source': ?source,
      },
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<void> updateOrderStatus(
    String id, {
    required String status,
    String? notes,
    double? latitude,
    double? longitude,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderStatus(id),
      method: 'PATCH',
      data: {
        'status': status,
        'notes': ?notes,
        'latitude': ?latitude,
        'longitude': ?longitude,
      },
    );
  }

  Future<HalanOrderModel?> assignOrderCourier(
    String id, {
    required String courierId,
    String? notes,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderAssignCourier(id),
      method: 'PATCH',
      data: {
        'courierId': courierId,
        'notes': ?notes,
      },
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<void> autoAssignOrder(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderAutoAssign(id),
      method: 'POST',
    );
  }

  Future<HalanOrderModel?> publishOrder(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderPublish(id),
      method: 'POST',
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<HalanOrderModel?> updateCourierPricing(
    String id, {
    required double deliveryFee,
    String? notes,
    List<HalanOrderItemModel>? items,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderCourierPricing(id),
      method: 'PATCH',
      data: {
        'deliveryFee': deliveryFee,
        'notes': ?notes,
        if (items != null) 'items': items.map((i) => i.toJson()).toList(),
      },
    );
    final raw = res.data?['data'];
    if (raw is Map) {
      return HalanOrderModel.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<void> deleteOrder(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanOrderById(id),
      method: 'DELETE',
    );
  }

  Future<List<HalanOrderModel>> getCourierHistory({
    String period = 'today',
    String? courierId,
    String? customDate,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.halanCourierHistory,
      queryParameters: {
        'period': period,
        'courierId': ?courierId,
        'customDate': ?customDate,
      },
    );
    final raw = res.data?['data'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => HalanOrderModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    if (raw is Map) {
      final list = raw['orders'] ?? raw['data'];
      if (list is List) {
        return list
            .whereType<Map>()
            .map((e) => HalanOrderModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    }
    return const <HalanOrderModel>[];
  }
}

final partnerRepositoryProvider = Provider<PartnerRepository>((ref) {
  return PartnerRepository(ref.watch(dioClientProvider));
});
