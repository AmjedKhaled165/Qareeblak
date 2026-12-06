import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/api_endpoints.dart';
import 'package:qareeblak_app/core/network/api_exceptions.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/notifications/push_notification_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/features/auth/data/google_auth_adapter.dart';
import 'package:qareeblak_app/features/auth/presentation/auth_controller.dart';

class _MemorySecureStorage extends SecureStorageService {
  final Map<String, String> _mem = {};

  @override
  Future<void> saveQareeblakToken(String token) async =>
      _mem['qareeblak_token'] = token;

  @override
  Future<String?> getQareeblakToken() async => _mem['qareeblak_token'];

  @override
  Future<void> saveHalanToken(String token) async =>
      _mem['halan_token'] = token;

  @override
  Future<String?> getHalanToken() async => _mem['halan_token'];

  @override
  Future<void> saveRefreshToken(String token) async =>
      _mem['refresh_token'] = token;

  @override
  Future<String?> getRefreshToken() async => _mem['refresh_token'];

  @override
  Future<void> saveCsrfToken(String token) async =>
      _mem['csrf_token'] = token;

  @override
  Future<String?> getCsrfToken() async => _mem['csrf_token'];

  @override
  Future<void> saveUserJson(String json) async => _mem['user_json'] = json;

  @override
  Future<String?> getUserJson() async => _mem['user_json'];

  @override
  Future<void> saveHalanUserJson(String json) async =>
      _mem['halan_user_json'] = json;

  @override
  Future<String?> getHalanUserJson() async => _mem['halan_user_json'];

  @override
  Future<void> clearQareeblakSession() async {
    _mem.remove('qareeblak_token');
    _mem.remove('user_json');
  }

  @override
  Future<void> clearHalanSession() async {
    _mem.remove('halan_token');
    _mem.remove('halan_user_json');
  }

  @override
  Future<void> clearAll() async => _mem.clear();
}

typedef _AdapterHandler = ResponseBody Function(RequestOptions options);

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);
  final _AdapterHandler handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }
}

ResponseBody _jsonBody(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

class _FakeGoogleAuthAdapter implements GoogleAuthAdapter {
  _FakeGoogleAuthAdapter({
    this.credentials,
    this.errorToThrow,
  });

  final GoogleAuthCredentials? credentials;
  final Object? errorToThrow;
  bool signedOut = false;

  @override
  Future<GoogleAuthCredentials?> signIn() async {
    if (errorToThrow != null) throw errorToThrow!;
    return credentials;
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

class _FakePushMessagingAdapter implements PushMessagingAdapter {
  _FakePushMessagingAdapter({
    this.supported = true,
    this.initialToken = 'fcm-token-initial-1234567890',
    this.initialLaunchData,
  });

  final bool supported;
  final String? initialToken;
  final Map<String, dynamic>? initialLaunchData;

  final StreamController<String> tokenRefreshCtrl =
      StreamController<String>.broadcast();
  final StreamController<PushMessagePayload> foregroundCtrl =
      StreamController<PushMessagePayload>.broadcast();
  final StreamController<Map<String, dynamic>> openedAppCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  bool localInitialized = false;
  bool permissionsRequested = false;
  final List<PushMessagePayload> shownLocal = [];
  void Function(Map<String, dynamic> data)? _onTapCallback;

  @override
  bool get isSupported => supported;

  @override
  String get platformName => 'android';

  @override
  Future<bool> initializeLocalNotifications(
    void Function(Map<String, dynamic> data) onTap,
  ) async {
    localInitialized = true;
    _onTapCallback = onTap;
    return true;
  }

  @override
  Future<bool> requestPermissions() async {
    permissionsRequested = true;
    return true;
  }

  @override
  Future<String?> getToken() async => initialToken;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshCtrl.stream;

  @override
  Stream<PushMessagePayload> get onForegroundMessage => foregroundCtrl.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => openedAppCtrl.stream;

  @override
  Future<Map<String, dynamic>?> getInitialMessageData() async =>
      initialLaunchData;

  @override
  Future<void> showLocalNotification(PushMessagePayload message) async {
    shownLocal.add(message);
  }

  void simulateLocalTap(Map<String, dynamic> data) => _onTapCallback?.call(data);

  Future<void> dispose() async {
    await tokenRefreshCtrl.close();
    await foregroundCtrl.close();
    await openedAppCtrl.close();
  }
}

class _SignedInCustomerAuthNotifier extends AuthSessionNotifier {
  @override
  AuthSessionState build() => const AuthSessionState(
        isInitialized: true,
        isAuthenticated: true,
        role: UserRole.customer,
        userId: 'enc_u_42',
        displayId: '42',
        name: 'عمر أحمد',
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 3A Firebase Google Sign-In (3.1)', () {
    test('AuthController.googleSignIn sends real firebaseIdToken without isDevMock and hydrates session', () async {
      final storage = _MemorySecureStorage();
      await storage.saveCsrfToken('csrf-test');
      Map<String, dynamic>? capturedBody;

      final dioClient = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );
      dioClient.dio.httpClientAdapter = _MockAdapter((options) {
        if (options.path == ApiEndpoints.googleSync &&
            options.method == 'POST') {
          capturedBody = Map<String, dynamic>.from(options.data as Map);
          return _jsonBody({
            'success': true,
            'token': 'jwt-google-real-token',
            'refreshToken': 'refresh-google-token',
            'phoneRequired': true,
            'user': {
              'id': 'enc_u_99',
              'display_id': 99,
              'name': 'سارة محمود',
              'email': 'sara@gmail.com',
              'type': 'customer',
              'phone': null,
            },
          });
        }
        return _jsonBody({});
      });

      final fakeGoogle = _FakeGoogleAuthAdapter(
        credentials: const GoogleAuthCredentials(
          email: 'sara@gmail.com',
          firebaseIdToken: 'firebase-id-token-real-abc',
          name: 'سارة محمود',
          googleUid: 'uid-google-99',
          avatar: 'https://example.com/avatar.png',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          dioClientProvider.overrideWithValue(dioClient),
          googleAuthAdapterProvider.overrideWithValue(fakeGoogle),
        ],
      );
      addTearDown(container.dispose);

      final result =
          await container.read(authControllerProvider.notifier).googleSignIn();

      expect(result.success, isTrue);
      expect(result.phoneRequired, isTrue);
      expect(capturedBody, isNotNull);
      expect(capturedBody!['email'], 'sara@gmail.com');
      expect(capturedBody!['firebaseIdToken'], 'firebase-id-token-real-abc');
      expect(capturedBody!.containsKey('isDevMock'), isFalse);

      final session = container.read(authSessionProvider);
      expect(session.isAuthenticated, isTrue);
      expect(session.needsPhoneCompletion, isTrue);
      expect(await storage.getQareeblakToken(), 'jwt-google-real-token');
      expect(await storage.getRefreshToken(), 'refresh-google-token');
    });

    test('AuthController.googleSignIn handles user cancellation cleanly', () async {
      final storage = _MemorySecureStorage();
      final dioClient = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );
      final fakeGoogle = _FakeGoogleAuthAdapter(credentials: null);

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          dioClientProvider.overrideWithValue(dioClient),
          googleAuthAdapterProvider.overrideWithValue(fakeGoogle),
        ],
      );
      addTearDown(container.dispose);

      final result =
          await container.read(authControllerProvider.notifier).googleSignIn();

      expect(result.success, isFalse);
      expect(result.error, contains('إلغاء'));
      expect(container.read(authControllerProvider).isLoading, isFalse);
    });

    test('AuthController.googleSignIn surfaces ApiException errors cleanly', () async {
      final storage = _MemorySecureStorage();
      final dioClient = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );
      final fakeGoogle = _FakeGoogleAuthAdapter(
        errorToThrow: const ApiException(message: 'خدمة Google غير مهيأة'),
      );

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          dioClientProvider.overrideWithValue(dioClient),
          googleAuthAdapterProvider.overrideWithValue(fakeGoogle),
        ],
      );
      addTearDown(container.dispose);

      final result =
          await container.read(authControllerProvider.notifier).googleSignIn();

      expect(result.success, isFalse);
      expect(result.error, 'خدمة Google غير مهيأة');
      expect(container.read(authControllerProvider).error, 'خدمة Google غير مهيأة');
    });
  });

  group('Phase 3A FCM Push Notifications & Deep-Link Validation (3.2)', () {
    test('isSafeInternalRoute & resolvePushDeepLink reject external/malformed routes', () {
      expect(isSafeInternalRoute('/wheel'), isTrue);
      expect(isSafeInternalRoute('/track/enc_order_1'), isTrue);
      expect(isSafeInternalRoute('/partner/orders/909'), isTrue);
      expect(isSafeInternalRoute('https://evil.example/phish'), isFalse);
      expect(isSafeInternalRoute('//evil.example/phish'), isFalse);
      expect(isSafeInternalRoute('javascript:alert(1)'), isFalse);
      expect(isSafeInternalRoute('/admin/../etc/passwd'), isFalse);
      expect(isSafeInternalRoute('/unlisted-external-path'), isFalse);

      expect(
        resolvePushDeepLink({'route': 'https://evil.example'}),
        isNull,
      );
      expect(
        resolvePushDeepLink({'route': '//evil.example'}),
        isNull,
      );
      expect(
        resolvePushDeepLink({'route': '/chat/501'}),
        '/chat/501',
      );
    });

    test('PushNotificationService registers FCM token, refreshes token, shows foreground notifications & unregisters on logout', () async {
      final storage = _MemorySecureStorage();
      await storage.saveCsrfToken('csrf-test');
      final recordedRequests = <(String, String, Map<String, dynamic>?)>[];
      final dioClient = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );
      dioClient.dio.httpClientAdapter = _MockAdapter((options) {
        final data = options.data is Map
            ? Map<String, dynamic>.from(options.data as Map)
            : null;
        recordedRequests.add((options.method, options.path, data));
        return _jsonBody({'success': true});
      });

      final fakeAdapter = _FakePushMessagingAdapter(
        supported: true,
        initialToken: 'fcm-device-token-initial',
      );

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          dioClientProvider.overrideWithValue(dioClient),
          authSessionProvider.overrideWith(_SignedInCustomerAuthNotifier.new),
          pushMessagingAdapterProvider.overrideWithValue(fakeAdapter),
        ],
      );
      addTearDown(() async {
        await fakeAdapter.dispose();
        container.dispose();
      });

      final notifier = container.read(pushNotificationServiceProvider.notifier);
      await notifier.initializeSafely();

      expect(fakeAdapter.localInitialized, isTrue);
      expect(fakeAdapter.permissionsRequested, isTrue);
      final status = container.read(pushNotificationServiceProvider);
      expect(status.isInitialized, isTrue);
      expect(status.isFirebaseConfigured, isTrue);
      expect(status.deviceToken, 'fcm-device-token-initial');

      // Initial FCM token uploaded to POST /api/push/fcm-token
      expect(
        recordedRequests.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == ApiEndpoints.pushFcmToken &&
              r.$3?['token'] == 'fcm-device-token-initial' &&
              r.$3?['platform'] == 'android',
        ),
        isTrue,
      );

      // Foreground FCM triggers local notification banner
      fakeAdapter.foregroundCtrl.add(
        const PushMessagePayload(
          id: 55,
          title: 'رسالة جديدة',
          body: 'لديك رد من الصيدلية',
          data: {'type': 'chat_alert', 'referenceId': '501'},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeAdapter.shownLocal.length, 1);
      expect(fakeAdapter.shownLocal.first.title, 'رسالة جديدة');

      // Token refresh triggers new POST /api/push/fcm-token
      fakeAdapter.tokenRefreshCtrl.add('fcm-device-token-refreshed');
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(
        recordedRequests.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == ApiEndpoints.pushFcmToken &&
              r.$3?['token'] == 'fcm-device-token-refreshed',
        ),
        isTrue,
      );

      // Unregister triggers DELETE /api/push/fcm-token and clears state
      await notifier.unregisterDeviceToken();
      expect(
        recordedRequests.any(
          (r) =>
              r.$1 == 'DELETE' &&
              r.$2 == ApiEndpoints.pushFcmToken &&
              r.$3?['token'] == 'fcm-device-token-refreshed',
        ),
        isTrue,
      );
      expect(
        container.read(pushNotificationServiceProvider).deviceToken,
        isNull,
      );
    });

    testWidgets('PushNotificationService routes background/terminated notification taps through GoRouter', (tester) async {
      final storage = _MemorySecureStorage();
      final dioClient = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );
      dioClient.dio.httpClientAdapter = _MockAdapter((_) => _jsonBody({'success': true}));

      final fakeAdapter = _FakePushMessagingAdapter(
        supported: true,
        initialLaunchData: const {'type': 'chat_alert', 'consultationId': '777'},
      );

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('home-page')),
          ),
          GoRoute(
            path: '/chat/:id',
            builder: (_, state) => Scaffold(
              body: Text('chat-${state.pathParameters['id']}'),
            ),
          ),
          GoRoute(
            path: '/wheel',
            builder: (_, _) => const Scaffold(body: Text('wheel-page')),
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          dioClientProvider.overrideWithValue(dioClient),
          pushMessagingAdapterProvider.overrideWithValue(fakeAdapter),
        ],
      );
      addTearDown(() async {
        await fakeAdapter.dispose();
        container.dispose();
        router.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Initialize before router attached -> queues initialLaunchData tap
      final pushNotifier =
          container.read(pushNotificationServiceProvider.notifier);
      await pushNotifier.initializeSafely();
      pushNotifier.attachRouter(router);
      await tester.pumpAndSettle();
      expect(find.text('chat-777'), findsOneWidget);

      // Simulate local notification tap while app running
      fakeAdapter.simulateLocalTap(const {'route': '/wheel'});
      await tester.pumpAndSettle();
      expect(find.text('wheel-page'), findsOneWidget);
    });
  });
}
