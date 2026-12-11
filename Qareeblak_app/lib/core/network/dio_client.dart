import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_session_provider.dart';
import '../config/env_config.dart';
import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';
import 'api_exceptions.dart';
import 'connectivity_provider.dart';

/// Production-grade [Dio] HTTP client aligned with `src/lib/api.ts` and
/// `server/middleware/security.js`:
/// - Dual token resolution (`qareeblak_token` vs `halan_token`)
/// - Captures `refreshToken` and `csrfToken` from `Set-Cookie` headers
/// - Sends `Cookie: refreshToken=...` on `POST /auth/refresh`
/// - Deduplicates concurrent 401 refresh attempts and retries once
/// - Retries idempotent `GET` requests once on timeout
class DioClient {
  DioClient({
    required this._storage,
    required this._onSessionExpired,
    this.onConnectivityChanged,
    String? baseUrl,
  }) : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? EnvConfig.apiBaseUrl,
            connectTimeout: EnvConfig.connectTimeout,
            receiveTimeout: EnvConfig.receiveTimeout,
            sendTimeout: EnvConfig.sendTimeout,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onResponse: _onResponse,
        onError: _onError,
      ),
    );
  }

  final Dio dio;
  final SecureStorageService _storage;
  final Future<void> Function() _onSessionExpired;
  final void Function(bool isOnline, String? message)? onConnectivityChanged;

  Completer<bool>? _refreshCompleter;

  String _normalizePath(String path) {
    var clean = path.split('?').first.trim();
    if (!clean.startsWith('/')) clean = '/$clean';
    if (clean.startsWith('/api/')) clean = clean.substring(4);
    return clean;
  }

  Future<String?> _resolveAuthToken(String path) async {
    final normalized = _normalizePath(path);
    if (ApiEndpoints.publicAuthEndpoints.contains(normalized)) {
      return null;
    }

    final qToken = await _storage.getQareeblakToken();
    final hToken = await _storage.getHalanToken();

    return (qToken != null && qToken.isNotEmpty) ? qToken : hToken;
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _resolveAuthToken(options.path);
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    final method = options.method.toUpperCase();
    if (!const {'GET', 'HEAD', 'OPTIONS'}.contains(method)) {
      final csrf = await _storage.getCsrfToken();
      if (csrf != null && csrf.isNotEmpty) {
        options.headers['x-csrf-token'] = csrf;
        final existingCookie = options.headers['Cookie']?.toString() ?? '';
        final parts = existingCookie
            .split(';')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty && !s.startsWith('csrfToken='))
            .toList()
          ..add('csrfToken=$csrf');
        options.headers['Cookie'] = parts.join('; ');
      }
    }

    handler.next(options);
  }

  Future<void> _onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    await _persistCookiesFromHeaders(response.headers);
    onConnectivityChanged?.call(true, null);
    handler.next(response);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response != null) {
      await _persistCookiesFromHeaders(err.response!.headers);
      onConnectivityChanged?.call(true, null);
    } else if (err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout) {
      onConnectivityChanged?.call(false, err.message);
    }

    final request = err.requestOptions;
    final normalizedPath = _normalizePath(request.path);

    // Retry idempotent GET requests once on timeout.
    final isTimeout = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout;
    if (isTimeout &&
        request.method.toUpperCase() == 'GET' &&
        request.extra['retried_timeout'] != true) {
      request.extra['retried_timeout'] = true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      try {
        final retryResponse = await dio.fetch<dynamic>(request);
        handler.resolve(retryResponse);
        return;
      } on DioException catch (retryErr) {
        handler.next(retryErr);
        return;
      }
    }

    // Attempt silent token refresh on 401 for non-auth endpoints.
    final statusCode = err.response?.statusCode;
    final isAuthEndpoint = ApiEndpoints.publicAuthEndpoints.contains(
          normalizedPath,
        ) ||
        normalizedPath == ApiEndpoints.refresh;

    final hasAuthOrRefresh = request.headers['Authorization'] != null ||
        ((await _storage.getRefreshToken())?.isNotEmpty ?? false);
    if (statusCode == 401 &&
        hasAuthOrRefresh &&
        !isAuthEndpoint &&
        request.extra['retried_401'] != true) {
      final refreshed = await _attemptTokenRefresh();
      if (refreshed) {
        request.extra['retried_401'] = true;
        final newToken = await _resolveAuthToken(request.path);
        if (newToken != null && newToken.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $newToken';
        }
        try {
          final retryResponse = await dio.fetch<dynamic>(request);
          handler.resolve(retryResponse);
          return;
        } on DioException catch (retryErr) {
          handler.next(retryErr);
          return;
        }
      } else {
        await _onSessionExpired();
      }
    }

    handler.next(err);
  }

  Future<void> _persistCookiesFromHeaders(Headers headers) async {
    final setCookies = headers.map['set-cookie'];
    if (setCookies == null || setCookies.isEmpty) return;

    for (final rawCookie in setCookies) {
      final firstSegment = rawCookie.split(';').first.trim();
      final eqIndex = firstSegment.indexOf('=');
      if (eqIndex <= 0) continue;

      final name = firstSegment.substring(0, eqIndex).trim();
      final rawVal = firstSegment.substring(eqIndex + 1).trim();
      String value;
      try {
        value = Uri.decodeComponent(rawVal);
      } catch (_) {
        value = rawVal;
      }

      if (name == 'accessToken' && value.isNotEmpty) {
        await _storage.saveQareeblakToken(value);
      } else if (name == 'refreshToken' && value.isNotEmpty) {
        await _storage.saveRefreshToken(value);
      } else if (name == 'csrfToken' && value.isNotEmpty) {
        await _storage.saveCsrfToken(value);
      }
    }
  }

  Future<bool> _attemptTokenRefresh() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<bool>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _storage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(false);
        return false;
      }

      final csrf = await _storage.getCsrfToken();
      final qToken = await _storage.getQareeblakToken();
      final hToken = await _storage.getHalanToken();
      final isHalanOnlySession =
          (qToken == null || qToken.isEmpty) &&
          (hToken != null && hToken.isNotEmpty);
      final currentAccess = isHalanOnlySession ? hToken : qToken;

      final refreshDio = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: EnvConfig.connectTimeout,
          receiveTimeout: EnvConfig.receiveTimeout,
        ),
      );
      try {
        final cookieParts = <String>['refreshToken=$refreshToken'];
        if (csrf != null && csrf.isNotEmpty) {
          cookieParts.add('csrfToken=$csrf');
        }

        final response = await refreshDio.post<Map<String, dynamic>>(
          ApiEndpoints.refresh,
          data: {'refreshToken': refreshToken},
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'Cookie': cookieParts.join('; '),
              if (csrf != null && csrf.isNotEmpty) 'x-csrf-token': csrf,
              if (currentAccess != null && currentAccess.isNotEmpty)
                'Authorization': 'Bearer $currentAccess',
            },
          ),
        );

        await _persistCookiesFromHeaders(response.headers);

        final body = response.data;
        final rotatedRefresh = body?['refreshToken']?.toString();
        if (rotatedRefresh != null && rotatedRefresh.isNotEmpty) {
          await _storage.saveRefreshToken(rotatedRefresh);
        }

        final newAccess = (body?['token'] ?? body?['accessToken'])?.toString();
        if (newAccess != null && newAccess.isNotEmpty) {
          if (isHalanOnlySession) {
            await _storage.saveHalanToken(newAccess);
          } else {
            await _storage.saveQareeblakToken(newAccess);
          }
          completer.complete(true);
          return true;
        }
      } finally {
        refreshDio.close();
      }

      completer.complete(false);
      return false;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  /// Convenience wrapper converting [DioException] into [ApiException].
  Future<Response<T>> request<T>(
    String path, {
    String method = 'GET',
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await dio.request<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: (options ?? Options()).copyWith(method: method),
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final dioClientProvider = Provider<DioClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final client = DioClient(
    storage: storage,
    onSessionExpired: () => ref.read(authSessionProvider.notifier).clearSession(),
    onConnectivityChanged: (isOnline, message) {
      final notifier = ref.read(connectivityProvider.notifier);
      if (isOnline) {
        notifier.reportOnline();
      } else {
        notifier.reportNetworkFailure(message);
      }
    },
  );
  ref.onDispose(() => client.dio.close());
  return client;
});
