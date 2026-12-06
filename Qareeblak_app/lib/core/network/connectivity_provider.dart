import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_endpoints.dart';
import 'dio_client.dart';

/// Reactive global connectivity state displayed by [OfflineBanner].
@immutable
class ConnectivityState {
  const ConnectivityState({
    this.isOffline = false,
    this.isChecking = false,
    this.lastError,
    this.lastCheckedAt,
  });

  final bool isOffline;
  final bool isChecking;
  final String? lastError;
  final DateTime? lastCheckedAt;

  ConnectivityState copyWith({
    bool? isOffline,
    bool? isChecking,
    String? lastError,
    bool clearError = false,
    DateTime? lastCheckedAt,
  }) {
    return ConnectivityState(
      isOffline: isOffline ?? this.isOffline,
      isChecking: isChecking ?? this.isChecking,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    );
  }
}

/// Coordinates network reachability signals from [DioClient] and manual health retries.
class ConnectivityNotifier extends Notifier<ConnectivityState> {
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  ConnectivityState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
    });
    return const ConnectivityState();
  }

  void reportNetworkFailure([String? message]) {
    if (!_isAlive(_lifecycleGeneration)) return;
    state = state.copyWith(
      isOffline: true,
      isChecking: false,
      lastError: message ?? 'تعذر الاتصال بالخادم، تحقق من اتصال الإنترنت.',
      lastCheckedAt: DateTime.now(),
    );
  }

  void reportOnline() {
    if (!_isAlive(_lifecycleGeneration)) return;
    if (!state.isOffline && !state.isChecking) return;
    state = state.copyWith(
      isOffline: false,
      isChecking: false,
      clearError: true,
      lastCheckedAt: DateTime.now(),
    );
  }

  /// Probes `GET /health` via [DioClient] and clears offline state on success.
  Future<bool> retryConnection() async {
    final generation = _lifecycleGeneration;
    if (!_isAlive(generation)) return false;
    state = state.copyWith(isChecking: true);
    try {
      await ref.read(dioClientProvider).request<dynamic>(ApiEndpoints.health);
      if (!_isAlive(generation)) return true;
      state = state.copyWith(
        isOffline: false,
        isChecking: false,
        clearError: true,
        lastCheckedAt: DateTime.now(),
      );
      return true;
    } catch (_) {
      if (!_isAlive(generation)) return false;
      state = state.copyWith(
        isOffline: true,
        isChecking: false,
        lastError: 'لا يزال الاتصال غير متاح. حاول مرة أخرى.',
        lastCheckedAt: DateTime.now(),
      );
      return false;
    }
  }
}

final connectivityProvider =
    NotifierProvider<ConnectivityNotifier, ConnectivityState>(
  ConnectivityNotifier.new,
);
