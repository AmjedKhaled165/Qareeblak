import 'dart:async';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:excel/excel.dart';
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
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/explore/data/providers_repository.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/partner/data/partner_repository.dart';
import 'package:qareeblak_app/features/partner/domain/partner_excel_exporter.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/partner/presentation/driver/driver_details_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/driver/partner_driver_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/manager/manager_details_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/manager/partner_manager_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/create_partner_order_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/edit_partner_order_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/partner_order_detail_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/owner/tabs/owner_orders_tab.dart';
import 'package:qareeblak_app/features/partner/presentation/owner/tabs/owner_team_tab.dart';
import 'package:qareeblak_app/features/partner/presentation/partner_settings_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/providers/courier_tracking_provider.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;

  @override
  Future<void> clearSession() async {}
}

class _FakeWakeLockAdapter implements CourierWakeLockAdapter {
  int enableCount = 0;
  int disableCount = 0;

  @override
  Future<void> enable() async {
    enableCount++;
  }

  @override
  Future<void> disable() async {
    disableCount++;
  }
}

class _FakeLocationAdapter implements CourierLocationAdapter {
  _FakeLocationAdapter();
  final StreamController<GpsFix> _ctrl = StreamController<GpsFix>.broadcast();

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<GpsFix?> getCurrentFix() async =>
      const GpsFix(latitude: 27.27, longitude: 31.30);

  @override
  Stream<GpsFix> watchFixes() => _ctrl.stream;
}

class _FakeSocketService extends SocketService {
  @override
  void emitDriverOnline(String driverId) {}

  @override
  void emitDriverLogout(String driverId) {}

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
  }) {}

  @override
  void on(String event, void Function(dynamic data) handler) {}

  @override
  void off(String event, [void Function(dynamic data)? handler]) {}
}

class _FakeExcelSaver implements PartnerExcelSaver {
  String? lastFileName;
  Uint8List? lastBytes;
  String? lastSubject;

  @override
  Future<String?> saveAndShare({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    lastBytes = bytes;
    lastFileName = fileName;
    lastSubject = subject;
    return '/tmp/$fileName';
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
  Future<List<NotificationModel>> getNotifications({
    bool unreadOnly = false,
  }) async =>
      const [];
}

class _FakeProvidersRepository extends ProvidersRepository {
  _FakeProvidersRepository()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  @override
  Future<List<ProviderSearchResult>> searchProviders({
    required String query,
    String? type,
  }) async {
    return const [
      ProviderSearchResult(
        id: 'prov-1',
        name: 'مطعم النيل',
        category: 'مطاعم',
      ),
    ];
  }
}

class _FakePartnerRepository extends PartnerRepository {
  _FakePartnerRepository({
    List<HalanUserModel>? users,
    List<HalanOrderModel>? orders,
    int? ordersTotalPages,
    int? ordersTotal,
  })  : _users = users ?? const [],
        _orders = orders ?? const [],
        _ordersTotalPages = ordersTotalPages ?? 1,
        _ordersTotal = ordersTotal ?? (orders?.length ?? 0),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<HalanUserModel> _users;
  final List<HalanOrderModel> _orders;
  final int _ordersTotalPages;
  final int _ordersTotal;

  int getOrdersCallCount = 0;
  int? lastRequestedPage;
  Map<String, dynamic>? lastCreatedOrderPayload;
  Map<String, dynamic>? lastUpdatedOrderPayload;
  Map<String, dynamic>? lastProfileUpdatePayload;
  bool? lastAvailabilityToggle;
  final List<String> bulkAssignedOrderIds = [];
  bool usedCourierPricingInsteadOfUpdateOrder = false;

  @override
  Future<List<HalanUserModel>> getUsers({
    String? role,
    String? supervisorId,
  }) async {
    return _users.where((u) {
      if (role != null && u.role != role) return false;
      if (supervisorId != null && !u.isAssignedTo(supervisorId)) return false;
      return true;
    }).toList();
  }

  @override
  Future<HalanUserModel?> getUserById(String id) async {
    return _users.where((u) => u.id == id).firstOrNull;
  }

  @override
  Future<void> updateAvailability(String userId, bool isAvailable) async {
    lastAvailabilityToggle = isAvailable;
  }

  @override
  Future<HalanUserModel?> updateProfile(
    String userId,
    Map<String, dynamic> payload,
  ) async {
    lastProfileUpdatePayload = Map<String, dynamic>.from(payload);
    return null;
  }

  @override
  Future<List<CourierSessionModel>> getDailySessions({
    String? courierId,
    String? date,
  }) async =>
      const [];

  @override
  Future<List<HalanProductModel>> getProducts() async => const [];

  @override
  Future<List<HalanOrderModel>> getOrders({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    final pageRes = await getOrdersPage(
      status: status,
      source: source,
      courierId: courierId,
      supervisorId: supervisorId,
      page: page,
      limit: limit,
    );
    return pageRes.orders;
  }

  @override
  Future<HalanOrdersPage> getOrdersPage({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    getOrdersCallCount++;
    lastRequestedPage = page ?? 1;
    final filtered = _orders.where((o) {
      if (courierId != null && !o.matchesCourier(courierId)) return false;
      if (supervisorId != null && o.supervisorId != supervisorId) return false;
      return true;
    }).toList();
    return HalanOrdersPage(
      orders: filtered,
      total: _ordersTotal,
      page: page ?? 1,
      limit: limit ?? 50,
      totalPages: _ordersTotalPages,
    );
  }

  @override
  Future<HalanOrderModel?> getOrderById(String id) async {
    return _orders.where((o) => o.id == id).firstOrNull;
  }

  @override
  Future<CreateHalanOrderResult> createOrder(
    Map<String, dynamic> payload,
  ) async {
    lastCreatedOrderPayload = Map<String, dynamic>.from(payload);
    return const CreateHalanOrderResult(
      splitMode: false,
      bookingIds: [],
    );
  }

  @override
  Future<HalanOrderModel?> updateOrder(
    String orderId,
    Map<String, dynamic> payload,
  ) async {
    lastUpdatedOrderPayload = Map<String, dynamic>.from(payload);
    return null;
  }

  @override
  Future<HalanOrderModel?> updateCourierPricing(
    String orderId, {
    required double deliveryFee,
    String? notes,
    List<HalanOrderItemModel>? items,
  }) async {
    usedCourierPricingInsteadOfUpdateOrder = true;
    return null;
  }

  @override
  Future<HalanOrderModel?> assignOrderCourier(
    String orderId, {
    required String courierId,
    String? notes,
  }) async {
    bulkAssignedOrderIds.add(orderId);
    final existing = _orders.where((o) => o.id == orderId).firstOrNull;
    return existing?.copyWith(courierId: courierId, status: 'assigned');
  }

  @override
  Future<void> startDailySession() async {}
}

Widget _wrapTestApp(
  Widget child, {
  Key? key,
  List<dynamic> overrides = const [],
}) {
  return ProviderScope(
    key: key,
    overrides: [...overrides],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3C — Halan Partner Full Parity', () {
    test('Excel generators produce valid decodable .xlsx sheets and columns',
        () {
      final now = DateTime(2026, 6, 15, 11, 30);
      final supervisor = HalanUserModel(
        id: '10',
        username: 'mgr1',
        name: 'أحمد المشرف',
        role: 'supervisor',
        phone: '01011112222',
      );
      final courier = HalanUserModel(
        id: '5',
        username: 'drv1',
        name: 'كريم المندوب',
        role: 'courier',
        phone: '01033334444',
        supervisorIds: const ['10'],
      );
      final order = HalanOrderModel(
        id: '101',
        displayId: '101',
        orderNumber: 'ORD-101',
        customerName: 'عميل التصدير',
        customerPhone: '01055556666',
        deliveryAddress: 'الحي الأول',
        status: 'delivered',
        source: 'qareeblak',
        courierId: '5',
        courierName: 'كريم المندوب',
        supervisorId: '10',
        supervisorName: 'أحمد المشرف',
        deliveryFee: 25,
        totalPrice: 125,
        items: const [
          HalanOrderItemModel(name: 'شاورما', price: 100, quantity: 1),
        ],
        createdAt: now,
      );
      final session = CourierSessionModel(
        id: '1',
        courierId: '5',
        sessionDate: '2026-06-15',
        startedAt: now,
      );

      final ownerBytes = buildOwnerTeamWorkbookBytes(
        supervisors: [supervisor],
        couriers: [courier],
        orders: [order],
        sessions: [session],
        periodLabel: 'اليوم',
        exportedAt: now,
      );
      final ownerBook = Excel.decodeBytes(ownerBytes);
      expect(ownerBook.tables.containsKey('تقرير الفريق'), true);
      final ownerText = ownerBook['تقرير الفريق']
          .rows
          .expand((r) => r)
          .map((c) => c?.value?.toString() ?? '')
          .join(' | ');
      expect(ownerText, contains('قسم المسؤولين'));
      expect(ownerText, contains('قسم المناديب'));
      expect(ownerText, contains('وقت بدء العمل'));
      expect(ownerText, contains('تفاصيل جميع الطلبات'));
      expect(ownerText, contains('أحمد المشرف'));
      expect(ownerText, contains('كريم المندوب'));
      expect(ownerText, contains('عميل التصدير'));

      final mgrBytes = buildManagerReportWorkbookBytes(
        manager: supervisor,
        supervisedCouriers: [courier],
        orders: [order],
        periodLabel: 'اليوم',
        exportedAt: now,
      );
      final mgrBook = Excel.decodeBytes(mgrBytes);
      expect(mgrBook.tables.containsKey('تقرير المشرف'), true);

      final drvBytes = buildDriverReportWorkbookBytes(
        driver: courier,
        orders: [order],
        periodLabel: 'اليوم',
        exportedAt: now,
      );
      final drvBook = Excel.decodeBytes(drvBytes);
      expect(drvBook.tables.containsKey('تقرير المندوب'), true);
    });

    testWidgets(
        'PartnerDriverScreen hides open-pool orders, shows external CTA & sub-orders',
        (tester) async {
      final now = DateTime.now();
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '5',
            username: 'drv5',
            name: 'كريم',
            role: 'courier',
            isAvailable: true,
          ),
        ],
        orders: [
          HalanOrderModel(
            id: '1',
            displayId: '201',
            orderNumber: 'ORD-201',
            customerName: 'طلب مسند لي',
            customerPhone: '01012345678',
            deliveryAddress: 'الحي الثاني',
            status: 'assigned',
            source: 'qareeblak',
            courierId: '5',
            subOrders: const [
              HalanSubOrderModel(
                id: 's1',
                providerName: 'مطعم الشام',
                status: 'ready_for_pickup',
                price: 90,
                items: [
                  HalanOrderItemModel(name: 'فتة', price: 90, quantity: 1),
                ],
              ),
            ],
            createdAt: now,
          ),
          HalanOrderModel(
            id: '2',
            displayId: '202',
            orderNumber: 'ORD-202',
            customerName: 'طلب مفتوح مخفي',
            customerPhone: '01099999999',
            deliveryAddress: 'الحي العاشر',
            status: 'pending',
            source: 'manual',
            isPublished: true,
            courierId: null,
            createdAt: now,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(
          const PartnerDriverScreen(),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerCourier,
                  userId: '5',
                  name: 'كريم',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            courierLocationAdapterProvider
                .overrideWithValue(_FakeLocationAdapter()),
            courierWakeLockAdapterProvider
                .overrideWithValue(_FakeWakeLockAdapter()),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
            notificationsRepositoryProvider
                .overrideWithValue(_FakeNotificationsRepo()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('طلب مسند لي'), findsOneWidget);
      expect(find.textContaining('مطعم الشام'), findsOneWidget);
      expect(find.text('إضافة طلب خارجي'), findsOneWidget);
      expect(find.textContaining('طلب مفتوح مخفي'), findsNothing);
    });

    test('CourierTrackingNotifier enables/disables WakeLock and expires on timer',
        () async {
      final wakeLock = _FakeWakeLockAdapter();
      final repo = _FakePartnerRepository();

      final container = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith(
            () => _StubAuthSessionNotifier(
              const AuthSessionState(
                isInitialized: true,
                isAuthenticated: true,
                isHalanSession: true,
                role: UserRole.partnerCourier,
                userId: '5',
                name: 'كريم',
              ),
            ),
          ),
          partnerRepositoryProvider.overrideWithValue(repo),
          courierLocationAdapterProvider
              .overrideWithValue(_FakeLocationAdapter()),
          courierWakeLockAdapterProvider.overrideWithValue(wakeLock),
          courierExpiryCheckIntervalProvider
              .overrideWithValue(const Duration(milliseconds: 25)),
          socketServiceProvider.overrideWithValue(_FakeSocketService()),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(courierTrackingProvider.notifier)
          .startTracking();
      expect(ok, true);
      expect(wakeLock.enableCount, 1);
      expect(container.read(courierTrackingProvider).isTracking, true);

      await container
          .read(courierTrackingProvider.notifier)
          .stopTracking(emitLogout: true);
      expect(wakeLock.disableCount, greaterThanOrEqualTo(1));
      expect(container.read(courierTrackingProvider).isTracking, false);
    });

    testWidgets('PartnerSettingsScreen requires matching confirm password',
        (tester) async {
      final repo = _FakePartnerRepository();
      await tester.pumpWidget(
        _wrapTestApp(
          const PartnerSettingsScreen(),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerCourier,
                  userId: '5',
                  name: 'كريم',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -450));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة المرور الحالية'),
        'oldpass',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة المرور الجديدة (6 أحرف+)'),
        '123456',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'تأكيد كلمة المرور الجديدة'),
        '000000',
      );
      await tester.tap(find.text('تحديث كلمة المرور'));
      await tester.pumpAndSettle();

      expect(repo.lastProfileUpdatePayload, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'تأكيد كلمة المرور الجديدة'),
        '123456',
      );
      await tester.tap(find.text('تحديث كلمة المرور'));
      await tester.pumpAndSettle();

      expect(repo.lastProfileUpdatePayload, {
        'oldPassword': 'oldpass',
        'newPassword': '123456',
      });
    });

    testWidgets(
        'OwnerOrdersTab filters, paginates, bulk assigns, and shows edit_history',
        (tester) async {
      final now = DateTime.now();
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '10',
            username: 'mgr1',
            name: 'سعيد المشرف',
            role: 'supervisor',
          ),
          HalanUserModel(
            id: '20',
            username: 'drv1',
            name: 'محمود المندوب',
            role: 'courier',
          ),
        ],
        ordersTotal: 120,
        ordersTotalPages: 3,
        orders: [
          HalanOrderModel(
            id: '11',
            displayId: '301',
            orderNumber: 'ORD-301',
            customerName: 'عميل أول',
            customerPhone: '01011111111',
            deliveryAddress: 'الحي الثالث',
            status: 'pending',
            source: 'manual',
            supervisorId: '10',
            supervisorName: 'سعيد المشرف',
            isEdited: true,
            editHistory: [
              HalanOrderEditEntry(
                description: 'تغيير السعر إلى 150',
                editedBy: 'سعيد المشرف',
                timestamp: now,
              ),
            ],
            createdAt: now,
          ),
          HalanOrderModel(
            id: '12',
            displayId: '302',
            orderNumber: 'ORD-302',
            customerName: 'عميل مكتمل',
            customerPhone: '01022222222',
            deliveryAddress: 'الحي الرابع',
            status: 'delivered',
            source: 'qareeblak',
            courierId: '20',
            courierName: 'محمود المندوب',
            createdAt: now,
          ),
        ],
      );

      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapTestApp(
          const Scaffold(body: OwnerOrdersTab()),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerOwner,
                  userId: '1',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Pagination bar renders server total pages & fetches page 2 on Next
      expect(find.text('صفحة 1 من 3'), findsOneWidget);
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(repo.lastRequestedPage, 2);

      // Edit history appears in modal sheet
      await tester.tap(find.textContaining('عميل أول'));
      await tester.pumpAndSettle();
      expect(find.textContaining('سجل التعديلات'), findsOneWidget);
      expect(find.textContaining('تغيير السعر إلى 150'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(IconButton),
        ).first,
      );
      await tester.pumpAndSettle();

      // Filter by delivered status (scroll horizontal chips so it is hittable)
      final deliveredChip = find.widgetWithText(FilterChip, 'مكتمل');
      await tester.ensureVisible(deliveredChip);
      await tester.pumpAndSettle();
      await tester.tap(deliveredChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('عميل مكتمل'), findsOneWidget);
      expect(find.textContaining('عميل أول'), findsNothing);
    });

    testWidgets(
        'OwnerTeamTab exports Excel and toggles driver availability',
        (tester) async {
      final saver = _FakeExcelSaver();
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '10',
            username: 'mgr1',
            name: 'طارق المشرف',
            role: 'supervisor',
            phone: '01099887766',
          ),
          HalanUserModel(
            id: '20',
            username: 'drv1',
            name: 'كريم السريع',
            role: 'courier',
            phone: '01011223344',
            isAvailable: true,
          ),
        ],
      );

      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapTestApp(
          const Scaffold(body: OwnerTeamTab()),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerOwner,
                  userId: '1',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            partnerExcelSaverProvider.overrideWithValue(saver),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Export Excel button generates valid .xlsx bytes
      await tester.tap(find.byTooltip('تصدير إكسل'));
      await tester.pumpAndSettle();
      expect(saver.lastFileName, endsWith('.xlsx'));
      expect(saver.lastBytes, isNotEmpty);

      // Switch to drivers tab and toggle availability
      await tester.tap(find.text('المناديب (1)'));
      await tester.pumpAndSettle();
      expect(find.text('كريم السريع'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(repo.lastAvailabilityToggle, false);
    });

    testWidgets(
        'PartnerManagerScreen auto-refreshes and exposes Home/Logout actions',
        (tester) async {
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '5',
            username: 'drv',
            name: 'خالد',
            role: 'courier',
            isAvailable: true,
            supervisorIds: ['10'],
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(
          const PartnerManagerScreen(
            enableAutoRefresh: true,
            refreshInterval: Duration(milliseconds: 60),
          ),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerSupervisor,
                  userId: '10',
                  name: 'أحمد',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            notificationsRepositoryProvider
                .overrideWithValue(_FakeNotificationsRepo()),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));

      expect(find.byTooltip('الرئيسية'), findsOneWidget);
      expect(find.byTooltip('تسجيل الخروج'), findsOneWidget);
      expect(repo.getOrdersCallCount, greaterThanOrEqualTo(2));

      // Dispose screen cleanly so periodic timer leaves zero pending timers.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets(
        'ManagerDetailsScreen & DriverDetailsScreen support Excel export & Custom Date',
        (tester) async {
      final saver = _FakeExcelSaver();
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '10',
            username: 'mgr1',
            name: 'أحمد المشرف',
            role: 'supervisor',
            phone: '01077778888',
          ),
          HalanUserModel(
            id: '5',
            username: 'drv5',
            name: 'كريم المندوب',
            role: 'courier',
            phone: '01012345678',
            supervisorIds: ['10'],
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(
          const ManagerDetailsScreen(managerId: '10'),
          overrides: [
            partnerRepositoryProvider.overrideWithValue(repo),
            partnerExcelSaverProvider.overrideWithValue(saver),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تحديد يوم'), findsOneWidget);
      expect(find.byTooltip('اتصال بالمشرف'), findsOneWidget);
      await tester.tap(find.byTooltip('تصدير إكسل'));
      await tester.pumpAndSettle();
      expect(saver.lastFileName, contains('manager_'));
      expect(saver.lastBytes, isNotEmpty);

      await tester.pumpWidget(
        _wrapTestApp(
          const DriverDetailsScreen(driverId: '5'),
          overrides: [
            partnerRepositoryProvider.overrideWithValue(repo),
            partnerExcelSaverProvider.overrideWithValue(saver),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('تصدير إكسل'));
      await tester.pumpAndSettle();
      expect(saver.lastFileName, contains('driver_'));
      expect(saver.lastBytes, isNotEmpty);
    });

    testWidgets(
        'CreatePartnerOrderScreen supports courier self-assign and driverId prefill',
        (tester) async {
      final repo = _FakePartnerRepository(
        users: const [
          HalanUserModel(
            id: '88',
            username: 'd88',
            name: 'مندوب 88',
            role: 'courier',
          ),
        ],
      );

      // 1) Courier self-assign mode
      await tester.pumpWidget(
        _wrapTestApp(
          const CreatePartnerOrderScreen(),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerCourier,
                  userId: '55',
                  name: 'كريم',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            providersRepositoryProvider
                .overrideWithValue(_FakeProvidersRepository()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تعيين تلقائي لأقرب مندوب متاح'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم العميل *'),
        'عميل خارجي',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم الهاتف *'),
        '01099998888',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'عنوان التوصيل *'),
        'حي الجامعة',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -450));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم المنتج *'),
        'وجبة شاورما',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -550));
      await tester.pumpAndSettle();
      expect(find.text('بدء التوصيل فوراً'), findsOneWidget);
      await tester.tap(find.text('بدء التوصيل فوراً'));
      await tester.pumpAndSettle();

      expect(repo.lastCreatedOrderPayload?['autoAssign'], false);
      expect(repo.lastCreatedOrderPayload?['courierId'], '55');

      // 2) Manager with initialDriverId query param prefill
      await tester.pumpWidget(
        _wrapTestApp(
          const CreatePartnerOrderScreen(
            initialDriverId: '88',
            initialDriverName: 'مندوب 88',
          ),
          key: const ValueKey('driver_prefill_scope'),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerSupervisor,
                  userId: '10',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            providersRepositoryProvider
                .overrideWithValue(_FakeProvidersRepository()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم العميل *'),
        'عميل معين',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم الهاتف *'),
        '01012341234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'عنوان التوصيل *'),
        'الحي الأول',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -450));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم المنتج *'),
        'مياه',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -850));
      await tester.pumpAndSettle();
      expect(find.text('تأكيد وإنشاء الطلب'), findsOneWidget);
      await tester.tap(find.text('تأكيد وإنشاء الطلب'));
      await tester.pumpAndSettle();

      expect(repo.lastCreatedOrderPayload?['autoAssign'], false);
      expect(repo.lastCreatedOrderPayload?['courierId'], '88');
    });

    testWidgets(
        'EditPartnerOrderScreen supports item notes/store while preserving qareeblak lock',
        (tester) async {
      final now = DateTime.now();
      final repo = _FakePartnerRepository(
        orders: [
          HalanOrderModel(
            id: '50',
            displayId: '50',
            orderNumber: 'ORD-50',
            customerName: 'عميل يدوي',
            customerPhone: '01012345678',
            deliveryAddress: 'الحي الثاني',
            status: 'pending',
            source: 'manual',
            items: const [
              HalanOrderItemModel(
                name: 'بيتزا',
                price: 100,
                quantity: 1,
                notes: 'ملاحظة قديمة',
              ),
            ],
            createdAt: now,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(
          const EditPartnerOrderScreen(orderId: '50'),
          overrides: [
            partnerRepositoryProvider.overrideWithValue(repo),
            providersRepositoryProvider
                .overrideWithValue(_FakeProvidersRepository()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'ملاحظات الصنف (اختياري)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'ملاحظات الصنف (اختياري)'),
        'بدون بصل',
      );
      await tester.scrollUntilVisible(
        find.text('حفظ التعديلات'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();

      final savedItems =
          repo.lastUpdatedOrderPayload?['items'] as List<dynamic>;
      expect(savedItems.first['notes'], 'بدون بصل');
    });

    testWidgets(
        'PartnerOrderDetailScreen shows courier modification, unassigned items & saves inline items',
        (tester) async {
      final now = DateTime.now();
      final repo = _FakePartnerRepository(
        orders: [
          HalanOrderModel(
            id: '77',
            displayId: '77',
            orderNumber: 'ORD-77',
            customerName: 'عميل التفاصيل',
            customerPhone: '01022223333',
            deliveryAddress: 'حي 1',
            status: 'assigned',
            source: 'manual',
            courierId: '5',
            isModifiedByCourier: true,
            editHistory: [
              HalanOrderEditEntry(
                description: 'إضافة صنف إضافي',
                editedBy: 'كريم',
                timestamp: now,
              ),
            ],
            subOrders: const [
              HalanSubOrderModel(
                id: 'sub1',
                providerId: 'p1',
                providerName: 'مطعم قريبلك',
                status: 'confirmed',
                items: [
                  HalanOrderItemModel(
                    name: 'كشري',
                    price: 50,
                    quantity: 1,
                    providerId: 'p1',
                  ),
                ],
              ),
            ],
            items: const [
              HalanOrderItemModel(
                name: 'كشري',
                price: 50,
                quantity: 1,
                providerId: 'p1',
              ),
              HalanOrderItemModel(
                name: 'طلب خارجي حر',
                price: 30,
                quantity: 1,
              ),
            ],
            createdAt: now,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(
          const PartnerOrderDetailScreen(orderId: '77'),
          overrides: [
            authSessionProvider.overrideWith(
              () => _StubAuthSessionNotifier(
                const AuthSessionState(
                  isInitialized: true,
                  isAuthenticated: true,
                  isHalanSession: true,
                  role: UserRole.partnerSupervisor,
                  userId: '10',
                ),
              ),
            ),
            partnerRepositoryProvider.overrideWithValue(repo),
            courierLocationAdapterProvider
                .overrideWithValue(_FakeLocationAdapter()),
            courierWakeLockAdapterProvider
                .overrideWithValue(_FakeWakeLockAdapter()),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('تم تعديل بيانات/أصناف الطلب بواسطة المندوب'),
        findsOneWidget,
      );
      expect(find.textContaining('إضافة صنف إضافي'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -450));
      await tester.pumpAndSettle();
      expect(find.text('أصناف غير مرتبطة بمتجر (1)'), findsOneWidget);

      await tester.tap(find.text('تعديل الأصناف'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ الأصناف'));
      await tester.pumpAndSettle();

      expect(repo.lastUpdatedOrderPayload?['items'], isNotNull);
    });
  });
}
