import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../data/admin_repository.dart';

const int kAdminMaxGateAttempts = 3;
const Duration kAdminLockoutDuration = Duration(seconds: 30);

/// State backing the server-verified Super Admin Security Gate (`admin/layout.tsx` parity).
@immutable
class AdminSecurityGateState {
  const AdminSecurityGateState({
    this.isInitialized = false,
    this.isVerified = false,
    this.isSubmitting = false,
    this.failedAttempts = 0,
    this.lockoutUntil,
    this.errorMessage,
  });

  final bool isInitialized;
  final bool isVerified;
  final bool isSubmitting;
  final int failedAttempts;
  final DateTime? lockoutUntil;
  final String? errorMessage;

  int remainingLockoutSeconds([DateTime? now]) {
    if (lockoutUntil == null) return 0;
    final refNow = now ?? DateTime.now();
    final diff = lockoutUntil!.difference(refNow).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool isLockedOut([DateTime? now]) => remainingLockoutSeconds(now) > 0;

  AdminSecurityGateState copyWith({
    bool? isInitialized,
    bool? isVerified,
    bool? isSubmitting,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AdminSecurityGateState(
      isInitialized: isInitialized ?? this.isInitialized,
      isVerified: isVerified ?? this.isVerified,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil: clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages persistent 3-attempt lockout cooldown & server-side verification
/// for the Super Admin dashboard shell.
class AdminSecurityGateNotifier extends Notifier<AdminSecurityGateState> {
  static const String _lockoutUntilKey = 'admin_gate_lockout_until';
  static const String _failedAttemptsKey = 'admin_gate_failed_attempts';

  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  AdminSecurityGateState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    final authIdentity = ref.watch(
      authSessionProvider.select((s) => (s.isAuthenticated, s.role)),
    );
    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
    });

    if (!authIdentity.$1 || !authIdentity.$2.canAccessAdmin) {
      return const AdminSecurityGateState(isInitialized: true);
    }

    Future.microtask(() => _loadPersistedLockout(generation));
    return const AdminSecurityGateState(isInitialized: true);
  }

  Future<void> _loadPersistedLockout(int generation) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_isAlive(generation)) return;
      final attempts = prefs.getInt(_failedAttemptsKey) ?? 0;
      final untilMs = prefs.getInt(_lockoutUntilKey);
      DateTime? until;
      if (untilMs != null) {
        final candidate = DateTime.fromMillisecondsSinceEpoch(untilMs);
        if (candidate.isAfter(DateTime.now())) {
          until = candidate;
        } else {
          await prefs.remove(_lockoutUntilKey);
          await prefs.remove(_failedAttemptsKey);
        }
      }
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        failedAttempts: until != null ? attempts : 0,
        lockoutUntil: until,
        clearLockout: until == null,
      );
    } catch (_) {}
  }

  /// Submits admin credentials to `POST /auth/login` with strict 3-attempt lockout.
  Future<bool> submitCredentials({
    required String identifier,
    required String password,
    DateTime? now,
  }) async {
    final generation = _lifecycleGeneration;
    final currentNow = now ?? DateTime.now();
    if (state.isLockedOut(currentNow)) {
      final secs = state.remainingLockoutSeconds(currentNow);
      state = state.copyWith(
        errorMessage: 'النظام مقفل مؤقتاً لحماية الأمان ($secs ثانية متبقية).',
      );
      return false;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);

    final repo = ref.read(adminRepositoryProvider);
    late final AdminLoginCheckResult result;
    try {
      result = await repo.verifyAdminLogin(
        identifier: identifier,
        password: password,
      );
    } catch (_) {
      if (_isAlive(generation)) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: 'تعذر التحقق من بيانات الدخول حالياً. يرجى المحاولة مجدداً.',
        );
      }
      return false;
    }

    if (!_isAlive(generation)) return false;

    if (result.ok) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_lockoutUntilKey);
        await prefs.remove(_failedAttemptsKey);
      } catch (_) {}
      if (_isAlive(generation)) {
        state = state.copyWith(
          isVerified: true,
          isSubmitting: false,
          failedAttempts: 0,
          clearLockout: true,
          clearError: true,
        );
      }
      if (result.token != null &&
          result.token!.isNotEmpty &&
          result.user != null) {
        await ref.read(authSessionProvider.notifier).setQareeblakSession(
              accessToken: result.token!,
              user: result.user!,
            );
      }
      return true;
    }

    final nextAttempts = state.failedAttempts + 1;
    DateTime? nextLockout;
    String errorText;

    if (nextAttempts >= kAdminMaxGateAttempts) {
      nextLockout = currentNow.add(kAdminLockoutDuration);
      errorText =
          'تم تجاوز عدد المحاولات الخاطئة (3 محاولات). تم قفل الدخول مؤقتاً لحماية النظام.';
    } else {
      errorText =
          '${result.errorMessage ?? 'بيانات الدخول غير صحيحة'} (محاولة $nextAttempts من $kAdminMaxGateAttempts).';
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_failedAttemptsKey, nextAttempts);
      if (nextLockout != null) {
        await prefs.setInt(_lockoutUntilKey, nextLockout.millisecondsSinceEpoch);
      }
    } catch (_) {}

    if (!_isAlive(generation)) return false;
    state = state.copyWith(
      isSubmitting: false,
      failedAttempts: nextAttempts,
      lockoutUntil: nextLockout,
      errorMessage: errorText,
    );
    return false;
  }

  /// Verifies an existing admin session with `GET /api/auth/me` and unlocks
  /// the gate if the server confirms `admin` / `owner` permissions.
  Future<bool> verifyActiveSession() async {
    final generation = _lifecycleGeneration;
    try {
      final ok =
          await ref.read(adminRepositoryProvider).verifyCurrentAdminSession();
      if (!_isAlive(generation)) return ok;
      if (ok) {
        state = state.copyWith(
          isVerified: true,
          failedAttempts: 0,
          clearLockout: true,
          clearError: true,
        );
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Marks gate verified directly when caller already holds a fresh verified token.
  void markVerifiedForSession() {
    state = state.copyWith(
      isVerified: true,
      failedAttempts: 0,
      clearLockout: true,
      clearError: true,
    );
  }

  void lockSession() {
    state = state.copyWith(isVerified: false, clearError: true);
  }
}

final adminSecurityGateProvider =
    NotifierProvider<AdminSecurityGateNotifier, AdminSecurityGateState>(
  AdminSecurityGateNotifier.new,
);
