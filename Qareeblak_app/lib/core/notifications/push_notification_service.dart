import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/notifications/domain/notification_model.dart';
import '../auth/auth_session_provider.dart';
import '../auth/user_role.dart';
import '../firebase/firebase_bootstrap.dart';
import '../network/api_endpoints.dart';
import '../network/dio_client.dart';
import '../router/app_routes.dart';

const String kPushHighImportanceChannelId = 'qareeblak_high_importance';
const String kPushHighImportanceChannelName = 'إشعارات قريبلك';
const String kPushHighImportanceChannelDesc =
    'تنبيهات الطلبات والمحادثات والتوصيل المباشر';

const Set<String> _kAllowedDeepLinkPrefixes = {
  '/explore',
  '/track',
  '/wheel',
  '/profile',
  '/login',
  '/complete-phone',
  '/join',
  '/craftsmen',
  '/housing',
  '/provider',
  '/chat',
  '/privacy',
  '/terms',
  '/provider-dashboard',
  '/partner',
  '/admin',
};

/// Top-level background handler registered in `main.dart` when Firebase is ready.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await initializeFirebaseSafely();
}

/// Validates internal navigation routes coming from push notification payloads.
@visibleForTesting
bool isSafeInternalRoute(String? rawRoute) {
  if (rawRoute == null) return false;
  final route = rawRoute.trim();
  if (route.isEmpty ||
      !route.startsWith('/') ||
      route.startsWith('//') ||
      route.contains('..') ||
      route.contains('\\') ||
      RegExp(r'[\x00-\x1F\x7F]').hasMatch(route)) {
    return false;
  }

  final parsed = Uri.tryParse(route);
  if (parsed == null || parsed.hasScheme || parsed.hasAuthority) return false;
  final path = parsed.path;
  if (path == '/') return true;

  for (final prefix in _kAllowedDeepLinkPrefixes) {
    if (path == prefix || path.startsWith('$prefix/')) {
      return true;
    }
  }
  return false;
}

/// Pure deep-link resolver mapping push notification payloads to internal routes.
String? resolvePushDeepLink(
  Map<String, dynamic> data, {
  UserRole? currentRole,
}) {
  final rawRoute = data['route']?.toString().trim();
  if (isSafeInternalRoute(rawRoute)) {
    return rawRoute;
  }

  final type = (data['type'] ?? 'info').toString().trim();
  final targetRole = (data['targetRole'] ?? data['role'] ?? '')
      .toString()
      .trim()
      .toLowerCase();
  final halanOrderId =
      (data['halanOrderId'] ?? data['halan_order_id'])?.toString().trim();
  final refId = (data['referenceId'] ??
          data['reference_id'] ??
          data['consultationId'] ??
          data['orderId'] ??
          data['bookingId'])
      ?.toString()
      .trim();

  if (targetRole == 'partner' &&
      halanOrderId != null &&
      halanOrderId.isNotEmpty) {
    final path = AppRoutes.partnerOrderDetailPath(halanOrderId);
    return isSafeInternalRoute(path) ? path : null;
  }
  if (targetRole == 'provider') {
    return AppRoutes.providerDashboard;
  }

  final model = NotificationModel(
    id: 0,
    userId: '',
    title: '',
    message: '',
    type: type,
    referenceId: refId,
    createdAt: DateTime.now(),
  );
  final resolved = model.resolveRoutePath(role: currentRole);
  return isSafeInternalRoute(resolved) ? resolved : null;
}

@immutable
class PushMessagePayload {
  const PushMessagePayload({
    this.id = 0,
    required this.title,
    required this.body,
    this.data = const {},
  });

  final int id;
  final String title;
  final String body;
  final Map<String, dynamic> data;
}

abstract class PushMessagingAdapter {
  bool get isSupported;
  String get platformName;

  Future<bool> initializeLocalNotifications(
    void Function(Map<String, dynamic> data) onTap,
  );
  Future<bool> requestPermissions();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Stream<PushMessagePayload> get onForegroundMessage;
  Stream<Map<String, dynamic>> get onMessageOpenedApp;
  Future<Map<String, dynamic>?> getInitialMessageData();
  Future<void> showLocalNotification(PushMessagePayload message);
}

class FirebasePushMessagingAdapter implements PushMessagingAdapter {
  FirebasePushMessagingAdapter();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _localInitialized = false;

  @override
  bool get isSupported => !kIsWeb && isFirebaseInitialized;

  @override
  String get platformName {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return 'ios';
      default:
        return 'android';
    }
  }

  @override
  Future<bool> initializeLocalNotifications(
    void Function(Map<String, dynamic> data) onTap,
  ) async {
    if (_localInitialized) return true;
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _localNotifications.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (details) {
          final rawPayload = details.payload;
          if (rawPayload == null || rawPayload.trim().isEmpty) return;
          try {
            final decoded = jsonDecode(rawPayload);
            if (decoded is Map) {
              onTap(Map<String, dynamic>.from(decoded));
            }
          } catch (_) {}
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          kPushHighImportanceChannelId,
          kPushHighImportanceChannelName,
          description: kPushHighImportanceChannelDesc,
          importance: Importance.max,
        ),
      );

      _localInitialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    try {
      final fbSettings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      return fbSettings.authorizationStatus ==
              AuthorizationStatus.authorized ||
          fbSettings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> getToken() async {
    try {
      final completer = Completer<String?>();
      final sub = FirebaseMessaging.instance.onRegistered.listen((token) {
        if (!completer.isCompleted && token.trim().isNotEmpty) {
          completer.complete(token.trim());
        }
      });
      try {
        await FirebaseMessaging.instance.register();
        return await completer.future.timeout(
          const Duration(seconds: 6),
          onTimeout: () => null,
        );
      } finally {
        await sub.cancel();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<String> get onTokenRefresh => FirebaseMessaging.instance.onRegistered;

  @override
  Stream<PushMessagePayload> get onForegroundMessage {
    return FirebaseMessaging.onMessage.map((msg) {
      final title =
          msg.notification?.title ?? msg.data['title']?.toString() ?? 'قريبلك';
      final body =
          msg.notification?.body ?? msg.data['body']?.toString() ?? '';
      return PushMessagePayload(
        id: msg.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
        title: title,
        body: body,
        data: Map<String, dynamic>.from(msg.data),
      );
    });
  }

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp {
    return FirebaseMessaging.onMessageOpenedApp
        .map((msg) => Map<String, dynamic>.from(msg.data));
  }

  @override
  Future<Map<String, dynamic>?> getInitialMessageData() async {
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        return Map<String, dynamic>.from(initial.data);
      }
      final launch = await _localNotifications.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true &&
          payload != null &&
          payload.trim().isNotEmpty) {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> showLocalNotification(PushMessagePayload message) async {
    if (!_localInitialized) return;
    if (message.title.trim().isEmpty && message.body.trim().isEmpty) return;
    try {
      await _localNotifications.show(
        id: message.id & 0x7FFFFFFF,
        title: message.title,
        body: message.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            kPushHighImportanceChannelId,
            kPushHighImportanceChannelName,
            channelDescription: kPushHighImportanceChannelDesc,
            importance: Importance.max,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (_) {}
  }
}

final pushMessagingAdapterProvider = Provider<PushMessagingAdapter>((ref) {
  return FirebasePushMessagingAdapter();
});

@immutable
class PushBridgeStatus {
  const PushBridgeStatus({
    this.isInitialized = false,
    this.isFirebaseConfigured = false,
    this.statusMessage = 'في انتظار تهيئة الإشعارات الفورية',
    this.deviceToken,
    this.clearDeviceToken = false,
  });

  final bool isInitialized;
  final bool isFirebaseConfigured;
  final String statusMessage;
  final String? deviceToken;
  final bool clearDeviceToken;

  PushBridgeStatus copyWith({
    bool? isInitialized,
    bool? isFirebaseConfigured,
    String? statusMessage,
    String? deviceToken,
    bool clearDeviceToken = false,
  }) {
    return PushBridgeStatus(
      isInitialized: isInitialized ?? this.isInitialized,
      isFirebaseConfigured: isFirebaseConfigured ?? this.isFirebaseConfigured,
      statusMessage: statusMessage ?? this.statusMessage,
      deviceToken:
          clearDeviceToken ? null : (deviceToken ?? this.deviceToken),
    );
  }
}

class PushNotificationService extends Notifier<PushBridgeStatus> {
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<PushMessagePayload>? _foregroundSub;
  StreamSubscription<Map<String, dynamic>>? _openedAppSub;
  GoRouter? _router;
  Map<String, dynamic>? _pendingTapPayload;
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  PushBridgeStatus build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
      _tokenRefreshSub?.cancel();
      _foregroundSub?.cancel();
      _openedAppSub?.cancel();
    });
    return const PushBridgeStatus();
  }

  /// Attaches the active [GoRouter] and replays any pending terminated-app tap.
  void attachRouter(GoRouter router) {
    _router = router;
    final pending = _pendingTapPayload;
    if (pending != null) {
      _pendingTapPayload = null;
      handleNotificationTap(pending, router);
    }
  }

  /// Initializes native FCM & local notifications safely; falls back cleanly
  /// when Firebase config (`google-services.json` / `GoogleService-Info.plist`) is absent.
  Future<void> initializeSafely() async {
    final generation = _lifecycleGeneration;
    final adapter = ref.read(pushMessagingAdapterProvider);
    if (!adapter.isSupported) {
      state = state.copyWith(
        isInitialized: true,
        isFirebaseConfigured: false,
        statusMessage:
            'تم التهيئة في الوضع الآمن (إشعارات Socket الفورية نشطة)',
      );
      return;
    }

    try {
      await adapter.initializeLocalNotifications(_onNotificationSelected);
      await adapter.requestPermissions();

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = adapter.onTokenRefresh.listen((newToken) {
        if (!_isAlive(generation) || newToken.trim().isEmpty) return;
        state = state.copyWith(deviceToken: newToken.trim());
        unawaited(syncCurrentTokenWithBackend());
      });

      await _foregroundSub?.cancel();
      _foregroundSub = adapter.onForegroundMessage.listen((msg) {
        if (!_isAlive(generation)) return;
        unawaited(adapter.showLocalNotification(msg));
      });

      await _openedAppSub?.cancel();
      _openedAppSub = adapter.onMessageOpenedApp.listen(_onNotificationSelected);

      final initialData = await adapter.getInitialMessageData();
      if (initialData != null && _isAlive(generation)) {
        _onNotificationSelected(initialData);
      }

      final token = await adapter.getToken();
      if (!_isAlive(generation)) return;

      final cleanToken = token?.trim();
      state = state.copyWith(
        isInitialized: true,
        isFirebaseConfigured: true,
        deviceToken: cleanToken != null && cleanToken.isNotEmpty ? cleanToken : null,
        statusMessage: 'تم تفعيل الإشعارات الفورية (FCM) بنجاح',
      );

      if (cleanToken != null && cleanToken.isNotEmpty) {
        await syncCurrentTokenWithBackend();
      }
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isInitialized: true,
        isFirebaseConfigured: false,
        statusMessage:
            'تم التهيئة في الوضع الآمن (إشعارات Socket الفورية نشطة)',
      );
    }
  }

  void _onNotificationSelected(Map<String, dynamic> data) {
    final router = _router;
    if (router != null) {
      handleNotificationTap(data, router);
    } else {
      _pendingTapPayload = Map<String, dynamic>.from(data);
    }
  }

  /// Syncs the current FCM device token with `POST /api/push/fcm-token` if authenticated.
  Future<void> syncCurrentTokenWithBackend() async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) return;

    var token = state.deviceToken;
    if (token == null || token.trim().isEmpty) {
      final adapter = ref.read(pushMessagingAdapterProvider);
      if (adapter.isSupported) {
        token = (await adapter.getToken())?.trim();
      }
    }
    if (token != null && token.trim().isNotEmpty) {
      await registerDeviceToken(token.trim());
    }
  }

  Future<bool> registerDeviceToken(
    String token, {
    String? platform,
  }) async {
    final generation = _lifecycleGeneration;
    final cleaned = token.trim();
    if (cleaned.isEmpty) return false;
    final resolvedPlatform =
        platform ?? ref.read(pushMessagingAdapterProvider).platformName;
    try {
      await ref.read(dioClientProvider).request<Map<String, dynamic>>(
        ApiEndpoints.pushFcmToken,
        method: 'POST',
        data: {
          'token': cleaned,
          'platform': resolvedPlatform,
        },
      );
      if (_isAlive(generation)) {
        state = state.copyWith(
          isFirebaseConfigured: true,
          deviceToken: cleaned,
          statusMessage: 'تم تسجيل الجهاز لاستقبال الإشعارات الفورية',
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> unregisterDeviceToken([String? token]) async {
    final generation = _lifecycleGeneration;
    final t = (token ?? state.deviceToken)?.trim();
    if (t == null || t.isEmpty) return;
    try {
      await ref.read(dioClientProvider).request<Map<String, dynamic>>(
        ApiEndpoints.pushFcmToken,
        method: 'DELETE',
        data: {'token': t},
      );
    } catch (_) {}
    if (_isAlive(generation)) {
      state = state.copyWith(clearDeviceToken: true);
    }
  }

  /// Resolves a push payload and navigates cleanly using [router].
  bool handleNotificationTap(Map<String, dynamic> payload, GoRouter router) {
    final role = ref.read(authSessionProvider).role;
    final target = resolvePushDeepLink(payload, currentRole: role);
    if (target == null || target.isEmpty) return false;
    router.push(target);
    return true;
  }
}

final pushNotificationServiceProvider =
    NotifierProvider<PushNotificationService, PushBridgeStatus>(
  PushNotificationService.new,
);
