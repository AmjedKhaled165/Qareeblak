import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/socket_service.dart';
import '../notifications/push_notification_service.dart';
import '../storage/secure_storage_service.dart';
import 'user_role.dart';

/// Matches a `user-deleted` socket payload against the current session user.
@visibleForTesting
bool matchesSessionUserPayload(
  dynamic raw, {
  String? userId,
  String? displayId,
}) {
  if (raw is! Map) return false;
  final known = <String>{
    if (userId != null && userId.trim().isNotEmpty) userId.trim(),
    if (displayId != null && displayId.trim().isNotEmpty) displayId.trim(),
  };
  if (known.isEmpty) return false;

  final candidates = [
    raw['id'],
    raw['encodedId'],
    raw['userId'],
    raw['encodedUserId'],
  ];
  for (final c in candidates) {
    final s = c?.toString().trim();
    if (s != null && s.isNotEmpty && known.contains(s)) {
      return true;
    }
  }
  return false;
}

/// Immutable representation of the currently authenticated (or guest) session.
@immutable
class AuthSessionState {
  const AuthSessionState({
    this.isInitialized = false,
    this.isAuthenticated = false,
    this.isHalanSession = false,
    this.isGuest = false,
    this.role = UserRole.guest,
    this.userId,
    this.displayId,
    this.name,
    this.email,
    this.phone,
    this.avatar,
  });

  final bool isInitialized;
  final bool isAuthenticated;
  final bool isHalanSession;
  final bool isGuest;
  final UserRole role;
  final String? userId;
  final String? displayId;
  final String? name;
  final String? email;
  final String? phone;
  final String? avatar;

  /// Matches `AppProvider.tsx` mandatory phone gate for Google-synced customers.
  bool get needsPhoneCompletion =>
      isAuthenticated &&
      !isGuest &&
      role == UserRole.customer &&
      (phone == null || phone!.trim().isEmpty);

  AuthSessionState copyWith({
    bool? isInitialized,
    bool? isAuthenticated,
    bool? isHalanSession,
    bool? isGuest,
    UserRole? role,
    String? userId,
    String? displayId,
    String? name,
    String? email,
    String? phone,
    String? avatar,
  }) {
    return AuthSessionState(
      isInitialized: isInitialized ?? this.isInitialized,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isHalanSession: isHalanSession ?? this.isHalanSession,
      isGuest: isGuest ?? this.isGuest,
      role: role ?? this.role,
      userId: userId ?? this.userId,
      displayId: displayId ?? this.displayId,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatar: avatar ?? this.avatar,
    );
  }
}

class RouterRefreshNotifier extends ChangeNotifier {
  bool _disposed = false;

  void refresh() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Manages session persistence in [SecureStorageService] and notifies [GoRouter].
class AuthSessionNotifier extends Notifier<AuthSessionState> {
  final RouterRefreshNotifier routerRefreshListenable = RouterRefreshNotifier();
  SocketService? _connectedSocket;
  void Function(dynamic)? _onUserDeletedHandler;

  Map<String, dynamic>? _tryDecodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  @override
  AuthSessionState build() {
    ref.onDispose(() {
      if (_onUserDeletedHandler != null) {
        _connectedSocket?.off('user-deleted', _onUserDeletedHandler);
        _onUserDeletedHandler = null;
      }
      routerRefreshListenable.dispose();
    });
    Future.microtask(restoreSession);
    return const AuthSessionState();
  }

  Future<void> restoreSession() async {
    final storage = ref.read(secureStorageProvider);
    final qToken = await storage.getQareeblakToken();
    final hToken = await storage.getHalanToken();
    final userJson = await storage.getUserJson();
    final halanUserJson = await storage.getHalanUserJson();

    final decodedUser = _tryDecodeMap(userJson);
    if (qToken != null && qToken.isNotEmpty && decodedUser != null) {
      try {
        final rawRole =
            (decodedUser['user_type'] ?? decodedUser['type'])?.toString();
        final resolvedRole = UserRole.fromBackendString(rawRole);
        final isGuest = decodedUser['isGuest'] == true;
        final userId = decodedUser['id']?.toString();
        final displayId = decodedUser['display_id']?.toString();

        _connectSocketSafely(
          token: qToken,
          userId: userId,
          userType: rawRole ?? resolvedRole.name,
        );

        _updateState(
          AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: false,
            isGuest: isGuest,
            role: resolvedRole,
            userId: userId,
            displayId: displayId,
            name: decodedUser['name']?.toString(),
            email: decodedUser['email']?.toString(),
            phone: decodedUser['phone']?.toString(),
            avatar: decodedUser['avatar']?.toString(),
          ),
        );
        return;
      } catch (_) {
        await storage.clearAll();
      }
    } else if (qToken != null && qToken.isNotEmpty && userJson != null) {
      await storage.clearAll();
    }

    final decodedHalan = _tryDecodeMap(halanUserJson);
    if (hToken != null && hToken.isNotEmpty && decodedHalan != null) {
      try {
        final rawRole =
            (decodedHalan['rawRole'] ?? decodedHalan['role'])?.toString();
        final resolvedRole =
            UserRole.fromBackendString(rawRole, isHalanSession: true);
        final userId = decodedHalan['id']?.toString();
        final displayId = decodedHalan['display_id']?.toString();

        _connectSocketSafely(
          token: hToken,
          userId: userId,
          userType: rawRole ?? resolvedRole.name,
        );

        _updateState(
          AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: resolvedRole,
            userId: userId,
            displayId: displayId,
            name: (decodedHalan['name_ar'] ?? decodedHalan['name'])?.toString(),
            email: decodedHalan['email']?.toString(),
            phone: decodedHalan['phone']?.toString(),
            avatar: decodedHalan['avatar']?.toString(),
          ),
        );
        return;
      } catch (_) {
        await storage.clearAll();
      }
    } else if (hToken != null && hToken.isNotEmpty && halanUserJson != null) {
      await storage.clearAll();
    }

    _updateState(const AuthSessionState(isInitialized: true));
  }

  Future<void> setQareeblakSession({
    required String accessToken,
    required Map<String, dynamic> user,
    bool isGuest = false,
  }) async {
    final storage = ref.read(secureStorageProvider);
    await storage.clearHalanSession();
    final storedUser = Map<String, dynamic>.from(user);
    if (isGuest) storedUser['isGuest'] = true;

    await storage.saveQareeblakToken(accessToken);
    await storage.saveUserJson(jsonEncode(storedUser));

    final rawRole =
        (storedUser['user_type'] ?? storedUser['type'])?.toString();
    final resolvedRole = UserRole.fromBackendString(rawRole);
    final userId = storedUser['id']?.toString();
    final displayId = storedUser['display_id']?.toString();

    _connectSocketSafely(
      token: accessToken,
      userId: userId,
      userType: rawRole ?? resolvedRole.name,
    );

    _updateState(
      AuthSessionState(
        isInitialized: true,
        isAuthenticated: true,
        isHalanSession: false,
        isGuest: isGuest || storedUser['isGuest'] == true,
        role: resolvedRole,
        userId: userId,
        displayId: displayId,
        name: storedUser['name']?.toString(),
        email: storedUser['email']?.toString(),
        phone: storedUser['phone']?.toString(),
        avatar: storedUser['avatar']?.toString(),
      ),
    );
  }

  Future<void> setHalanSession({
    required String halanToken,
    required Map<String, dynamic> user,
  }) async {
    final storage = ref.read(secureStorageProvider);
    await storage.clearQareeblakSession();
    await storage.saveHalanToken(halanToken);
    await storage.saveHalanUserJson(jsonEncode(user));

    final rawRole = (user['rawRole'] ?? user['role'])?.toString();
    final resolvedRole =
        UserRole.fromBackendString(rawRole, isHalanSession: true);
    final userId = user['id']?.toString();
    final displayId = user['display_id']?.toString();

    _connectSocketSafely(
      token: halanToken,
      userId: userId,
      userType: rawRole ?? resolvedRole.name,
    );

    _updateState(
      AuthSessionState(
        isInitialized: true,
        isAuthenticated: true,
        isHalanSession: true,
        role: resolvedRole,
        userId: userId,
        displayId: displayId,
        name: (user['name_ar'] ?? user['name'])?.toString(),
        email: user['email']?.toString(),
        phone: user['phone']?.toString(),
        avatar: user['avatar']?.toString(),
      ),
    );
  }

  Future<void> updateCachedUser(Map<String, dynamic> updatedUser) async {
    final storage = ref.read(secureStorageProvider);
    if (state.isHalanSession) {
      final rawExisting = await storage.getHalanUserJson();
      final merged = _tryDecodeMap(rawExisting) ?? <String, dynamic>{};
      merged.addAll(updatedUser);
      await storage.saveHalanUserJson(jsonEncode(merged));
    } else {
      final rawExisting = await storage.getUserJson();
      final merged = _tryDecodeMap(rawExisting) ?? <String, dynamic>{};
      merged.addAll(updatedUser);
      await storage.saveUserJson(jsonEncode(merged));
    }

    final rawRole = (updatedUser['user_type'] ??
            updatedUser['type'] ??
            updatedUser['rawRole'] ??
            updatedUser['role'])
        ?.toString()
        .trim();
    final nextRole = (rawRole != null && rawRole.isNotEmpty)
        ? UserRole.fromBackendString(
            rawRole,
            isHalanSession: state.isHalanSession,
          )
        : state.role;

    _updateState(
      state.copyWith(
        role: nextRole,
        userId: updatedUser['id']?.toString() ?? state.userId,
        displayId: updatedUser['display_id']?.toString() ?? state.displayId,
        name: (updatedUser['name'] ?? updatedUser['name_ar'])?.toString() ??
            state.name,
        email: updatedUser['email']?.toString() ?? state.email,
        phone: updatedUser['phone']?.toString() ?? state.phone,
        avatar: updatedUser.containsKey('avatar')
            ? updatedUser['avatar']?.toString()
            : state.avatar,
      ),
    );
  }

  String? _postPhoneRedirect;

  void setPostPhoneRedirect(String? path) {
    if (path == null ||
        path.isEmpty ||
        path == '/complete-phone' ||
        path.startsWith('/login')) {
      return;
    }
    _postPhoneRedirect = path;
  }

  String consumePostPhoneRedirect() {
    final target = _postPhoneRedirect;
    _postPhoneRedirect = null;
    if (target == null ||
        target.isEmpty ||
        target == '/complete-phone' ||
        target.startsWith('/login')) {
      return '/';
    }
    return target;
  }

  Future<void> clearSession() async {
    try {
      await ref
          .read(pushNotificationServiceProvider.notifier)
          .unregisterDeviceToken();
    } catch (_) {}
    try {
      final socket = ref.read(socketServiceProvider);
      if (state.role == UserRole.partnerCourier &&
          state.userId != null &&
          state.userId!.isNotEmpty) {
        socket.emitDriverLogout(state.userId!);
      }
      socket.disconnect();
    } catch (_) {}
    final storage = ref.read(secureStorageProvider);
    await storage.clearAll();
    _updateState(const AuthSessionState(isInitialized: true));
  }

  void _connectSocketSafely({
    required String token,
    String? userId,
    String? userType,
  }) {
    try {
      final socket = ref.read(socketServiceProvider);
      _connectedSocket = socket;
      if (_onUserDeletedHandler != null) {
        socket.off('user-deleted', _onUserDeletedHandler);
      }
      void onUserDeleted(dynamic raw) {
        if (matchesSessionUserPayload(
          raw,
          userId: state.userId,
          displayId: state.displayId,
        )) {
          clearSession();
        }
      }

      _onUserDeletedHandler = onUserDeleted;
      socket.connect(
        token: token,
        userId: userId,
        userType: userType,
      );
      socket.on('user-deleted', onUserDeleted);
    } catch (_) {
      // Ignore socket bootstrap failures in headless/test environments.
    }
  }

  void _updateState(AuthSessionState next) {
    state = next;
    routerRefreshListenable.refresh();
  }
}

final authSessionProvider =
    NotifierProvider<AuthSessionNotifier, AuthSessionState>(
  AuthSessionNotifier.new,
);
