import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_exceptions.dart';

final RegExp _arabicCharsRegex = RegExp(r'[\u0600-\u06FF]');
final RegExp _technicalLeakRegex = RegExp(
  r'(DioException|ApiException\(|SocketException|HttpException|FormatException|TypeError|RangeError|StateError|NoSuchMethodError|Instance of|<!DOCTYPE|<html|StackTrace|http://|https://)',
  caseSensitive: false,
);
final RegExp _networkLeakRegex = RegExp(
  r'(SocketException|Failed host lookup|Connection refused|Connection reset|Network is unreachable)',
  caseSensitive: false,
);

/// Maps any thrown exception or error object to a clean, friendly Arabic
/// user-facing message without leaking raw `$e` stack/class internals.
String formatArabicError(
  Object error, {
  String fallback = 'حدث خطأ غير متوقع، يرجى المحاولة مرة أخرى.',
}) {
  if (error is ApiException) {
    final cleaned = error.message.replaceFirst('Exception: ', '').trim();
    if (_isSafeArabicMessage(cleaned)) {
      return cleaned;
    }
    if (error.isTimeout) {
      return 'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.';
    }
    final status = error.statusCode;
    if (status == 401 || error.isUnauthorized) {
      return 'انتهت صلاحية الجلسة — يرجى تسجيل الدخول.';
    }
    if (status == 403 || error.isForbidden) {
      return 'غير مصرح لك بتنفيذ هذا الإجراء.';
    }
    if (status == 404) {
      return 'العنصر المطلوب غير موجود أو تم حذفه.';
    }
    if (status == 429 || error.isRateLimited) {
      return 'تم إرسال طلبات كثيرة، يرجى الانتظار والمحاولة لاحقاً.';
    }
    if (status == 503) {
      return 'الخدمة تواجه ضغطاً كبيراً حالياً، يرجى المحاولة بعد قليل.';
    }
    if (status != null && status >= 500) {
      return 'حدث خطأ في الخادم، يرجى المحاولة مرة أخرى لاحقاً.';
    }
    if (kDebugMode) {
      debugPrint('[ErrorMapper] Sanitized ApiException: $error');
    }
    return fallback;
  }

  if (error is DioException) {
    return formatArabicError(
      ApiException.fromDioException(error),
      fallback: fallback,
    );
  }

  if (error is TimeoutException) {
    return 'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.';
  }

  if (error is SocketException || error is HttpException) {
    return 'تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.';
  }

  if (error is FormatException) {
    return 'تعذر قراءة استجابة الخادم بشكل صحيح، يرجى المحاولة مجدداً.';
  }

  final raw = error.toString().trim();
  if (_networkLeakRegex.hasMatch(raw)) {
    return 'تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.';
  }

  final stripped = raw.replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  if (_isSafeArabicMessage(stripped)) {
    return stripped;
  }

  if (kDebugMode) {
    debugPrint('[ErrorMapper] $error');
  }
  return fallback;
}

/// Formats an action-specific Arabic error prefix alongside a sanitized cause.
String formatArabicActionError(String actionPrefix, Object error) {
  return '$actionPrefix: ${formatArabicError(error)}';
}

bool _isSafeArabicMessage(String message) {
  if (message.isEmpty) return false;
  if (!_arabicCharsRegex.hasMatch(message)) return false;
  if (_technicalLeakRegex.hasMatch(message)) return false;
  return true;
}
