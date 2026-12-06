import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/router/app_router.dart';
import 'package:qareeblak_app/core/router/app_routes.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/partner/data/partner_repository.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/partner/presentation/fleet_map_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/manager/manager_details_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/manager/partner_manager_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/owner/partner_owner_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/partner_settings_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/providers/courier_tracking_provider.dart';
import 'package:qareeblak_app/features/partner/presentation/widgets/tracking_guard.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;
}

class _FakeLocationAdapter implements CourierLocationAdapter {
  _FakeLocationAdapter({this.fix = const GpsFix(latitude: 27.27, longitude: 31.30)});
  final GpsFix fix;
  final _ctrl = StreamController<GpsFix>.broadcast();

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<GpsFix?> getCurrentFix() async => fix;

  @override
  Stream<GpsFix> watchFixes() => _ctrl.stream;
}

class _FakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = [];
  final Map<String, List<void Function(dynamic)>> handlers = {};

  @override
  void emitDriverOnline(String driverId) {
    emitted.add(('driver-online', driverId));
  }

  @override
  void emitDriverLogout(String driverId) {
    emitted.add(('driver-logout', driverId));
  }

  @override
  void emitDriverLocation({
    required String courierId,
    required double latitude,
    required double longitude,
    String? orderId,
    String? driverName,
    double heading = 0,
    double speed = 0,
    double accuracy = 0,
  }) {
    emitted.add((
      'sendLocation',
      {'courierId': courierId, 'latitude': latitude, 'longitude': longitude},
    ));
  }

  @override
  void joinManagersFleet() {
    emitted.add(('join-managers', null));
  }

  @override
  void leaveManagersFleet() {
    emitted.add(('leave-managers', null));
  }

  @override
  void on(String event, void Function(dynamic data) handler) {
    handlers.putIfAbsent(event, () => []).add(handler);
  }

  @override
  void off(String event, [void Function(dynamic data)? handler]) {
    if (handler != null) {
      handlers[event]?.remove(handler);
    } else {
      handlers.remove(event);
    }
  }

  void simulateEvent(String event, dynamic payload) {
    for (final h in handlers[event] ?? const []) {
      h(payload);
    }
  }
}

class _FakeNotificationsRepo extends NotificationsRepository {
  _FakeNotificationsRepo()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  @override
  Future<List<NotificationModel>> getNotifications({bool unreadOnly = false}) async =>
      const [];

  @override
  Future<int> getUnreadCount() async => 0;
}

class _FakePartnerRepository extends PartnerRepository {
  _FakePartnerRepository({
    List<HalanUserModel>? users,
    List<HalanOrderModel>? orders,
    List<HalanProductModel>? products,
    List<CourierSessionModel>? sessions,
  })  : users = List<HalanUserModel>.from(users ?? const []),
        orders = List<HalanOrderModel>.from(orders ?? const []),
        products = List<HalanProductModel>.from(products ?? const []),
        sessions = List<CourierSessionModel>.from(sessions ?? const []),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<HalanUserModel> users;
  final List<HalanOrderModel> orders;
  final List<HalanProductModel> products;
  final List<CourierSessionModel> sessions;

  int startSessionCalls = 0;
  int metaUpdateCalls = 0;
  int productCreateCalls = 0;
  int profileUpdateCalls = 0;
  Map<String, dynamic>? lastProfileUpdate;

  @override
  Future<List<HalanUserModel>> getUsers({
    String? role,
    String? supervisorId,
  }) async {
    return users.where((u) {
      if (role != null && u.role != role) return false;
      if (supervisorId != null && !u.isAssignedTo(supervisorId)) return false;
      return true;
    }).toList();
  }

  @override
  Future<HalanUserModel?> getUserById(String id) async {
    for (final u in users) {
      if (u.id == id) return u;
    }
    return null;
  }

  @override
  Future<List<HalanOrderModel>> getOrders({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    return orders.where((o) {
      if (supervisorId != null && o.supervisorId != supervisorId) return false;
      if (courierId != null && o.courierId != courierId) return false;
      return true;
    }).toList();
  }

  @override
  Future<List<HalanProductModel>> getProducts() async =>
      List<HalanProductModel>.from(products);

  @override
  Future<HalanProductModel> createProduct(String name) async {
    productCreateCalls++;
    final p = HalanProductModel(id: '${products.length + 10}', name: name);
    products.add(p);
    return p;
  }

  @override
  Future<List<CourierSessionModel>> getDailySessions({String? courierId}) async =>
      sessions;

  @override
  Future<void> startDailySession() async {
    startSessionCalls++;
  }

  @override
  Future<HalanOrderModel?> updateOrderMeta(
    String id, {
    String? supervisorId,
    String? source,
  }) async {
    metaUpdateCalls++;
    final idx = orders.indexWhere((o) => o.id == id);
    if (idx != -1) {
      orders[idx] = orders[idx].copyWith(
        supervisorId: supervisorId ?? orders[idx].supervisorId,
        source: source ?? orders[idx].source,
      );
      return orders[idx];
    }
    return null;
  }

  @override
  Future<HalanUserModel?> updateProfile(
    String userId,
    Map<String, dynamic> updates,
  ) async {
    profileUpdateCalls++;
    lastProfileUpdate = updates;
    return null;
  }
}

Widget _wrap(
  Widget child, {
  required AuthSessionState session,
  _FakePartnerRepository? repo,
  _FakeSocketService? socket,
  _FakeLocationAdapter? gps,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authSessionProvider.overrideWith(() => _StubAuthSessionNotifier(session)),
      partnerRepositoryProvider.overrideWithValue(repo ?? _FakePartnerRepository()),
      notificationsRepositoryProvider.overrideWithValue(_FakeNotificationsRepo()),
      socketServiceProvider.overrideWithValue(socket ?? _FakeSocketService()),
      courierLocationAdapterProvider.overrideWithValue(gps ?? _FakeLocationAdapter()),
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
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 5A Domain, Bounds & Analytics Unit Tests', () {
    test('New Assiut bounds check & coordinate clamping match contract', () {
      expect(isWithinNewAssiutBounds(27.269, 31.307), isTrue);
      expect(isWithinNewAssiutBounds(30.044, 31.235), isFalse);

      final clamped = clampToNewAssiutBounds(35.0, 20.0);
      expect(clamped.latitude, 27.315);
      expect(clamped.longitude, 31.256);
    });

    test('HalanOrderModel parses JSON string items & computes grandTotal + source label', () {
      final order = HalanOrderModel.fromJson({
        'id': 77,
        'customer_name': 'طارق سعيد',
        'customer_phone': '01012345678',
        'delivery_address': 'الحي الثاني',
        'status': 'delivered',
        'source': 'قريبلك تطبيق',
        'delivery_fee': 25,
        'items': jsonEncode([
          {'name': 'وجبة عائلية', 'price': 200, 'quantity': 2},
        ]),
        'created_at': '2026-12-05T10:00:00Z',
      });

      expect(order.source, 'qareeblak');
      expect(order.arabicSourceLabel, 'قريبلك');
      expect(order.isDelivered, isTrue);
      expect(order.itemsSubtotal, 400);
      expect(order.grandTotal, 425);
    });

    test('PartnerAnalyticsSummary computes delivered KPIs & supervisor breakdown', () {
      final now = DateTime(2026, 12, 6, 14, 0);
      final users = [
        const HalanUserModel(id: '10', name: 'مشرف شمال', username: 'sup1', role: 'supervisor'),
        const HalanUserModel(
          id: '20',
          name: 'مندوب أحمد',
          username: 'drv1',
          role: 'courier',
          isAvailable: true,
          supervisorIds: ['10'],
        ),
      ];
      final orders = [
        HalanOrderModel(
          id: '1',
          displayId: '1',
          orderNumber: 'H1',
          customerName: 'عميل 1',
          customerPhone: '0100',
          deliveryAddress: 'الحي الأول',
          status: 'delivered',
          source: 'qareeblak',
          supervisorId: '10',
          courierId: '20',
          deliveryFee: 30,
          items: const [HalanOrderItemModel(name: 'صنف', price: 100, quantity: 1)],
          createdAt: DateTime(2026, 12, 6, 12, 0),
        ),
        HalanOrderModel(
          id: '2',
          displayId: '2',
          orderNumber: 'H2',
          customerName: 'عميل 2',
          customerPhone: '0101',
          deliveryAddress: 'الحي الثالث',
          status: 'pending',
          source: 'manual',
          supervisorId: '10',
          deliveryFee: 20,
          createdAt: DateTime(2026, 12, 6, 13, 0),
        ),
      ];

      final summary = PartnerAnalyticsSummary.compute(
        users: users,
        orders: orders,
        period: PartnerPeriodFilter.today,
        referenceNow: now,
      );

      expect(summary.totalOrders, 2);
      expect(summary.deliveredOrders, 1);
      expect(summary.totalDeliveryFees, 30);
      expect(summary.totalSales, 130);
      expect(summary.qareeblakDeliveryRevenue, 30);
      expect(summary.supervisors.length, 1);
      expect(summary.supervisors.first.assignedCouriersCount, 1);
      expect(summary.supervisors.first.sales, 130);
    });
  });

  group('Phase 5A TrackingGuard, Owner, Manager, Map & Settings Widget Tests', () {
    testWidgets('TrackingGuard blocks courier until GPS activation & streams location', (tester) async {
      final repo = _FakePartnerRepository();
      final socket = _FakeSocketService();
      final gps = _FakeLocationAdapter(
        fix: const GpsFix(latitude: 27.27, longitude: 31.31),
      );

      await tester.pumpWidget(
        _wrap(
          const TrackingGuard(child: Scaffold(body: Center(child: Text('محتوى المندوب')))),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerCourier,
            userId: '30',
            name: 'كابتن علي',
          ),
          repo: repo,
          socket: socket,
          gps: gps,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تنشيط الموقع مطلوب'), findsOneWidget);

      await tester.tap(find.text('تنشيط الموقع وبدء العمل'));
      await tester.pumpAndSettle();

      expect(find.text('تنشيط الموقع مطلوب'), findsNothing);
      expect(find.text('محتوى المندوب'), findsOneWidget);
      expect(repo.startSessionCalls, 1);
      expect(socket.emitted.any((e) => e.$1 == 'driver-online'), isTrue);
      expect(socket.emitted.any((e) => e.$1 == 'sendLocation'), isTrue);
    });

    testWidgets('PartnerOwnerScreen renders Owner KPIs, Team, Products & Order meta sheet', (tester) async {
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(id: '10', name: 'مشرف المنطقة', username: 'sup1', role: 'supervisor'),
          HalanUserModel(
            id: '20',
            name: 'مندوب سالم',
            username: 'drv1',
            role: 'courier',
            supervisorIds: ['10'],
          ),
        ],
        orders: [
          HalanOrderModel(
            id: '55',
            displayId: '55',
            orderNumber: 'ORD-55',
            customerName: 'كريم محمد',
            customerPhone: '01099887766',
            deliveryAddress: 'الحي الأول',
            status: 'delivered',
            source: 'manual',
            supervisorId: '10',
            supervisorName: 'مشرف المنطقة',
            deliveryFee: 25,
            items: const [HalanOrderItemModel(name: 'برجر', price: 150, quantity: 1)],
            createdAt: DateTime.now(),
          ),
        ],
        products: const [
          HalanProductModel(id: '1', name: 'مياه معدنية'),
        ],
        sessions: const [
          CourierSessionModel(id: '1', courierId: '20', sessionDate: '2026-12-06'),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const PartnerOwnerScreen(),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerOwner,
            userId: '1',
            name: 'أبو عمر',
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لوحة المالك'), findsOneWidget);
      expect(find.text('أداء المشرفين (المناطق)'), findsOneWidget);
      expect(find.text('مشرف المنطقة'), findsOneWidget);

      // Switch to Orders tab and open Meta Sheet
      await tester.tap(
        find.descendant(
          of: find.byType(TabBar),
          matching: find.text('الطلبات'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('كريم محمد'), findsOneWidget);

      await tester.tap(find.textContaining('كريم محمد'));
      await tester.pumpAndSettle();
      expect(find.text('حفظ التعديلات'), findsOneWidget);
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();
      expect(repo.metaUpdateCalls, 1);

      // Switch to Team tab
      await tester.tap(find.text('الفريق'));
      await tester.pumpAndSettle();
      expect(find.textContaining('المشرفين'), findsOneWidget);
      expect(find.textContaining('الجلسات'), findsOneWidget);

      // Switch to Products tab & add product
      await tester.tap(find.text('المنتجات'));
      await tester.pumpAndSettle();
      expect(find.text('مياه معدنية'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'أضف اسم منتج مشترك جديد...'),
        'عصير مانجو',
      );
      await tester.tap(find.text('إضافة'));
      await tester.pumpAndSettle();
      expect(repo.productCreateCalls, 1);
      expect(find.text('عصير مانجو'), findsOneWidget);
    });

    testWidgets('PartnerManagerScreen & ManagerDetailsScreen display couriers & KPIs', (tester) async {
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(id: '10', name: 'المشرف طارق', username: 'tarik', role: 'supervisor'),
          HalanUserModel(
            id: '20',
            name: 'مندوب خالد',
            username: 'khaled',
            role: 'courier',
            supervisorIds: ['10'],
          ),
        ],
        orders: [
          HalanOrderModel(
            id: '77',
            displayId: '77',
            orderNumber: 'ORD-77',
            customerName: 'عميل نشط',
            customerPhone: '01234567890',
            deliveryAddress: 'ابني بيتك',
            status: 'pending',
            source: 'qareeblak',
            supervisorId: '10',
            deliveryFee: 20,
            createdAt: DateTime.now(),
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const PartnerManagerScreen(),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerSupervisor,
            userId: '10',
            name: 'المشرف طارق',
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لوحة المشرف'), findsOneWidget);
      expect(find.text('مندوب خالد'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('عميل نشط'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.vertical,
        ),
      );
      expect(find.textContaining('عميل نشط'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ManagerDetailsScreen(managerId: '10'),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerOwner,
            userId: '1',
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المشرف طارق'), findsOneWidget);
      expect(find.text('مندوب خالد'), findsOneWidget);
    });

    testWidgets('FleetMapScreen displays live courier marker on socket update & PartnerSettingsScreen saves profile', (tester) async {
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '20',
            name: 'مندوب خريطة',
            username: 'drv_map',
            role: 'courier',
            phone: '01011223344',
            cashNumber: '01011223344',
            instapayAccount: 'drv@instapay',
          ),
        ],
      );
      final socket = _FakeSocketService();

      await tester.pumpWidget(
        _wrap(
          const FleetMapScreen(),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerOwner,
            userId: '1',
          ),
          repo: repo,
          socket: socket,
        ),
      );
      await tester.pumpAndSettle();

      socket.simulateEvent('updateLocation', {
        'driverId': '20',
        'name': 'مندوب خريطة',
        'lat': 27.27,
        'lng': 31.31,
      });
      await tester.pump();
      expect(find.text('مندوب خريطة'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const PartnerSettingsScreen(),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isHalanSession: true,
            role: UserRole.partnerCourier,
            userId: '20',
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('01011223344'), findsWidgets);
      expect(find.text('drv@instapay'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('حفظ البيانات'),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.vertical,
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ البيانات'));
      await tester.pumpAndSettle();
      expect(repo.profileUpdateCalls, 1);
    });

    testWidgets('Role routing dispatches /partner to Owner, Supervisor, or Courier', (tester) async {
      Future<String> resolveLocationFor(UserRole role) async {
        late String currentPath;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSessionProvider.overrideWith(
                () => _StubAuthSessionNotifier(
                  AuthSessionState(
                    isInitialized: true,
                    isAuthenticated: true,
                    isHalanSession: true,
                    role: role,
                    userId: '5',
                  ),
                ),
              ),
              partnerRepositoryProvider.overrideWithValue(_FakePartnerRepository()),
              notificationsRepositoryProvider.overrideWithValue(_FakeNotificationsRepo()),
              socketServiceProvider.overrideWithValue(_FakeSocketService()),
              courierLocationAdapterProvider.overrideWithValue(_FakeLocationAdapter()),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(appRouterProvider);
                return MaterialApp.router(
                  locale: const Locale('ar', 'EG'),
                  supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byType(MaterialApp));
        final container = ProviderScope.containerOf(ctx);
        final router = container.read(appRouterProvider);
        router.go(AppRoutes.partnerRoot);
        await tester.pumpAndSettle();
        currentPath = router.routerDelegate.currentConfiguration.uri.path;
        return currentPath;
      }

      expect(await resolveLocationFor(UserRole.partnerOwner), AppRoutes.partnerOwner);
      expect(await resolveLocationFor(UserRole.partnerSupervisor), AppRoutes.partnerManager);
      expect(await resolveLocationFor(UserRole.partnerCourier), AppRoutes.partnerDriver);
    });
  });
}
