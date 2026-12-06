import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../domain/wheel_models.dart';

class WheelRepository {
  WheelRepository(this._client);

  final DioClient _client;

  Future<List<WheelPrizeModel>> getPrizes() async {
    final response = await _client.request<dynamic>(ApiEndpoints.wheelPrizes);
    final body = response.data;
    final list = body is List
        ? body
        : (body is Map ? (body['prizes'] ?? body['data']) : null);
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => WheelPrizeModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<List<WheelPrizeModel>> getMyPrizes() async {
    final response = await _client.request<dynamic>(ApiEndpoints.wheelMyPrizes);
    final body = response.data;
    final list = body is List
        ? body
        : (body is Map ? (body['prizes'] ?? body['data']) : null);
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => WheelPrizeModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<WheelPrizeModel> spin() async {
    final response = await _client.request<dynamic>(
      ApiEndpoints.wheelSpin,
      method: 'POST',
      data: const <String, dynamic>{},
    );
    final body = response.data;
    if (body is Map) {
      final rawPrize = body['prize'];
      if (rawPrize is Map) {
        return WheelPrizeModel.fromJson(Map<String, dynamic>.from(rawPrize));
      }
      if (body['error'] != null) {
        throw ApiException(message: body['error'].toString());
      }
    }
    throw const ApiException(message: 'تعذر قراءة نتيجة العجلة');
  }
}

final wheelRepositoryProvider = Provider<WheelRepository>((ref) {
  return WheelRepository(ref.watch(dioClientProvider));
});
