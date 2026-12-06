import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../firebase/firebase_bootstrap.dart';

/// Abstraction over Crashlytics SDK calls so unit tests can verify reporting
/// and initialization behavior without touching native platform channels.
abstract class CrashlyticsBackend {
  Future<void> setCrashlyticsCollectionEnabled(bool enabled);
  Future<void> recordFlutterFatalError(FlutterErrorDetails details);
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  });
  Future<void> setCustomKey(String key, Object value);
}

class FirebaseCrashlyticsBackend implements CrashlyticsBackend {
  const FirebaseCrashlyticsBackend();

  FirebaseCrashlytics get _instance => FirebaseCrashlytics.instance;

  @override
  Future<void> setCrashlyticsCollectionEnabled(bool enabled) async {
    await _instance.setCrashlyticsCollectionEnabled(enabled);
  }

  @override
  Future<void> recordFlutterFatalError(FlutterErrorDetails details) async {
    await _instance.recordFlutterFatalError(details);
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    await _instance.recordError(error, stack, reason: reason, fatal: fatal);
  }

  @override
  Future<void> setCustomKey(String key, Object value) async {
    await _instance.setCustomKey(key, value);
  }
}

/// Application-wide error & crash reporter backed by Firebase Crashlytics.
abstract class ErrorReporter {
  bool get isEnabled;

  Future<void> initialize({required bool firebaseReady});

  void recordFlutterError(FlutterErrorDetails details);

  bool recordPlatformError(Object error, StackTrace stack);

  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  });

  /// Attaches strictly non-PII session metadata (`auth_state`, `user_role`, `is_guest`).
  Future<void> setSessionContext({
    required bool isAuthenticated,
    required bool isGuest,
    String? role,
  });
}

class AppErrorReporter implements ErrorReporter {
  AppErrorReporter({
    CrashlyticsBackend? backend,
    this.isFirebaseReadyCheck,
    this.enableCollectionOverride,
  }) : _backend = backend ?? const FirebaseCrashlyticsBackend();

  final CrashlyticsBackend _backend;
  final bool Function()? isFirebaseReadyCheck;
  final bool? enableCollectionOverride;

  bool _enabled = false;

  @override
  bool get isEnabled => _enabled;

  @override
  Future<void> initialize({required bool firebaseReady}) async {
    final ready =
        firebaseReady && (isFirebaseReadyCheck?.call() ?? isFirebaseInitialized);
    if (!ready) {
      _enabled = false;
      return;
    }

    final shouldCollect = enableCollectionOverride ?? !kDebugMode;
    try {
      await _backend.setCrashlyticsCollectionEnabled(shouldCollect);
      _enabled = shouldCollect;
    } catch (_) {
      _enabled = false;
    }
  }

  @override
  void recordFlutterError(FlutterErrorDetails details) {
    if (_enabled) {
      try {
        unawaited(_backend.recordFlutterFatalError(details));
      } catch (_) {}
      return;
    }
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  }

  @override
  bool recordPlatformError(Object error, StackTrace stack) {
    if (_enabled) {
      try {
        unawaited(_backend.recordError(error, stack, fatal: true));
      } catch (_) {}
      return true;
    }
    if (kDebugMode) {
      debugPrint('[ErrorReporter] Platform error: $error');
    }
    return true;
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    if (!_enabled) {
      if (kDebugMode) {
        debugPrint('[ErrorReporter] Non-fatal error ($reason): $error');
      }
      return;
    }
    try {
      await _backend.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
      );
    } catch (_) {}
  }

  @override
  Future<void> setSessionContext({
    required bool isAuthenticated,
    required bool isGuest,
    String? role,
  }) async {
    if (!_enabled) return;
    final authState = !isAuthenticated
        ? 'anonymous'
        : (isGuest ? 'guest' : 'authenticated');
    final safeRole = (role != null && role.trim().isNotEmpty)
        ? role.trim()
        : 'none';
    try {
      await _backend.setCustomKey('auth_state', authState);
      await _backend.setCustomKey('user_role', safeRole);
      await _backend.setCustomKey('is_guest', isGuest);
    } catch (_) {}
  }
}

final errorReporterProvider = Provider<ErrorReporter>(
  (ref) => AppErrorReporter(),
);
