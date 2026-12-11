import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/auth_models.dart';
import 'google_auth_adapter.dart';

class AuthRepository {
  AuthRepository({
    required this._client,
    required this._storage,
    required this._sessionNotifier,
    this.googleAuthAdapter,
  });

  final DioClient _client;
  final SecureStorageService _storage;
  final AuthSessionNotifier _sessionNotifier;
  final GoogleAuthAdapter? googleAuthAdapter;

  Future<void> sendRegisterOtp(String email) async {
    await _client.request<Map<String, dynamic>>(
      ApiEndpoints.sendRegisterOtp,
      method: 'POST',
      data: {'email': email.trim()},
    );
  }

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String otp,
  }) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.register,
      method: 'POST',
      data: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'phone': phone.trim(),
        'otp': otp.trim(),
        'userType': 'customer',
      },
    );

    final body = response.data ?? const <String, dynamic>{};
    final user = _extractUser(body);
    await _persistRefreshTokenFromBody(body);
    final token = await _resolveTokenFromBodyOrStorage(body);

    if (user != null && token != null && token.isNotEmpty) {
      await _sessionNotifier.setQareeblakSession(
        accessToken: token,
        user: user,
      );
    }

    return AuthResult(
      success: true,
      user: user,
      token: token,
      role: _roleFromUser(user),
      message: body['message']?.toString(),
    );
  }

  Future<AuthResult> login({
    required String identifier,
    required String password,
  }) async {
    final cleanId = identifier.trim();
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.login,
      method: 'POST',
      data: {
        'identifier': cleanId,
        'email': cleanId,
        'password': password,
      },
    );

    final body = response.data ?? const <String, dynamic>{};
    final user = _extractUser(body);
    await _persistRefreshTokenFromBody(body);
    final token = await _resolveTokenFromBodyOrStorage(body);

    if (user != null && token != null && token.isNotEmpty) {
      await _sessionNotifier.setQareeblakSession(
        accessToken: token,
        user: user,
      );
    }

    return AuthResult(
      success: true,
      user: user,
      token: token,
      role: _roleFromUser(user),
      message: body['message']?.toString(),
    );
  }

  Future<AuthResult> guestLogin() async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.guestLogin,
      method: 'POST',
    );

    final body = response.data ?? const <String, dynamic>{};
    final user = _extractUser(body);
    await _persistRefreshTokenFromBody(body);
    final token = await _resolveTokenFromBodyOrStorage(body);

    if (user != null && token != null && token.isNotEmpty) {
      await _sessionNotifier.setQareeblakSession(
        accessToken: token,
        user: user,
        isGuest: true,
      );
    }

    return AuthResult(
      success: true,
      user: user,
      token: token,
      role: UserRole.customer,
      message: body['message']?.toString(),
    );
  }

  Future<AuthResult> googleSync({
    required String email,
    required String firebaseIdToken,
    String? name,
    String? googleUid,
    String? avatar,
  }) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.googleSync,
      method: 'POST',
      data: {
        'email': email.trim(),
        'firebaseIdToken': firebaseIdToken,
        'name': ?name,
        'googleUid': ?googleUid,
        'avatar': ?avatar,
      },
    );

    final body = response.data ?? const <String, dynamic>{};
    final user = _extractUser(body);
    await _persistRefreshTokenFromBody(body);
    // `google-sync` issues `accessToken` cookie in addition to optional body token.
    final token = await _resolveTokenFromBodyOrStorage(body);

    if (user != null && token != null && token.isNotEmpty) {
      await _sessionNotifier.setQareeblakSession(
        accessToken: token,
        user: user,
      );
    }

    final phone = user?['phone']?.toString().trim() ?? '';
    final phoneRequired = body['phoneRequired'] == true || phone.isEmpty;

    return AuthResult(
      success: true,
      user: user,
      token: token,
      role: _roleFromUser(user),
      phoneRequired: phoneRequired,
      message: body['message']?.toString(),
    );
  }

  Future<void> forgotPassword(String email) async {
    await _client.request<Map<String, dynamic>>(
      ApiEndpoints.forgotPassword,
      method: 'POST',
      data: {'email': email.trim()},
    );
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _client.request<Map<String, dynamic>>(
      ApiEndpoints.resetPassword,
      method: 'POST',
      data: {
        'token': token.trim(),
        'newPassword': newPassword,
      },
    );
  }

  Future<AuthResult> halanPartnerLogin({
    required String identifier,
    required String password,
  }) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.halanLogin,
      method: 'POST',
      data: {
        'identifier': identifier.trim(),
        'password': password,
      },
    );

    final body = response.data ?? const <String, dynamic>{};
    final data = body['data'];
    if (body['success'] != true || data is! Map<String, dynamic>) {
      throw ApiException(
        message: body['error']?.toString() ?? 'فشل تسجيل الدخول',
      );
    }

    final token = data['token']?.toString();
    final rawUser = data['user'];
    final user =
        rawUser is Map ? Map<String, dynamic>.from(rawUser) : null;
    if (token == null || token.isEmpty || user == null) {
      throw const ApiException(message: 'خطأ في استجابة الخادم');
    }

    await _sessionNotifier.setHalanSession(
      halanToken: token,
      user: user,
    );

    final rawRole = (user['rawRole'] ?? user['role'])?.toString();
    return AuthResult(
      success: true,
      user: user,
      token: token,
      role: UserRole.fromBackendString(rawRole, isHalanSession: true),
    );
  }

  Future<String> submitProviderRequest(ProviderRequestPayload payload) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.providerRequest,
      method: 'POST',
      data: payload.toJson(),
    );
    return response.data?['message']?.toString() ??
        'تم تقديم طلبك بنجاح! سيتم مراجعته من الإدارة.';
  }

  /// Unwraps user payloads across both flat `/auth/me` responses
  /// (`{ id, display_id, user_type, ... }`) and nested `{ user }` / `{ data: { user } }` wrappers.
  static Map<String, dynamic>? unwrapUserPayload(dynamic raw) {
    if (raw is! Map) return null;
    final body = Map<String, dynamic>.from(raw);
    final direct = body['user'];
    if (direct is Map) {
      return Map<String, dynamic>.from(direct);
    }
    final data = body['data'];
    if (data is Map) {
      if (data['user'] is Map) {
        return Map<String, dynamic>.from(data['user'] as Map);
      }
      if (data.containsKey('id') ||
          data.containsKey('display_id') ||
          data.containsKey('user_type') ||
          data.containsKey('type') ||
          data.containsKey('role')) {
        return Map<String, dynamic>.from(data);
      }
    }
    final looksLikeUserObject = body.containsKey('id') ||
        body.containsKey('display_id') ||
        body.containsKey('user_type') ||
        body.containsKey('type') ||
        body.containsKey('email');
    if (looksLikeUserObject) {
      return body;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getCurrentUser() async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.me,
      method: 'GET',
    );
    final user = unwrapUserPayload(response.data);
    if (user != null) {
      await _sessionNotifier.updateCachedUser(user);
    }
    return user;
  }

  Future<Map<String, dynamic>?> updateProfile(
    ProfileUpdatePayload payload,
  ) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.profile,
      method: 'PUT',
      data: payload.toJson(),
    );

    final body = response.data ?? const <String, dynamic>{};
    final updatedUser = _extractUser(body);
    if (updatedUser != null) {
      await _sessionNotifier.updateCachedUser(updatedUser);
    } else if (payload.phone != null ||
        payload.name != null ||
        payload.avatar != null) {
      await _sessionNotifier.updateCachedUser({
        'name': ?payload.name,
        'phone': ?payload.phone,
        'avatar': ?payload.avatar,
      });
    }
    return updatedUser;
  }

  Future<ProviderProfileInfo?> getProviderByEmail(String email) async {
    final response = await _client.request<Map<String, dynamic>>(
      ApiEndpoints.providerByEmail(email),
      method: 'GET',
    );
    final data = response.data;
    if (data == null) return null;
    return ProviderProfileInfo.fromJson(data);
  }

  Future<void> logout() async {
    try {
      await _client.request<Map<String, dynamic>>(
        ApiEndpoints.logout,
        method: 'POST',
        options: Options(
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
    } catch (_) {
      // Clear local session regardless of network availability.
    }
    try {
      await googleAuthAdapter?.signOut();
    } catch (_) {}
    await _sessionNotifier.clearSession();
  }

  Map<String, dynamic>? _extractUser(Map<String, dynamic> body) {
    return unwrapUserPayload(body);
  }

  Future<void> _persistRefreshTokenFromBody(Map<String, dynamic> body) async {
    var refresh = body['refreshToken']?.toString();
    if ((refresh == null || refresh.isEmpty) && body['data'] is Map) {
      refresh = (body['data'] as Map)['refreshToken']?.toString();
    }
    if (refresh != null && refresh.isNotEmpty) {
      await _storage.saveRefreshToken(refresh);
    }
  }

  Future<String?> _resolveTokenFromBodyOrStorage(
    Map<String, dynamic> body,
  ) async {
    final direct = body['token'] ?? body['accessToken'];
    if (direct is String && direct.isNotEmpty) return direct;
    final data = body['data'];
    if (data is Map<String, dynamic>) {
      final nested = data['token'] ?? data['accessToken'];
      if (nested is String && nested.isNotEmpty) return nested;
    }
    return _storage.getQareeblakToken();
  }

  UserRole? _roleFromUser(Map<String, dynamic>? user) {
    if (user == null) return null;
    final raw = (user['user_type'] ?? user['type'])?.toString();
    return UserRole.fromBackendString(raw);
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    client: ref.watch(dioClientProvider),
    storage: ref.watch(secureStorageProvider),
    sessionNotifier: ref.read(authSessionProvider.notifier),
    googleAuthAdapter: ref.watch(googleAuthAdapterProvider),
  );
});
