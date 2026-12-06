import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../domain/cart_models.dart';

class CartBookingsRepository {
  CartBookingsRepository(this._client);

  final DioClient _client;

  Future<CheckoutResult> checkout({
    String? userId,
    required List<CartItemModel> items,
    required String area,
    required String details,
    required String phone,
    int? userPrizeId,
    required String idempotencyKey,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.bookingsCheckout,
      method: 'POST',
      data: {
        'userId': ?(userId != null && userId.isNotEmpty ? userId : null),
        'items': items.map((e) => e.toCheckoutJson()).toList(),
        'addressInfo': {
          'area': area.trim(),
          'details': details.trim(),
          'phone': phone.trim(),
        },
        'userPrizeId': ?userPrizeId,
      },
      options: Options(
        headers: {'Idempotency-Key': idempotencyKey},
      ),
    );

    final body = response.data;
    if (body is Map) {
      if (body['success'] == false) {
        throw ApiException(
          message:
              body['error']?.toString() ?? 'فشل إتمام الطلب، حاول مرة أخرى',
        );
      }

      final encryptedParent = body['encryptedParentId']?.toString();
      final rawBookingIds = body['bookingIds'];
      final bookingIds = rawBookingIds is List
          ? rawBookingIds.map((e) => e.toString()).toList()
          : const <String>[];

      final orderIds = (encryptedParent != null && encryptedParent.isNotEmpty)
          ? [encryptedParent]
          : bookingIds;

      return CheckoutResult(
        orderIds: orderIds,
        trackingCode: body['trackingCode']?.toString(),
        encryptedParentId: encryptedParent,
      );
    }

    throw const ApiException(message: 'استجابة غير متوقعة من الخادم');
  }

  Future<Map<String, dynamic>> createBooking(
    Map<String, dynamic> payload,
  ) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.bookings,
      method: 'POST',
      data: payload,
    );

    final body = response.data;
    if (body is Map<String, dynamic>) {
      return body;
    }
    if (body is Map) {
      return Map<String, dynamic>.from(body);
    }
    return const {'success': true};
  }

  Future<bool> submitInfoCartBulk({
    required String orderId,
    required List<InfoCartItemModel> items,
    String? providerId,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.halanCustomerAddItemsBulk(orderId),
      method: 'POST',
      data: {
        'items': items.map((e) => e.toJson()).toList(),
        if (providerId != null && providerId.isNotEmpty)
          'providerId': providerId,
      },
    );

    final body = response.data;
    if (body is Map) {
      if (body['success'] == true || body['items'] != null) {
        return true;
      }
      throw ApiException(
        message: body['error']?.toString() ?? 'فشل في إضافة المنتجات للطلب',
      );
    }
    return true;
  }
}

final cartBookingsRepositoryProvider = Provider<CartBookingsRepository>((ref) {
  return CartBookingsRepository(ref.watch(dioClientProvider));
});
