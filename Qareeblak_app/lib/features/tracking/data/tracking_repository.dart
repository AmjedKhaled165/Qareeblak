import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../domain/tracking_models.dart';

class TrackingRepository {
  TrackingRepository(this._client);

  final DioClient _client;

  Future<TrackedOrderModel> trackByCode(String code) async {
    final cleanCode = code.trim().toUpperCase();
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanTrackByCode(cleanCode),
    );
    final body = response.data;
    if (body is Map && body['success'] == true && body['order'] is Map) {
      return TrackedOrderModel.fromJson(
        Map<String, dynamic>.from(body['order'] as Map),
      );
    }
    throw const ApiException(message: 'لم يتم العثور على طلب بهذا الكود');
  }

  Future<List<TrackedOrderModel>> getCustomerOrders({
    String? userId,
    String? phone,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanCustomerOrders,
      method: 'POST',
      data: {
        if (userId != null && userId.isNotEmpty) 'userId': userId,
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
    );
    final body = response.data;
    if (body is Map && body['orders'] is List) {
      return (body['orders'] as List)
          .whereType<Map>()
          .map((e) => TrackedOrderModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<TrackedOrderModel> getOrderDetail(String id) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanTrackById(id),
    );
    final body = response.data;
    if (body is Map && body['success'] == true && body['order'] is Map) {
      return TrackedOrderModel.fromJson(
        Map<String, dynamic>.from(body['order'] as Map),
      );
    }
    if (body is Map && body['error'] != null) {
      throw ApiException(message: body['error'].toString());
    }
    throw const ApiException(message: 'الطلب غير موجود');
  }

  Future<String> customerCancelOrder(
    String id, {
    String reason = 'Customer requested cancellation from tracking screen',
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanCustomerCancel(id),
      method: 'POST',
      data: {'reason': reason},
    );
    final body = response.data;
    if (body is Map) {
      if (body['success'] == true) {
        return body['message']?.toString() ?? 'تم إلغاء الطلب بنجاح';
      }
      throw ApiException(
        message: body['error']?.toString() ?? 'فشل في إلغاء الطلب',
      );
    }
    return 'تم إلغاء الطلب بنجاح';
  }

  Future<String> customerRemoveItem(
    String id, {
    required int itemIndex,
    String? bookingId,
    int? quantityToRemove,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanCustomerRemoveItem(id),
      method: 'POST',
      data: {
        'itemIndex': itemIndex,
        if (bookingId != null && bookingId.isNotEmpty) 'bookingId': bookingId,
        'quantityToRemove': ?quantityToRemove,
      },
    );
    final body = response.data;
    if (body is Map) {
      if (body['success'] == true) {
        return 'تم تعديل الطلب بنجاح';
      }
      throw ApiException(
        message: body['error']?.toString() ?? 'فشل في حذف المنتج',
      );
    }
    return 'تم تعديل الطلب بنجاح';
  }

  Future<String> rescheduleBooking(
    String id, {
    required DateTime newDate,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.bookingReschedule(id),
      method: 'PATCH',
      data: {
        'newDate': newDate.toUtc().toIso8601String(),
        'updatedBy': 'customer',
      },
    );
    final body = response.data;
    if (body is Map && body['message'] != null) {
      return body['message'].toString();
    }
    return 'تم تحديث موعد الصيانة بنجاح';
  }

  Future<String> acceptAppointment(String id) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.bookingAcceptAppointment(id),
      method: 'PATCH',
      data: const {'acceptedBy': 'customer'},
    );
    final body = response.data;
    if (body is Map && body['message'] != null) {
      return body['message'].toString();
    }
    return 'تم تأكيد الموعد بنجاح';
  }
}

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) {
  return TrackingRepository(ref.watch(dioClientProvider));
});
