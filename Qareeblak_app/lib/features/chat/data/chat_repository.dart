import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';
import '../domain/chat_models.dart';

/// Resolves an explicit image MIME type matching `server/config/multer.js`.
@visibleForTesting
DioMediaType resolveChatImageMediaType(String fileName) {
  final lower = fileName.trim().toLowerCase();
  if (lower.endsWith('.png')) return DioMediaType('image', 'png');
  if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
  if (lower.endsWith('.avif')) return DioMediaType('image', 'avif');
  return DioMediaType('image', 'jpeg');
}

/// Repository covering `/api/chat/*` REST endpoints for both Customer and Provider.
class ChatRepository {
  ChatRepository(this._dio);

  final DioClient _dio;

  Future<StartConsultationResult> startConsultation(String providerId) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatStart,
      method: 'POST',
      data: {'providerId': providerId},
    );
    final body = res.data ?? const <String, dynamic>{};
    final consultationId = (body['consultationId'] ?? '').toString();
    if (consultationId.isEmpty) {
      throw Exception('تعذر إنشاء معرف المحادثة');
    }
    return StartConsultationResult(
      consultationId: consultationId,
      isExisting: body['isExisting'] == true,
    );
  }

  Future<ChatMessagesPage> getMessages(
    String consultationId, {
    int limit = 50,
    int? lastId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatMessages(consultationId),
      queryParameters: {
        'limit': limit,
        'lastId': ?lastId,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawMsgs = (body['messages'] as List?) ?? const [];
    final messages = rawMsgs
        .whereType<Map>()
        .map(
          (e) => ChatMessageModel.fromJson(
            Map<String, dynamic>.from(e),
            fallbackConsultationId: consultationId,
          ),
        )
        .toList();

    final rawConsult = body['consultation'];
    final consultation = rawConsult is Map
        ? ConsultationModel.fromJson(Map<String, dynamic>.from(rawConsult))
        : null;

    final rawNext = body['nextLastId'];
    final nextLastId =
        rawNext is int ? rawNext : int.tryParse('${rawNext ?? ''}');

    return ChatMessagesPage(
      messages: messages,
      consultation: consultation,
      nextLastId: nextLastId,
      hasMore: body['hasMore'] == true,
    );
  }

  Future<List<ConsultationModel>> getProviderConsultations(
    String providerId, {
    String? status,
    int limit = 20,
    int? lastId,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatDashboard(providerId),
      queryParameters: {
        'limit': limit,
        'status': ?status,
        'lastId': ?lastId,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawList = (body['consultations'] as List?) ?? const [];
    return rawList
        .whereType<Map>()
        .map((e) => ConsultationModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ChatMessageModel> sendMessage({
    required String consultationId,
    required String senderType,
    required String message,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatSendMessage(consultationId),
      method: 'POST',
      data: {
        'senderType': senderType,
        'message': message,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawMsg = body['message'];
    if (rawMsg is Map) {
      return ChatMessageModel.fromJson(
        Map<String, dynamic>.from(rawMsg),
        fallbackConsultationId: consultationId,
      );
    }
    return ChatMessageModel(
      id: DateTime.now().millisecondsSinceEpoch,
      consultationId: consultationId,
      senderType: senderType,
      message: message,
      createdAt: DateTime.now(),
    );
  }

  Future<ChatMessageModel> uploadImage({
    required String consultationId,
    required String senderType,
    required String filePath,
    String? fileName,
  }) async {
    final resolvedName =
        (fileName != null && fileName.trim().isNotEmpty) ? fileName.trim() : 'chat_image.jpg';
    final formData = FormData.fromMap({
      'senderType': senderType,
      'image': await MultipartFile.fromFile(
        filePath,
        filename: resolvedName,
        contentType: resolveChatImageMediaType(resolvedName),
      ),
    });

    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatUpload(consultationId),
      method: 'POST',
      data: formData,
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawMsg = body['message'];
    if (rawMsg is Map) {
      return ChatMessageModel.fromJson(
        Map<String, dynamic>.from(rawMsg),
        fallbackConsultationId: consultationId,
      );
    }
    throw Exception(body['error']?.toString() ?? 'فشل رفع الصورة');
  }

  Future<int> markAsRead(String consultationId) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatRead(consultationId),
      method: 'PUT',
    );
    final body = res.data ?? const <String, dynamic>{};
    return (body['markedCount'] as num?)?.toInt() ?? 0;
  }

  Future<ChatMessageModel> sendQuote({
    required String consultationId,
    required List<QuoteItemModel> items,
    String? appointmentDate,
    String? appointmentTime,
    String? appointmentType,
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatQuote(consultationId),
      method: 'POST',
      data: {
        'items': items
            .map((item) => {'name': item.name, 'price': item.price})
            .toList(),
        'appointmentDate': ?appointmentDate,
        'appointmentTime': ?appointmentTime,
        'appointmentType': ?appointmentType,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final rawMsg = body['message'];
    if (rawMsg is Map) {
      return ChatMessageModel.fromJson(
        Map<String, dynamic>.from(rawMsg),
        fallbackConsultationId: consultationId,
      );
    }
    throw Exception(body['error']?.toString() ?? 'فشل إرسال عرض السعر');
  }

  Future<AcceptQuoteResult> acceptQuote({
    required String consultationId,
    required int messageId,
    String addressArea = '',
    String addressDetails = '',
    String phone = '',
  }) async {
    final res = await _dio.request<Map<String, dynamic>>(
      ApiEndpoints.chatAcceptQuote(consultationId),
      method: 'POST',
      data: {
        'messageId': messageId,
        'addressArea': addressArea,
        'addressDetails': addressDetails,
        'phone': phone,
      },
    );
    final body = res.data ?? const <String, dynamic>{};
    final booking = body['booking'];
    final bookingId = booking is Map ? booking['id']?.toString() : null;
    final rawSys = body['sysMsg'];
    final sysMsg = rawSys is Map
        ? ChatMessageModel.fromJson(
            Map<String, dynamic>.from(rawSys),
            fallbackConsultationId: consultationId,
          )
        : null;

    return AcceptQuoteResult(
      bookingId: bookingId,
      message: (body['message'] ?? 'تم إنشاء الطلب بنجاح').toString(),
      systemMessage: sysMsg,
    );
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(dioClientProvider));
});
