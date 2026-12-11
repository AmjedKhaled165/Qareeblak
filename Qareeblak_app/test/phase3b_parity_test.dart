import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/config/env_config.dart';
import 'package:qareeblak_app/core/network/api_exceptions.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/notifications/push_notification_service.dart';
import 'package:qareeblak_app/core/router/app_routes.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/admin/data/admin_repository.dart';
import 'package:qareeblak_app/features/admin/domain/admin_models.dart';
import 'package:qareeblak_app/features/admin/presentation/audit/admin_audit_log_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/catalog/admin_catalog_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/orders/admin_order_details_sheet.dart';
import 'package:qareeblak_app/features/admin/presentation/orders/admin_orders_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/settings/admin_settings_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/shell/admin_security_gate_provider.dart';
import 'package:qareeblak_app/features/admin/presentation/wheel/admin_wheel_screen.dart';
import 'package:qareeblak_app/features/auth/data/auth_repository.dart';
import 'package:qareeblak_app/features/auth/domain/auth_models.dart';
import 'package:qareeblak_app/features/auth/presentation/user_login_screen.dart';
import 'package:qareeblak_app/features/cart/data/cart_bookings_repository.dart';
import 'package:qareeblak_app/features/cart/domain/cart_models.dart';
import 'package:qareeblak_app/features/cart/presentation/cart_provider.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/booking_modals/playgrounds_booking_modal.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/cart_modal.dart';
import 'package:qareeblak_app/features/chat/data/chat_repository.dart';
import 'package:qareeblak_app/features/chat/domain/chat_models.dart';
import 'package:qareeblak_app/features/explore/data/providers_repository.dart';
import 'package:qareeblak_app/features/explore/domain/category_utils.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/partner/data/partner_repository.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/provider_dashboard/data/provider_dashboard_repository.dart';
import 'package:qareeblak_app/features/provider_dashboard/domain/provider_dashboard_models.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/provider_dashboard_provider.dart';
import 'package:qareeblak_app/features/wheel/domain/wheel_models.dart';
import 'package:qareeblak_app/features/wheel/presentation/wheel_providers.dart';

class _StubSessionNotifier extends AuthSessionNotifier {
  _StubSessionNotifier(this._state);
  final AuthSessionState _state;

  @override
  AuthSessionState build() => _state;
}

class _VerifiedGate extends AdminSecurityGateNotifier {
  @override
  AdminSecurityGateState build() => const AdminSecurityGateState(
        isInitialized: true,
        isVerified: true,
      );
}

class _FakeSocket extends SocketService {
  @override
  void on(String event, void Function(dynamic data) handler) {}
  @override
  void off(String event, [void Function(dynamic data)? handler]) {}
  @override
  void emitPharmacistOnline(String consultationId) {}
  @override
  void emitPharmacistOffline(String consultationId) {}
}

class _FakeDio extends DioClient {
  _FakeDio()
      : super(
          storage: SecureStorageService(),
          onSessionExpired: () async {},
        );
}

class _ParityProviderDashboardRepo extends ProviderDashboardRepository {
  _ParityProviderDashboardRepo({
    required this.provider,
    required this.bookings,
  }) : super(_FakeDio());

  final ProviderModel provider;
  final List<ProviderBookingModel> bookings;

  int createdHalanCount = 0;
  int publishedHalanCount = 0;
  int notificationsSent = 0;
  String? lastHalanStatus;

  @override
  Future<ProviderModel?> getProviderByEmail(String email) async => provider;

  @override
  Future<ProviderModel?> getProviderById(String id) async => provider;

  @override
  Future<ProviderBookingsPage> getProviderBookings(
    String providerId, {
    int page = 1,
    int limit = 15,
    String? lastId,
  }) async =>
      ProviderBookingsPage(bookings: bookings);

  @override
  Future<List<ServiceItemModel>> getProviderServices(String providerId) async =>
      const [];

  @override
  Future<void> updateBookingStatus(
    String bookingId,
    String status, {
    double? price,
  }) async {}

  @override
  Future<List<HalanOrderItem>> fetchLiveHalanItems({
    String? halanOrderId,
    required String bookingId,
  }) async =>
      const [HalanOrderItem(name: 'شاورما', price: 80, quantity: 2)];

  @override
  Future<String?> createHalanOrderForBooking(Map<String, dynamic> payload) async {
    createdHalanCount++;
    return '901';
  }

  @override
  Future<void> linkBookingHalanOrder(
    String bookingId,
    String halanOrderId,
  ) async {}

  @override
  Future<void> updateHalanOrderStatus(
    String halanOrderId,
    String status,
  ) async {
    lastHalanStatus = status;
  }

  @override
  Future<void> publishHalanOrder(String halanOrderId) async {
    publishedHalanCount++;
  }

  @override
  Future<void> sendCustomerNotification({
    required String userId,
    required String message,
    required String type,
    String? relatedId,
  }) async {
    notificationsSent++;
  }
}

class _StubChatRepo extends ChatRepository {
  _StubChatRepo() : super(_FakeDio());

  @override
  Future<List<ConsultationModel>> getProviderConsultations(
    String providerId, {
    String? status,
    int limit = 20,
    int? lastId,
  }) async =>
      const [];
}

class _NotFoundAuthRepo extends AuthRepository {
  _NotFoundAuthRepo(AuthSessionNotifier session)
      : super(
          client: _FakeDio(),
          storage: SecureStorageService(),
          sessionNotifier: session,
        );

  @override
  Future<AuthResult> login({
    required String identifier,
    required String password,
  }) async {
    throw const ApiException(
      message: 'هذا البريد غير مسجل',
      statusCode: 404,
      errorCode: 'NOT_FOUND',
    );
  }
}

class _StubCartRepo extends CartBookingsRepository {
  _StubCartRepo() : super(_FakeDio());

  @override
  Future<CheckoutResult> checkout({
    String? userId,
    required List<CartItemModel> items,
    required String area,
    required String details,
    required String phone,
    int? userPrizeId,
    required String idempotencyKey,
  }) async =>
      const CheckoutResult(
        orderIds: ['777'],
        trackingCode: 'QR-777',
      );
}

class _StubWheelPrizesNotifier extends MyPrizesNotifier {
  @override
  Future<List<WheelPrizeModel>> build() async => const [];
}

class _ParityAdminRepo extends AdminRepository {
  _ParityAdminRepo() : super(_FakeDio());

  @override
  Future<AdminOrdersPage> getOrders({
    String? lastId,
    int? page,
    int limit = 25,
    String? type,
    String? status,
    String? search,
    String? dateFrom,
    String? dateTo,
  }) async =>
      AdminOrdersPage(
        orders: [
          AdminOrderModel(
            id: '501',
            displayId: 'ORD-501',
            orderNumber: 'ORD-501',
            customerName: 'عميل 1',
            customerPhone: '01000000001',
            status: 'pending',
            price: 150,
            deliveryFee: 20,
            createdAt: DateTime(2026, 12, 1, 10),
          ),
        ],
      );

  @override
  Future<AdminOrderModel> getOrderById(String id) async => AdminOrderModel(
        id: id,
        displayId: 'EX-$id',
        orderNumber: 'EX-$id',
        customerName: 'عميل خدمات',
        customerPhone: '01012345678',
        status: 'pending',
        orderType: 'extra_service',
        source: 'qareeblak_extra_service',
        createdAt: DateTime(2026, 12, 1, 12),
      );

  @override
  Future<List<AvailableCourierModel>> getAvailableCouriers() async => const [];

  @override
  Future<List<AdminWheelPrizeModel>> getWheelPrizes() async => [
        const AdminWheelPrizeModel(
          id: 'p1',
          name: 'خصم 15%',
          prizeType: 'discount_percent',
          prizeValue: 15,
          probability: 50,
          maxUses: 25,
        ),
      ];

  @override
  Future<AdminAuditLogsPage> getAuditLogsPage({
    int page = 1,
    int limit = 30,
    String? action,
    String? userId,
    String? dateFrom,
  }) async =>
      const AdminAuditLogsPage();

  @override
  Future<WhatsAppStatusModel> getWhatsAppStatus() async =>
      const WhatsAppStatusModel(connected: true, state: 'open');

  @override
  Future<ServerHealthResult> checkServerHealth() async =>
      const ServerHealthResult(ok: true, message: 'OK', latencyMs: 12);

  @override
  Future<List<Map<String, dynamic>>> getCatalogCategories() async => const [];
}

class _StubPartnerRepo extends PartnerRepository {
  _StubPartnerRepo() : super(_FakeDio());

  @override
  Future<List<HalanProductModel>> getProducts() async => const [];
}

class _StubProvidersRepo extends ProvidersRepository {
  _StubProvidersRepo() : super(_FakeDio());

  @override
  Future<ProvidersPageResponse> getProviders({
    String? lastId,
    double? lastRating,
    String? category,
    int limit = 50,
  }) async =>
      const ProvidersPageResponse(providers: []);
}

class _StubNotificationsRepo extends NotificationsRepository {
  _StubNotificationsRepo() : super(_FakeDio());

  @override
  Future<List<NotificationModel>> getNotifications({bool unreadOnly = false}) async =>
      const [];
  @override
  Future<int> getUnreadCount() async => 0;
}

Widget _wrapRtl(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    overrides: [
      socketServiceProvider.overrideWithValue(_FakeSocket()),
      notificationsRepositoryProvider.overrideWithValue(_StubNotificationsRepo()),
      ...overrides,
    ],
    child: MaterialApp(
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Phase 3B OAuth & Domain Parity Unit Tests', () {
    test('EnvConfig.googleServerClientId defaults to qareeblak-assiut Web Client ID', () {
      expect(
        EnvConfig.googleServerClientId,
        '54198206863-ev69u4ednckg6m99gm75o6rhq6ls2r0m.apps.googleusercontent.com',
      );
    });

    test('ProviderDashboardStats excludes pending/cancelled and ServiceMutationPayload supports isActive', () {
      final stats = ProviderDashboardStats.compute(
        provider: const ProviderModel(
          id: '10',
          name: 'مطعم النيل',
          category: 'مطاعم',
          location: 'الحي الأول',
        ),
        bookings: const [
          ProviderBookingModel(
            id: '1',
            userName: 'أ',
            serviceName: 'س1',
            providerName: 'م',
            status: 'pending',
            price: 500,
          ),
          ProviderBookingModel(
            id: '2',
            userName: 'ب',
            serviceName: 'س2',
            providerName: 'م',
            status: 'pending_appointment',
            price: 300,
          ),
          ProviderBookingModel(
            id: '3',
            userName: 'ج',
            serviceName: 'س3',
            providerName: 'م',
            status: 'confirmed',
            price: 120,
          ),
          ProviderBookingModel(
            id: '4',
            userName: 'د',
            serviceName: 'س4',
            providerName: 'م',
            status: 'completed',
            price: 80,
          ),
          ProviderBookingModel(
            id: '5',
            userName: 'ه',
            serviceName: 'س5',
            providerName: 'م',
            status: 'cancelled',
            price: 999,
          ),
        ],
        services: const [],
        unreadChatsCount: 0,
      );
      expect(stats.estimatedRevenue, 200);
      expect(stats.pendingOrders, 2);

      const pendingProviderOrder = ProviderBookingModel(
        id: '6',
        userName: 'و',
        serviceName: 'طلب',
        providerName: 'م',
        status: 'pending',
        isProviderInitiated: true,
      );
      final confirmedProviderOrder = pendingProviderOrder.copyWith(status: 'confirmed');
      final deliveringProviderOrder = pendingProviderOrder.copyWith(status: 'delivering');
      expect(pendingProviderOrder.canEditProviderOrder, isTrue);
      expect(confirmedProviderOrder.canEditProviderOrder, isTrue);
      expect(deliveringProviderOrder.canEditProviderOrder, isFalse);

      const availPayload = ServiceMutationPayload(
        providerId: '10',
        name: '__AVAILABILITY__',
        description: '{}',
        price: 0,
        isActive: false,
      );
      expect(availPayload.toJson()['is_active'], isFalse);
    });

    test('ProviderDashboardNotifier creates/publishes Halan order & notifies customer', () async {
      final repo = _ParityProviderDashboardRepo(
        provider: const ProviderModel(
          id: '10',
          name: 'مطعم التحرير',
          category: 'مطاعم',
          location: 'الحي الثاني',
        ),
        bookings: const [
          ProviderBookingModel(
            id: '55',
            userId: '77',
            userName: 'عمرو خالد',
            serviceName: 'شاورما',
            providerName: 'مطعم التحرير',
            status: 'pending',
            price: 160,
            details: 'الهاتف: 01012345678 | العنوان: الحي الأول',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith(
            () => _StubSessionNotifier(
              const AuthSessionState(
                isInitialized: true,
                isAuthenticated: true,
                role: UserRole.provider,
                userId: '10',
                email: 'provider@qareeblak.com',
              ),
            ),
          ),
          providerDashboardRepositoryProvider.overrideWithValue(repo),
          chatRepositoryProvider.overrideWithValue(_StubChatRepo()),
          socketServiceProvider.overrideWithValue(_FakeSocket()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(providerDashboardProvider.notifier).loadInitial();
      final okAccept = await container
          .read(providerDashboardProvider.notifier)
          .updateBookingStatus('55', 'confirmed');
      expect(okAccept, isTrue);
      expect(repo.createdHalanCount, 1);
      expect(repo.notificationsSent, 1);

      final okComplete = await container
          .read(providerDashboardProvider.notifier)
          .updateBookingStatus('55', 'completed');
      expect(okComplete, isTrue);
      expect(repo.lastHalanStatus, 'ready_for_pickup');
      expect(repo.publishedHalanCount, 1);
      expect(repo.notificationsSent, 2);
    });

    test('Category utils map صيانة and build dynamic backend categories', () {
      expect(mapProviderToCategoryId('صيانة'), 'صيانة');
      final display = buildDisplayCategories(const [
        ProviderModel(
          id: '1',
          name: 'مركز الصيانة',
          category: 'صيانة',
          location: 'أسيوط',
        ),
        ProviderModel(
          id: '2',
          name: 'مكتبة النور',
          category: 'أدوات مكتبية',
          location: 'أسيوط',
        ),
      ]);
      expect(display.any((c) => c.id == 'صيانة'), isTrue);
      expect(display.any((c) => c.id == 'أدوات مكتبية'), isTrue);
    });

    test('Playgrounds past-hour helper locks today past hours & allows tomorrow', () {
      final now = DateTime(2026, 12, 6, 14, 15);
      expect(
        isPlaygroundSlotPastForDate(
          '2026-12-06',
          '12:00 م - 01:00 م',
          now: now,
        ),
        isTrue,
      );
      expect(
        isPlaygroundSlotPastForDate(
          '2026-12-06',
          '02:00 م - 03:00 م',
          now: now,
        ),
        isTrue,
      );
      expect(
        isPlaygroundSlotPastForDate(
          '2026-12-06',
          '05:00 م - 06:00 م',
          now: now,
        ),
        isFalse,
      );
      expect(
        isPlaygroundSlotPastForDate(
          '2026-12-07',
          '08:00 ص - 09:00 ص',
          now: now,
        ),
        isFalse,
      );
    });

    test('Role-aware NotificationModel & resolvePushDeepLink routing', () {
      final n = NotificationModel(
        id: 1,
        userId: '2',
        title: 'طلب جديد',
        message: 'لديك طلب',
        type: 'order_alert',
        referenceId: '404',
        createdAt: DateTime(2026, 12, 6),
      );
      expect(n.resolveRoutePath(role: UserRole.customer), '/track/404');
      expect(n.resolveRoutePath(role: UserRole.provider), AppRoutes.providerDashboard);
      expect(n.resolveRoutePath(role: UserRole.partnerCourier), '/partner/orders/404');
      expect(n.resolveRoutePath(role: UserRole.admin), AppRoutes.adminOrders);

      expect(
        resolvePushDeepLink(
          const {'type': 'order_alert', 'referenceId': '404'},
          currentRole: UserRole.provider,
        ),
        AppRoutes.providerDashboard,
      );
    });
  });

  group('Phase 3B UI Parity Widget Tests', () {
    testWidgets('UserLoginScreen shows NOT_FOUND card & switches to register tab', (tester) async {
      await tester.pumpWidget(
        _wrapRtl(
          const UserLoginScreen(),
          overrides: [
            authRepositoryProvider.overrideWith(
              (ref) => _NotFoundAuthRepo(
                ref.read(authSessionProvider.notifier),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'missing@qareeblak.com',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Pass1234!',
      );
      await tester.tap(find.text('دخول'));
      await tester.pumpAndSettle();

      expect(find.text('الحساب غير موجود'), findsOneWidget);
      expect(find.text('يبدو أنك لم تقم بالتسجيل معنا بعد.'), findsOneWidget);
      expect(find.text('إنشاء حساب جديد'), findsNWidgets(2));

      await tester.tap(find.text('إنشاء حساب جديد').last);
      await tester.pumpAndSettle();
      expect(find.text('الاسم بالكامل'), findsOneWidget);
    });

    testWidgets('CartModal starts cancellable 3s auto-redirect on checkout success', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      ref.read(cartProvider.notifier).addItem(
                            const CartItemModel(
                              id: 's1',
                              providerId: 'p1',
                              providerName: 'مطعم النيل',
                              name: 'وجبة',
                              price: 100,
                            ),
                          );
                      CartModal.show(
                        ctx,
                        autoRedirectDelay: const Duration(seconds: 3),
                      );
                    },
                    child: const Text('openCart'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/track/:id',
            builder: (context, state) => Scaffold(
              body: Text('TRACK_${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  role: UserRole.customer,
                  userId: '5',
                  phone: '01012345678',
                ),
              ),
            ),
            cartBookingsRepositoryProvider.overrideWithValue(_StubCartRepo()),
            myPrizesProvider.overrideWith(_StubWheelPrizesNotifier.new),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.lightTheme,
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('openCart'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('متابعة للتوصيل'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'الحي الأول عمارة 5',
      );
      await tester.tap(find.text('تأكيد وإرسال الطلب'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.textContaining('سيتم تحويلك لصفحة التتبع خلال'), findsOneWidget);
      await tester.tap(find.text('إلغاء التحويل التلقائي'));
      await tester.pump();
      expect(find.text('إلغاء التحويل التلقائي'), findsNothing);
    });

    testWidgets('AdminOrderDetailsSheet locks extra_service & hides Force Edit/Status', (tester) async {
      final repo = _ParityAdminRepo();
      await tester.pumpWidget(
        _wrapRtl(
          AdminOrderDetailsSheet(
            orderId: '99',
            initialOrder: AdminOrderModel(
              id: '99',
              displayId: 'EX-99',
              orderNumber: 'EX-99',
              customerName: 'عميل خدمات',
              customerPhone: '01012345678',
              status: 'pending',
              orderType: 'extra_service',
              source: 'qareeblak_extra_service',
              createdAt: DateTime(2026, 12, 1),
            ),
          ),
          overrides: [
            adminRepositoryProvider.overrideWithValue(repo),
            authSessionProvider.overrideWith(
              () => _StubSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  role: UserRole.admin,
                ),
              ),
            ),
            adminSecurityGateProvider.overrideWith(_VerifiedGate.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('🔒 خدمات إضافية - قريبلك'), findsOneWidget);
      expect(find.text('التفاصيل'), findsOneWidget);
      expect(find.text('إعادة التعيين'), findsOneWidget);
      expect(find.text('تعديل إجباري'), findsNothing);
      expect(find.text('تغيير الحالة'), findsNothing);
    });

    testWidgets('AdminOrdersScreen displays 5 KPI quick stats & cancels 30s timer cleanly', (tester) async {
      await tester.pumpWidget(
        _wrapRtl(
          const AdminOrdersScreen(currentPath: AppRoutes.adminOrders),
          overrides: [
            adminRepositoryProvider.overrideWithValue(_ParityAdminRepo()),
            authSessionProvider.overrideWith(
              () => _StubSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  role: UserRole.admin,
                ),
              ),
            ),
            adminSecurityGateProvider.overrideWith(_VerifiedGate.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الإجمالي'), findsOneWidget);
      expect(find.text('قيد الانتظار'), findsAtLeastNWidgets(1));
      expect(find.text('قيد التحضير'), findsAtLeastNWidgets(1));
      expect(find.text('قيد التوصيل'), findsAtLeastNWidgets(1));
      expect(find.text('مكتمل'), findsAtLeastNWidgets(1));
    });

    testWidgets('AdminWheelScreen, AdminAuditLogScreen, AdminSettingsScreen & AdminCatalogScreen match parity', (tester) async {
      final repo = _ParityAdminRepo();
      final baseOverrides = [
        adminRepositoryProvider.overrideWithValue(repo),
        partnerRepositoryProvider.overrideWithValue(_StubPartnerRepo()),
        providersRepositoryProvider.overrideWithValue(_StubProvidersRepo()),
        authSessionProvider.overrideWith(
          () => _StubSessionNotifier(
            const AuthSessionState(
              isInitialized: true,
              isAuthenticated: true,
              role: UserRole.admin,
            ),
          ),
        ),
        adminSecurityGateProvider.overrideWith(_VerifiedGate.new),
      ];

      // 1. AdminWheelScreen shows max_uses in list & editor
      await tester.pumpWidget(_wrapRtl(const AdminWheelScreen(), overrides: baseOverrides));
      await tester.pumpAndSettle();
      expect(find.textContaining('الحد الأقصى: 25'), findsOneWidget);

      await tester.tap(find.byTooltip('تعديل').first);
      await tester.pumpAndSettle();
      expect(find.text('الحد الأقصى للاستخدام (اختياري)'), findsOneWidget);
      Navigator.of(tester.element(find.text('حفظ الجائزة'))).pop();
      await tester.pumpAndSettle();

      // 2. AdminAuditLogScreen has delete/create/login chips
      await tester.pumpWidget(_wrapRtl(const AdminAuditLogScreen(), overrides: baseOverrides));
      await tester.pumpAndSettle();
      final horizontalScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('تسجيل دخول'),
        200,
        scrollable: horizontalScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('حذف'), findsOneWidget);
      expect(find.text('إنشاء'), findsOneWidget);
      expect(find.text('تسجيل دخول'), findsOneWidget);

      // 3. AdminSettingsScreen removes hardcoded mock IPs & exposes v2 WhatsApp messaging
      await tester.pumpWidget(_wrapRtl(const AdminSettingsScreen(), overrides: baseOverrides));
      await tester.pumpAndSettle();
      expect(find.text('197.45.12.90'), findsNothing);
      expect(find.text('إرسال رسالة واتساب مباشرة'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('حماية الخادم والوصول'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('حماية الخادم والوصول'), findsOneWidget);

      // 4. AdminCatalogScreen pricing tab replaces fake save toast
      await tester.pumpWidget(
        _wrapRtl(
          const AdminCatalogScreen(
            currentPath: AppRoutes.adminCatalog,
            initialTab: 2,
          ),
          overrides: baseOverrides,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('سياسة التسعير والعمولات المباشرة'), findsOneWidget);
      expect(find.text('حفظ المعايير'), findsNothing);
    });
  });
}
