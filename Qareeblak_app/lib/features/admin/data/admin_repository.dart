import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/admin_models.dart';

/// Result returned by [AdminRepository.verifyAdminLogin].
class AdminLoginCheckResult {
  const AdminLoginCheckResult({
    required this.ok,
    this.token,
    this.user,
    this.errorMessage,
  });

  final bool ok;
  final String? token;
  final Map<String, dynamic>? user;
  final String? errorMessage;
}

/// Comprehensive repository for all Super Admin, Join Requests, Finance,
/// Audit Log, Wheel Admin, Catalog, and WhatsApp endpoints (Phase 6A + 6B).
class AdminRepository {
  AdminRepository(this._dio, [this._storage]);

  final DioClient _dio;
  final SecureStorageService? _storage;

  // ---------------------------------------------------------------------------
  // SECURITY GATE & SESSION VERIFICATION
  // ---------------------------------------------------------------------------

  Future<AdminLoginCheckResult> verifyAdminLogin({
    required String identifier,
    required String password,
  }) async {
    try {
      final res = await _dio.request<Map<String, dynamic>>(
        ApiEndpoints.login,
        method: 'POST',
        data: {
          'email': identifier.trim(),
          'identifier': identifier.trim(),
          'password': password,
        },
      );
      final body = res.data ?? const <String, dynamic>{};
      final userMap = AuthRepository.unwrapUserPayload(body);

      final refreshToken = (body['refreshToken'] ??
              (body['data'] is Map ? (body['data'] as Map)['refreshToken'] : null))
          ?.toString();
      if (_storage != null && refreshToken != null && refreshToken.isNotEmpty) {
        await _storage.saveRefreshToken(refreshToken);
      }

      var token = (body['accessToken'] ??
              body['token'] ??
              (body['data'] is Map
                  ? ((body['data'] as Map)['accessToken'] ??
                      (body['data'] as Map)['token'])
                  : null))
          ?.toString();
      if ((token == null || token.isEmpty) && _storage != null) {
        token = await _storage.getQareeblakToken();
      }

      if (userMap == null) {
        return AdminLoginCheckResult(
          ok: false,
          errorMessage: body['error']?.toString() ?? 'بيانات الدخول غير صحيحة.',
        );
      }

      final rawType = (userMap['user_type'] ?? userMap['type'] ?? '')
          .toString()
          .trim()
          .toLowerCase();

      if (rawType != 'admin' &&
          rawType != 'owner' &&
          rawType != 'partner_owner') {
        return const AdminLoginCheckResult(
          ok: false,
          errorMessage: 'الحساب لا يملك صلاحيات مسؤول النظام.',
        );
      }

      return AdminLoginCheckResult(
        ok: true,
        token: token,
        user: userMap,
      );
    } on ApiException catch (e) {
      return AdminLoginCheckResult(ok: false, errorMessage: e.message);
    } catch (_) {
      return const AdminLoginCheckResult(
        ok: false,
        errorMessage: 'فشل الاتصال بخادم الأمان.',
      );
    }
  }

  Future<bool> verifyCurrentAdminSession() async {
    try {
      final res = await _dio.request<Map<String, dynamic>>(ApiEndpoints.me);
      final userMap = AuthRepository.unwrapUserPayload(res.data);
      if (userMap == null) return false;
      final role = (userMap['user_type'] ?? userMap['type'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      return role == 'admin' || role == 'owner' || role == 'partner_owner';
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // OVERVIEW STATS & JOIN REQUESTS
  // ---------------------------------------------------------------------------

  Future<AdminStatsModel> getStats() async {
    final res = await _dio.request<Map<String, dynamic>>(ApiEndpoints.adminStats);
    return AdminStatsModel.fromJson(res.data ?? const <String, dynamic>{});
  }

  Future<List<ProviderJoinRequestModel>> getJoinRequests() async {
    final res = await _dio.request<dynamic>(ApiEndpoints.requests);
    final body = res.data;
    final rawList = body is List
        ? body
        : (body is Map ? (body['requests'] ?? body['data'] ?? const []) : const []);
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map>()
        .map((e) => ProviderJoinRequestModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> approveJoinRequest(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.approveRequest(id),
      method: 'POST',
    );
  }

  Future<void> rejectJoinRequest(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.rejectRequest(id),
      method: 'POST',
    );
  }

  Future<void> deleteProvider(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.providerById(id),
      method: 'DELETE',
    );
  }

  // ---------------------------------------------------------------------------
  // ORDERS OPERATIONS CENTER (GOD MODE)
  // ---------------------------------------------------------------------------

  Future<AdminOrdersPage> getOrders({
    int? page,
    String? lastId,
    int limit = 25,
    String? status,
    String? type,
    String? search,
    String? dateFrom,
    String? dateTo,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminOrders,
      queryParameters: {
        'limit': limit,
        'page': ?page,
        if (lastId != null && lastId.isNotEmpty) 'lastId': lastId,
        if (status != null && status.isNotEmpty) 'status': status,
        if (type != null && type.isNotEmpty) 'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (dateFrom != null && dateFrom.isNotEmpty) 'dateFrom': dateFrom,
        if (dateTo != null && dateTo.isNotEmpty) 'dateTo': dateTo,
      },
    );

    final body = res.data ?? const <String, dynamic>{};
    final rawOrders = body['orders'] ?? body['data'] ?? const [];
    final list = rawOrders is List
        ? rawOrders
            .whereType<Map>()
            .map((e) => AdminOrderModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AdminOrderModel>[];

    final pagination = body['pagination'] is Map
        ? Map<String, dynamic>.from(body['pagination'] as Map)
        : const <String, dynamic>{};

    return AdminOrdersPage(
      orders: list,
      nextLastId: pagination['nextLastId']?.toString(),
      hasMore: pagination['hasMore'] == true,
      limit: limit,
    );
  }

  Future<AdminOrderModel> getOrderById(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminOrderById(id),
    );
    final body = res.data ?? const <String, dynamic>{};
    final raw = body['order'] is Map
        ? Map<String, dynamic>.from(body['order'] as Map)
        : body;
    return AdminOrderModel.fromJson(raw);
  }

  Future<void> forceEditOrder(
    String id, {
    double? price,
    double? deliveryFee,
    String? notes,
    List<AdminOrderItemModel>? items,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminOrderForceEdit(id),
      method: 'PATCH',
      data: {
        'price': ?price,
        'delivery_fee': ?deliveryFee,
        'notes': ?notes,
        if (items != null) 'items': items.map((e) => e.toJson()).toList(),
      },
    );
  }

  Future<void> reassignOrder(
    String id, {
    String? courierId,
    String? providerId,
  }) async {
    final parsedCourier =
        courierId != null && courierId.trim().isNotEmpty
            ? (int.tryParse(courierId.trim()) ?? courierId.trim())
            : null;
    final parsedProvider =
        providerId != null && providerId.trim().isNotEmpty
            ? (int.tryParse(providerId.trim()) ?? providerId.trim())
            : null;

    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminOrderReassign(id),
      method: 'PATCH',
      data: {
        'courier_id': ?parsedCourier,
        'provider_id': ?parsedProvider,
      },
    );
  }

  Future<void> forceOrderStatus(
    String id, {
    required String status,
    required String reason,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminOrderForceStatus(id),
      method: 'PATCH',
      data: {
        'status': status,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  /// Gracefully handles unmounted `DELETE /admin/orders/:id` (404 / 405).
  Future<AdminEndpointResult> deleteOrder(
    String id, {
    bool hard = false,
  }) async {
    try {
      await _dio.request<Map<String, dynamic>>(
        ApiEndpoints.adminOrderById(id),
        method: 'DELETE',
        data: {'hard': hard},
      );
      return const AdminEndpointResult(
        success: true,
        message: 'تم حذف الطلب بنجاح',
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        return const AdminEndpointResult(
          success: false,
          isUnsupportedEndpoint: true,
          message:
              'حذف الطلبات غير متاح حالياً على الخادم. يمكنك تغيير الحالة إجبارياً إلى "ملغي".',
        );
      }
      rethrow;
    }
  }

  Future<List<AvailableCourierModel>> getAvailableCouriers() async {
    final res = await _dio.request<dynamic>(ApiEndpoints.adminCouriersAvailable);
    final body = res.data;
    final rawList = body is List
        ? body
        : (body is Map ? (body['couriers'] ?? body['data'] ?? const []) : const []);
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map>()
        .map((e) => AvailableCourierModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // CRM & USER MANAGEMENT
  // ---------------------------------------------------------------------------

  Future<AdminUsersPage> getUsers({
    int page = 1,
    int limit = 25,
    String? type,
    String? search,
    bool? banned,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminUsers,
      queryParameters: {
        'page': page,
        'limit': limit,
        if (type != null && type.isNotEmpty) 'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (banned != null) 'banned': '$banned',
      },
    );

    final body = res.data ?? const <String, dynamic>{};
    final rawUsers = body['users'] ?? body['data'] ?? const [];
    final list = rawUsers is List
        ? rawUsers
            .whereType<Map>()
            .map((e) => AdminUserModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AdminUserModel>[];
    final p = body['pagination'] is Map
        ? Map<String, dynamic>.from(body['pagination'] as Map)
        : const <String, dynamic>{};

    return AdminUsersPage(
      users: list,
      page: (p['page'] as num?)?.toInt() ?? page,
      limit: (p['limit'] as num?)?.toInt() ?? limit,
      total: (p['total'] as num?)?.toInt() ?? list.length,
      totalPages: ((p['totalPages'] as num?)?.toInt() ?? 1).clamp(1, 9999),
    );
  }

  Future<AdminUserModel> getUserById(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminUserById(id),
    );
    final body = res.data ?? const <String, dynamic>{};
    final raw = body['user'] is Map
        ? Map<String, dynamic>.from(body['user'] as Map)
        : body;
    return AdminUserModel.fromJson(raw);
  }

  Future<void> banUser(
    String id, {
    required bool isBanned,
    String? reason,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminUserBan(id),
      method: 'PATCH',
      data: {
        'isBanned': isBanned,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  Future<void> editUser(
    String id, {
    String? name,
    String? phone,
    String? email,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminUserEdit(id),
      method: 'PATCH',
      data: {
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );
  }

  Future<void> resetUserPassword(
    String id, {
    required String newPassword,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminUserResetPassword(id),
      method: 'POST',
      data: {'newPassword': newPassword},
    );
  }

  // ---------------------------------------------------------------------------
  // PHASE 6B ENDPOINTS (FINANCE, AUDIT LOG, WHEEL ADMIN, CATALOG, WHATSAPP)
  // ---------------------------------------------------------------------------

  Future<AdminFinanceSummaryModel> getFinanceSummary() async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminFinanceSummary,
    );
    return AdminFinanceSummaryModel.fromJson(
      res.data ?? const <String, dynamic>{},
    );
  }

  Future<Map<String, dynamic>> getProviderFinanceReport(String id) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminFinanceProvider(id),
    );
    final data = res.data?['data'];
    return data is Map
        ? Map<String, dynamic>.from(data)
        : (res.data ?? const <String, dynamic>{});
  }

  Future<List<ProviderPerformanceModel>> getProvidersPerformance({
    int limit = 50,
    String? lastId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminProvidersPerformance,
      queryParameters: {
        'limit': limit,
        if (lastId != null && lastId.isNotEmpty) 'lastId': lastId,
      },
    );
    final raw = res.data?['data'] ?? const [];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (e) => ProviderPerformanceModel.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList();
  }

  Future<List<AdminOrderModel>> getProviderPerformanceOrders(
    String id, {
    int limit = 50,
    String? lastId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminProviderPerformanceOrders(id),
      queryParameters: {
        'limit': limit,
        if (lastId != null && lastId.isNotEmpty) 'lastId': lastId,
      },
    );
    final raw = res.data?['orders'] ?? const [];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminOrderModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<AdminPayoutModel>> getPayouts({int limit = 50}) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminFinancePayouts,
      queryParameters: {'limit': limit},
    );
    final raw = res.data?['data'] ?? const [];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminPayoutModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> createPayout({
    required String providerId,
    required double amount,
    String method = 'cash',
    String? reference,
  }) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminFinancePayouts,
      method: 'POST',
      data: {
        'providerId': int.tryParse(providerId) ?? providerId,
        'amount': amount,
        'method': method,
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
      },
    );
  }

  Future<List<AdminAuditLogModel>> getAuditLogs({
    int page = 1,
    int limit = 30,
    String? action,
    String? userId,
    String? dateFrom,
  }) async {
    final pageRes = await getAuditLogsPage(
      page: page,
      limit: limit,
      action: action,
      userId: userId,
      dateFrom: dateFrom,
    );
    return pageRes.logs;
  }

  Future<AdminAuditLogsPage> getAuditLogsPage({
    int page = 1,
    int limit = 30,
    String? action,
    String? userId,
    String? dateFrom,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.adminAuditLogs,
      queryParameters: {
        'page': page,
        'limit': limit,
        if (action != null && action.isNotEmpty) 'action': action,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
        if (dateFrom != null && dateFrom.isNotEmpty) 'dateFrom': dateFrom,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final raw = body['logs'] ?? const [];
    final list = raw is List
        ? raw
            .whereType<Map>()
            .map(
              (e) => AdminAuditLogModel.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList()
        : const <AdminAuditLogModel>[];
    final p = body['pagination'] is Map
        ? Map<String, dynamic>.from(body['pagination'] as Map)
        : const <String, dynamic>{};
    return AdminAuditLogsPage(
      logs: list,
      page: (p['page'] as num?)?.toInt() ?? page,
      total: (p['total'] as num?)?.toInt() ?? list.length,
      totalPages: ((p['totalPages'] as num?)?.toInt() ?? 1).clamp(1, 9999),
    );
  }

  Future<List<AdminWheelPrizeModel>> getWheelPrizes() async {
    final rawList = await getWheelAdminPrizes();
    return rawList.map(AdminWheelPrizeModel.fromJson).toList();
  }

  Future<List<Map<String, dynamic>>> getWheelAdminPrizes() async {
    final res = await _dio.request<dynamic>(ApiEndpoints.wheelAdminPrizes);
    final body = res.data;
    final list = body is List
        ? body
        : (body is Map ? (body['prizes'] ?? body['data'] ?? const []) : const []);
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> createWheelPrize(Map<String, dynamic> payload) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.wheelAdminPrizes,
      method: 'POST',
      data: payload,
    );
  }

  Future<void> updateWheelPrize(String id, Map<String, dynamic> payload) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.wheelAdminPrizeById(id),
      method: 'PUT',
      data: payload,
    );
  }

  Future<void> deleteWheelPrize(String id) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.wheelAdminPrizeById(id),
      method: 'DELETE',
    );
  }

  Future<WhatsAppStatusModel> getWhatsAppStatus() async {
    try {
      final res = await _dio.request<Map<String, dynamic>>(
        ApiEndpoints.whatsappStatus,
      );
      return WhatsAppStatusModel.fromJson(
        res.data ?? const <String, dynamic>{},
      );
    } on ApiException catch (e) {
      return WhatsAppStatusModel(
        connected: false,
        state: 'unavailable',
        message: e.message,
      );
    }
  }

  Future<void> sendWhatsAppInvoice(String orderId) async {
    await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappSendInvoice(orderId),
      method: 'POST',
    );
  }

  Future<Map<String, dynamic>> sendWhatsAppText({
    required String phone,
    required String text,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappSendText,
      method: 'POST',
      data: {'phone': phone.trim(), 'text': text.trim()},
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> sendWhatsAppMedia({
    required String phone,
    required String mediatype,
    required String media,
    String? caption,
    String? fileName,
    String? mimetype,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappSendMedia,
      method: 'POST',
      data: {
        'phone': phone.trim(),
        'mediatype': mediatype.trim(),
        'media': media.trim(),
        if (caption != null && caption.trim().isNotEmpty)
          'caption': caption.trim(),
        if (fileName != null && fileName.trim().isNotEmpty)
          'fileName': fileName.trim(),
        if (mimetype != null && mimetype.trim().isNotEmpty)
          'mimetype': mimetype.trim(),
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> sendWhatsAppAudio({
    required String phone,
    required String audio,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappSendAudio,
      method: 'POST',
      data: {'phone': phone.trim(), 'audio': audio.trim()},
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> sendWhatsAppLocation({
    required String phone,
    required double latitude,
    required double longitude,
    String? name,
    String? address,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappSendLocation,
      method: 'POST',
      data: {
        'phone': phone.trim(),
        'latitude': latitude,
        'longitude': longitude,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        if (address != null && address.trim().isNotEmpty)
          'address': address.trim(),
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> fetchWhatsAppMedia({
    required Map<String, dynamic> messageKey,
    bool convertToMp4 = false,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.whatsappFetchMedia,
      method: 'POST',
      data: {'messageKey': messageKey, 'convertToMp4': convertToMp4},
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getCatalogCategories() async {
    try {
      final res = await _dio.request<dynamic>(ApiEndpoints.adminCatalogCategories);
      final body = res.data;
      final list = body is List
          ? body
          : (body is Map ? (body['categories'] ?? body['data'] ?? const []) : const []);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) return const [];
      rethrow;
    }
  }

  /// Gracefully returns `(zones, isUnsupportedEndpoint)` when `/admin/zones` is unmounted.
  Future<({List<AdminZoneModel> zones, bool isUnsupported})> getZones() async {
    try {
      final res = await _dio.request<dynamic>(ApiEndpoints.adminZones);
      final body = res.data;
      final list = body is List
          ? body
          : (body is Map ? (body['zones'] ?? body['data'] ?? const []) : const []);
      if (list is! List) return (zones: const <AdminZoneModel>[], isUnsupported: false);
      return (
        zones: list
            .whereType<Map>()
            .map((e) => AdminZoneModel.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        isUnsupported: false,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        return (zones: const <AdminZoneModel>[], isUnsupported: true);
      }
      rethrow;
    }
  }

  /// Gracefully handles unmounted `GET /admin/complaints` (`404`/`405`).
  Future<({List<AdminComplaintModel> complaints, bool isUnsupported})>
      getComplaints() async {
    try {
      final res = await _dio.request<dynamic>(ApiEndpoints.adminComplaints);
      final body = res.data;
      final list = body is List
          ? body
          : (body is Map
              ? (body['complaints'] ?? body['data'] ?? const [])
              : const []);
      if (list is! List) {
        return (
          complaints: const <AdminComplaintModel>[],
          isUnsupported: false,
        );
      }
      return (
        complaints: list
            .whereType<Map>()
            .map((e) => AdminComplaintModel.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        isUnsupported: false,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        return (complaints: const <AdminComplaintModel>[], isUnsupported: true);
      }
      rethrow;
    }
  }

  Future<AdminEndpointResult> resolveComplaint(
    String id, {
    String status = 'resolved',
  }) async {
    try {
      await _dio.request<Map<String, dynamic>>(
        ApiEndpoints.adminComplaintById(id),
        method: 'PATCH',
        data: {'status': status},
      );
      return const AdminEndpointResult(
        success: true,
        message: 'تم تحديث حالة الشكوى',
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        return const AdminEndpointResult(
          success: false,
          isUnsupportedEndpoint: true,
          message: 'خدمة تحديث الشكاوى غير مفعلة حالياً على الخادم.',
        );
      }
      rethrow;
    }
  }

  Future<ServerHealthResult> checkServerHealth() async {
    final watch = Stopwatch()..start();
    try {
      await _dio.request<dynamic>(ApiEndpoints.health);
      watch.stop();
      return ServerHealthResult(
        ok: true,
        message: 'الخادم يعمل بشكل طبيعي',
        latencyMs: watch.elapsedMilliseconds,
      );
    } catch (e) {
      watch.stop();
      return ServerHealthResult(
        ok: false,
        message: formatArabicActionError('تعذر الوصول للخادم', e),
      );
    }
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(
    ref.watch(dioClientProvider),
    ref.watch(secureStorageProvider),
  );
});
