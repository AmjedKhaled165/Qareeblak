import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import '../../../../core/network/socket_service.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';

/// Lightweight snapshot of a GPS fix (decouples [CourierTrackingNotifier] from platform [Position] in tests).
@immutable
class GpsFix {
  const GpsFix({
    required this.latitude,
    required this.longitude,
    this.speed = 0,
    this.heading = 0,
    this.accuracy = 0,
  });

  final double latitude;
  final double longitude;
  final double speed;
  final double heading;
  final double accuracy;

  factory GpsFix.fromPosition(Position pos) => GpsFix(
        latitude: pos.latitude,
        longitude: pos.longitude,
        speed: pos.speed.isFinite && pos.speed >= 0 ? pos.speed : 0,
        heading: pos.heading.isFinite && pos.heading >= 0 ? pos.heading : 0,
        accuracy: pos.accuracy.isFinite && pos.accuracy >= 0 ? pos.accuracy : 0,
      );
}

/// Abstracted GPS location adapter wrapping `geolocator` for clean unit/widget testing.
abstract class CourierLocationAdapter {
  Future<bool> ensurePermission();
  Future<GpsFix?> getCurrentFix();
  Stream<GpsFix> watchFixes();
}

/// Default `geolocator` implementation used in production.
class GeolocatorLocationAdapter implements CourierLocationAdapter {
  const GeolocatorLocationAdapter();

  @override
  Future<bool> ensurePermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return false;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  @override
  Future<GpsFix?> getCurrentFix() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      return GpsFix.fromPosition(pos);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<GpsFix> watchFixes() {
    final LocationSettings settings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'قريبلك — التتبع المباشر نشط',
          notificationText: 'جاري بث موقعك لتتبع الطلبات الجارية',
          enableWakeLock: true,
        ),
      );
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 15,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    } else {
      settings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
      );
    }
    return Geolocator.getPositionStream(
      locationSettings: settings,
    ).map(GpsFix.fromPosition);
  }
}

final courierLocationAdapterProvider = Provider<CourierLocationAdapter>((ref) {
  return const GeolocatorLocationAdapter();
});

/// Platform-safe WakeLock abstraction so courier tests do not hit MissingPluginException.
abstract class CourierWakeLockAdapter {
  Future<void> enable();
  Future<void> disable();
}

class WakelockPlusAdapter implements CourierWakeLockAdapter {
  const WakelockPlusAdapter();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }
}

final courierWakeLockAdapterProvider = Provider<CourierWakeLockAdapter>((ref) {
  return const WakelockPlusAdapter();
});

final courierExpiryCheckIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// State of a courier's 24-hour GPS activation & live location stream.
@immutable
class CourierTrackingState {
  const CourierTrackingState({
    this.isTracking = false,
    this.isExpired = false,
    this.isActivating = false,
    this.rawPosition,
    this.effectivePosition,
    this.isWithinBounds = true,
    this.expiresAt,
    this.activeOrderIds = const [],
    this.errorMessage,
  });

  final bool isTracking;
  final bool isExpired;
  final bool isActivating;
  final LatLng? rawPosition;
  final LatLng? effectivePosition;
  final bool isWithinBounds;
  final DateTime? expiresAt;
  final List<String> activeOrderIds;
  final String? errorMessage;

  CourierTrackingState copyWith({
    bool? isTracking,
    bool? isExpired,
    bool? isActivating,
    LatLng? rawPosition,
    LatLng? effectivePosition,
    bool? isWithinBounds,
    DateTime? expiresAt,
    List<String>? activeOrderIds,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CourierTrackingState(
      isTracking: isTracking ?? this.isTracking,
      isExpired: isExpired ?? this.isExpired,
      isActivating: isActivating ?? this.isActivating,
      rawPosition: rawPosition ?? this.rawPosition,
      effectivePosition: effectivePosition ?? this.effectivePosition,
      isWithinBounds: isWithinBounds ?? this.isWithinBounds,
      expiresAt: expiresAt ?? this.expiresAt,
      activeOrderIds: activeOrderIds ?? this.activeOrderIds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages 24-hour courier GPS activation, New Assiut bounds clamping,
/// daily session registration (`POST /halan/users/start-session`), and
/// Socket.io `driver-online` / `sendLocation` / `driver-logout` streaming.
class CourierTrackingNotifier extends Notifier<CourierTrackingState> {
  static const String _expiryStorageKey = 'location_activation_expiry';

  StreamSubscription<GpsFix>? _streamSub;
  Timer? _expiryCheckTimer;
  SocketService? _socket;
  CourierWakeLockAdapter? _wakeLock;
  String? _userId;
  String? _userName;
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  CourierTrackingState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    final auth = ref.watch(
      authSessionProvider.select(
        (s) => (s.isAuthenticated, s.role, s.userId, s.name),
      ),
    );
    final socket = ref.read(socketServiceProvider);
    final wakeLock = ref.read(courierWakeLockAdapterProvider);
    _socket = socket;
    _wakeLock = wakeLock;
    _userId = auth.$3;
    _userName = auth.$4;

    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
      _expiryCheckTimer?.cancel();
      _expiryCheckTimer = null;
      _streamSub?.cancel();
      _streamSub = null;
      unawaited(wakeLock.disable());
    });

    if (auth.$2 != UserRole.partnerCourier || !auth.$1) {
      return const CourierTrackingState();
    }

    Future.microtask(() => _checkStoredActivation(generation));
    return const CourierTrackingState();
  }

  Future<void> _checkStoredActivation(int generation) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_isAlive(generation)) return;
      final rawExpiry = prefs.getString(_expiryStorageKey);
      if (rawExpiry == null) return;
      final expiryMs = int.tryParse(rawExpiry);
      if (expiryMs == null) return;

      final expiryDate = DateTime.fromMillisecondsSinceEpoch(expiryMs);
      if (DateTime.now().isBefore(expiryDate)) {
        await startTracking(silent: true);
      } else {
        state = state.copyWith(isExpired: true, isTracking: false);
      }
    } catch (_) {}
  }

  void setActiveOrderIds(Iterable<String> orderIds) {
    if (!_isAlive(_lifecycleGeneration)) return;
    final normalized = orderIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (!listEquals(state.activeOrderIds, normalized)) {
      state = state.copyWith(activeOrderIds: normalized);
    }
    _socket?.setActiveCourierOrderIds(normalized);
  }

  Future<bool> startTracking({bool silent = false}) async {
    final generation = _lifecycleGeneration;
    if (!_isAlive(generation)) return false;
    final adapter = ref.read(courierLocationAdapterProvider);

    state = state.copyWith(isActivating: !silent, clearError: true);

    try {
      final hasPermission = await adapter.ensurePermission();
      if (!_isAlive(generation)) return false;
      if (!hasPermission) {
        state = state.copyWith(
          isActivating: false,
          isTracking: false,
          errorMessage:
              'يرجى السماح بصلاحية الموقع وتفعيل GPS لاستقبال الطلبات.',
        );
        return false;
      }

      final quickFix = await adapter.getCurrentFix();
      if (!_isAlive(generation)) return false;

      if (quickFix != null) {
        await _applyFix(quickFix, refreshExpiry: true, generation: generation);
      }

      await _streamSub?.cancel();
      _streamSub = adapter.watchFixes().listen(
        (fix) {
          unawaited(
            _applyFix(fix, refreshExpiry: false, generation: generation)
                .catchError((_) {}),
          );
        },
        onError: (_) {
          if (_isAlive(generation) && quickFix == null) {
            state = state.copyWith(
              isActivating: false,
              isTracking: false,
              errorMessage:
                  'تعذر تنشيط الموقع بسرعة. تأكد من السماح بالموقع وجرّب مرة أخرى.',
            );
          }
        },
      );

      if (_userId != null && _userId!.isNotEmpty) {
        _socket?.emitDriverOnline(_userId!);
      }

      try {
        await ref.read(partnerRepositoryProvider).startDailySession();
      } catch (_) {
        // Daily session logging is non-fatal for GPS activation.
      }

      if (!_isAlive(generation)) return true;
      await _wakeLock?.enable();
      _startExpiryMonitor(generation);
      if (quickFix == null) {
        // Still wait briefly or mark active if stream has been granted
        final expiry = await _persist24HourExpiry();
        if (_isAlive(generation)) {
          state = state.copyWith(
            isTracking: true,
            isExpired: false,
            isActivating: false,
            expiresAt: expiry,
          );
        }
      }
      return true;
    } catch (_) {
      if (!_isAlive(generation)) return false;
      state = state.copyWith(
        isActivating: false,
        isTracking: false,
        errorMessage:
            'تعذر تنشيط الموقع بسرعة. تأكد من السماح بالموقع وجرّب مرة أخرى.',
      );
      return false;
    }
  }

  Future<void> _applyFix(
    GpsFix fix, {
    required bool refreshExpiry,
    int? generation,
  }) async {
    final activeGen = generation ?? _lifecycleGeneration;
    if (!_isAlive(activeGen)) return;

    final rawPoint = LatLng(fix.latitude, fix.longitude);
    final inBounds = isWithinNewAssiutBounds(fix.latitude, fix.longitude);
    final clamped = clampToNewAssiutBounds(fix.latitude, fix.longitude);

    DateTime? expiresAt = state.expiresAt;
    if (refreshExpiry || expiresAt == null) {
      expiresAt = await _persist24HourExpiry();
    }

    if (!_isAlive(activeGen)) return;
    state = state.copyWith(
      isTracking: true,
      isExpired: false,
      isActivating: false,
      rawPosition: rawPoint,
      effectivePosition: clamped,
      isWithinBounds: inBounds,
      expiresAt: expiresAt,
      clearError: true,
    );

    if (_userId != null && _userId!.isNotEmpty) {
      _socket?.setActiveCourierOrderIds(state.activeOrderIds);
      _socket?.emitDriverLocation(
        courierId: _userId!,
        orderId:
            state.activeOrderIds.isNotEmpty ? state.activeOrderIds.first : null,
        driverName: _userName,
        latitude: clamped.latitude,
        longitude: clamped.longitude,
        heading: fix.heading,
        speed: fix.speed,
        accuracy: fix.accuracy,
      );
    }
  }

  Future<DateTime> _persist24HourExpiry() async {
    final expiry = DateTime.now().add(const Duration(hours: 24));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _expiryStorageKey,
        expiry.millisecondsSinceEpoch.toString(),
      );
    } catch (_) {}
    return expiry;
  }

  void _startExpiryMonitor(int generation) {
    _expiryCheckTimer?.cancel();
    final interval = ref.read(courierExpiryCheckIntervalProvider);
    _expiryCheckTimer = Timer.periodic(interval, (_) {
      unawaited(_checkExpiryTick(generation));
    });
  }

  Future<void> _checkExpiryTick(int generation) async {
    if (!_isAlive(generation) || !state.isTracking) return;
    final expiresAt = state.expiresAt;
    if (expiresAt != null && !DateTime.now().isBefore(expiresAt)) {
      await stopTracking(emitLogout: true);
      if (_isAlive(generation)) {
        state = state.copyWith(isExpired: true, isTracking: false);
      }
    }
  }

  Future<void> stopTracking({bool emitLogout = false}) async {
    final generation = _lifecycleGeneration;
    _expiryCheckTimer?.cancel();
    _expiryCheckTimer = null;
    await _streamSub?.cancel();
    _streamSub = null;
    await _wakeLock?.disable();
    if (emitLogout && _userId != null && _userId!.isNotEmpty) {
      _socket?.emitDriverLogout(_userId!);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_expiryStorageKey);
    } catch (_) {}
    if (_isAlive(generation)) {
      state = state.copyWith(isTracking: false, isActivating: false);
    }
  }
}

final courierTrackingProvider =
    NotifierProvider<CourierTrackingNotifier, CourierTrackingState>(
  CourierTrackingNotifier.new,
);
