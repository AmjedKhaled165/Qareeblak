import 'package:dio/dio.dart';

/// Typed API exception carrying localized Arabic user-facing messages.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.errorCode,
    this.isTimeout = false,
    this.isUnauthorized = false,
    this.isForbidden = false,
    this.isRateLimited = false,
  });

  final String message;
  final int? statusCode;
  final String? errorCode;
  final bool isTimeout;
  final bool isUnauthorized;
  final bool isForbidden;
  final bool isRateLimited;

  factory ApiException.fromDioException(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const ApiException(
        message: 'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.',
        isTimeout: true,
      );
    }

    if (error.type == DioExceptionType.connectionError) {
      return const ApiException(
        message: 'تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.',
      );
    }

    final status = error.response?.statusCode;
    final data = error.response?.data;
    String? serverMessage;
    String? serverCode;
    if (data is Map<String, dynamic>) {
      serverMessage = _sanitizeServerMessage(
        (data['error'] ?? data['message'])?.toString(),
      );
      serverCode = (data['code'] ?? data['errorType'])?.toString();
    } else if (data is Map) {
      serverMessage = _sanitizeServerMessage(
        (data['error'] ?? data['message'])?.toString(),
      );
      serverCode = (data['code'] ?? data['errorType'])?.toString();
    }

    if (status == 401) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        isUnauthorized: true,
        message: serverMessage ?? 'انتهت صلاحية الجلسة — يرجى تسجيل الدخول',
      );
    }
    if (status == 403) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        isForbidden: true,
        message: serverMessage ?? 'غير مصرح لك بتنفيذ هذا الإجراء',
      );
    }
    if (status == 404) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        message: serverMessage ?? 'المورد المطلوب غير موجود (404)',
      );
    }
    if (status == 429) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        isRateLimited: true,
        message: serverMessage ??
            'نشاط غير طبيعي أو طلبات متكررة. يرجى الانتظار والمحاولة لاحقاً.',
      );
    }
    if (status == 503) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        message: serverMessage ??
            'الخدمة تواجه ضغطاً كبيراً حالياً، يرجى المحاولة بعد قليل.',
      );
    }
    if (status != null && status >= 500) {
      return ApiException(
        statusCode: status,
        errorCode: serverCode,
        message:
            serverMessage ?? 'خطأ في الخادم ($status) — حاول مرة أخرى لاحقاً',
      );
    }

    return ApiException(
      statusCode: status,
      errorCode: serverCode,
      message: serverMessage ?? 'حدث خطأ غير متوقع في الاتصال بالخادم',
    );
  }

  @override
  String toString() => 'ApiException(statusCode: $statusCode, message: $message)';

  static final RegExp _htmlRegex = RegExp(r'<!DOCTYPE|<html', caseSensitive: false);
  static const Set<String> _genericEnglishHttpErrors = {
    'internal server error',
    'bad gateway',
    'service unavailable',
    'gateway timeout',
    'not found',
    'unauthorized',
    'forbidden',
    'bad request',
  };

  static String? _sanitizeServerMessage(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (_htmlRegex.hasMatch(trimmed)) return null;
    if (_genericEnglishHttpErrors.contains(trimmed.toLowerCase())) return null;
    return trimmed;
  }
}
