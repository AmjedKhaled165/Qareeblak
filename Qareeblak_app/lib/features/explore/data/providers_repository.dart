import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../domain/discovery_models.dart';

/// Repository for public discovery, provider storefronts, reviews, and extra services.
class ProvidersRepository {
  ProvidersRepository(this._client);

  final DioClient _client;

  Future<ProvidersPageResponse> getProviders({
    String? lastId,
    int limit = 50,
    double? lastRating,
    String? category,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      if (lastId != null && lastId.isNotEmpty) 'lastId': lastId,
      'lastRating': ?lastRating,
      if (category != null && category.isNotEmpty) 'category': category,
    };

    final response = await _client.request<dynamic>(
      ApiEndpoints.providers,
      queryParameters: query,
    );

    final body = response.data;
    if (body is List) {
      final list = body
          .whereType<Map>()
          .map((e) => ProviderModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return ProvidersPageResponse(
        providers: list,
        nextLastId: list.isNotEmpty ? list.last.id : null,
        nextLastRating: list.isNotEmpty ? list.last.rating : null,
        hasMore: list.length >= limit,
      );
    }

    if (body is Map) {
      final map = Map<String, dynamic>.from(body);
      final rawList = map['providers'] ?? map['data'] ?? const <dynamic>[];
      final list = rawList is List
          ? rawList
              .whereType<Map>()
              .map((e) => ProviderModel.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <ProviderModel>[];
      return ProvidersPageResponse(
        providers: list,
        nextLastId: map['nextLastId']?.toString(),
        nextLastRating: map['nextLastRating'] is num
            ? (map['nextLastRating'] as num).toDouble()
            : double.tryParse(map['nextLastRating']?.toString() ?? ''),
        hasMore: map['hasMore'] == true,
      );
    }

    return const ProvidersPageResponse(providers: []);
  }

  Future<List<ProviderSearchResult>> searchProviders({
    required String query,
    String? type,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final response = await _client.request<dynamic>(
      ApiEndpoints.providersSearch,
      queryParameters: {
        'q': trimmed,
        if (type != null && type.trim().isNotEmpty) 'type': type.trim(),
      },
    );

    final body = response.data;
    if (body is List) {
      return body
          .whereType<Map>()
          .map(
            (e) => ProviderSearchResult.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
    }
    return const [];
  }

  Future<ProviderModel> getProviderById(String id) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.providerById(id),
    );
    final body = response.data;
    if (body is Map) {
      final map = Map<String, dynamic>.from(body);
      final providerMap = map['provider'] is Map
          ? Map<String, dynamic>.from(map['provider'] as Map)
          : map;
      return ProviderModel.fromJson(providerMap);
    }
    throw const ApiException(message: 'تعذر تحميل بيانات مقدم الخدمة');
  }

  Future<List<ServiceItemModel>> getServicesByProvider(
    String providerId,
  ) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.servicesByProvider(providerId),
    );
    final body = response.data;
    if (body is List) {
      return body
          .whereType<Map>()
          .map((e) => ServiceItemModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<String> addReview({
    required String providerId,
    required int rating,
    required String comment,
    String? userName,
  }) async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.providerReviews(providerId),
      method: 'POST',
      data: {
        'rating': rating,
        'comment': comment.trim(),
        if (userName != null && userName.trim().isNotEmpty)
          'userName': userName.trim(),
      },
    );
    final body = response.data;
    if (body is Map && body['message'] != null) {
      return body['message'].toString();
    }
    return 'تم إضافة تقييمك بنجاح ✅';
  }

  /// Submits a public extra service order via `POST /delivery/orders`
  /// with fallback to `POST /extra-services` if 404 is returned.
  Future<String> submitExtraServiceOrder(
    ExtraServiceOrderPayload payload,
  ) async {
    final body = payload.toJson();
    try {
      final response = await _client.request<dynamic>(
        ApiEndpoints.deliveryOrdersPublic,
        method: 'POST',
        data: body,
      );
      return _extractExtraOrderMessage(response.data, payload.serviceTitle);
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        final fallbackResponse = await _client.request<dynamic>(
          '/extra-services',
          method: 'POST',
          data: body,
        );
        return _extractExtraOrderMessage(
          fallbackResponse.data,
          payload.serviceTitle,
        );
      }
      rethrow;
    }
  }

  String _extractExtraOrderMessage(dynamic data, String serviceTitle) {
    if (data is Map) {
      if (data['id'] != null || data['success'] == true) {
        return data['message']?.toString() ??
            'تم إرسال طلب $serviceTitle بنجاح! سيتم التواصل معك قريباً 🚀';
      }
      if (data['error'] != null) {
        throw ApiException(message: data['error'].toString());
      }
    }
    return 'تم إرسال طلب $serviceTitle بنجاح! سيتم التواصل معك قريباً 🚀';
  }
}

final providersRepositoryProvider = Provider<ProvidersRepository>((ref) {
  return ProvidersRepository(ref.watch(dioClientProvider));
});
