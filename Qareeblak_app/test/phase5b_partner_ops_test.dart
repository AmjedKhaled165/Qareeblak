import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/partner/presentation/driver/driver_details_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/driver/partner_driver_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/driver/partner_stats_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/create_partner_order_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/edit_partner_order_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/partner_order_detail_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/orders/partner_orders_screen.dart';
import 'package:qareeblak_app/features/partner/presentation/providers/courier_tracking_provider.dart';
import 'package:qareeblak_app/features/partner/presentation/widgets/tracking_guard.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;
}

class _FakeLocationAdapter implements CourierLocationAdapter {
  _FakeLocationAdapter();
  final GpsFix fix = const GpsFix(latitude: 27.27, longitude: 31.30);
  final _ctrl = StreamController<GpsFix>.broadcast();

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<GpsFix?> getCurrentFix() async => fix;

  @override
  Stream<GpsFix> watchFixes() => _ctrl.stream;
}

class _FakeSocketService extends SocketService {
  final Map<String, List<void Function(dynamic)>> handlers = {};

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

  @override
  Future<int> getUnreadCount() async => 0;
}

class _FakeProvidersRepository extends ProvidersRepository {
  _FakeProvidersRepository(this._results)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<ProviderSearchResult> _results;
  final List<String> queried = [];

  @override
  Future<List<ProviderSearchResult>> searchProviders({
    required String query,
    String? type,
  }) async {
    queried.add(query);
    final q = query.trim().toLowerCase();
    return _results
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q),
        )
        .toList();
  }
}

class _FakePartnerRepository extends PartnerRepository {
  _FakePartnerRepository({
    List<HalanUserModel>? users,
    List<HalanOrderModel>? orders,
    List<HalanProductModel>? products,
    List<HalanOrderModel>? historyOrders,
  })  : users = List<HalanUserModel>.from(users ?? const []),
        orders = List<HalanOrderModel>.from(orders ?? const []),
        products = List<HalanProductModel>.from(products ?? const []),
        historyOrders = List<HalanOrderModel>.from(historyOrders ?? const []),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<HalanUserModel> users;
  final List<HalanOrderModel> orders;
  final List<HalanProductModel> products;
  final List<HalanOrderModel> historyOrders;

  String? lastCourierStatusUpdate;
  bool? lastAvailabilityUpdate;
  double? lastSavedDeliveryFee;
  String? lastOrderStatusUpdate;
  double? lastStatusLat;
  String? lastHistoryPeriod;
  final List<(String orderId, String courierId)> assignedCalls = [];
  Map<String, dynamic>? lastCreatePayload;
  int autoAssignCalls = 0;
  int publishCalls = 0;
  Map<String, dynamic>? lastUpdateOrderPayload;
  int courierPricingCalls = 0;

  @override
  Future<List<HalanUserModel>> getUsers({
    String? role,
    String? supervisorId,
  }) async {
    return List<HalanUserModel>.from(
      users.where((u) => role == null || u.role == role),
    );
  }

  @override
  Future<HalanUserModel?> getUserById(String id) async {
    return users.where((u) => u.id == id).firstOrNull;
  }

  @override
  Future<void> startDailySession() async {}

  @override
  Future<void> updateCourierStatus(String userId, String courierStatus) async {
    lastCourierStatusUpdate = courierStatus;
  }

  @override
  Future<void> updateAvailability(String userId, bool isAvailable) async {
    lastAvailabilityUpdate = isAvailable;
  }

  @override
  Future<List<HalanProductModel>> getProducts() async =>
      List<HalanProductModel>.from(products);

  @override
  Future<List<HalanOrderModel>> getOrders({
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
    int? page,
    int? limit,
  }) async {
    return List<HalanOrderModel>.from(
      orders.where((o) {
        if (courierId != null && o.courierId != courierId) return false;
        if (status == 'edited') return o.isEdited;
        if (status == 'deleted') {
          return o.status == 'cancelled' || o.status == 'deleted';
        }
        return true;
      }),
    );
  }

  @override
  Future<HalanOrderModel?> getOrderById(String id) async {
    return orders.where((o) => o.id == id).firstOrNull;
  }

  @override
  Future<HalanOrderModel?> updateCourierPricing(
    String id, {
    required double deliveryFee,
    String? notes,
    List<HalanOrderItemModel>? items,
  }) async {
    courierPricingCalls += 1;
    lastSavedDeliveryFee = deliveryFee;
    final idx = orders.indexWhere((o) => o.id == id);
    if (idx != -1) {
      orders[idx] = orders[idx].copyWith(
        deliveryFee: deliveryFee,
        notes: notes ?? orders[idx].notes,
        items: items ?? orders[idx].items,
      );
      return orders[idx];
    }
    return null;
  }

  @override
  Future<void> updateOrderStatus(
    String id, {
    required String status,
    String? notes,
    double? latitude,
    double? longitude,
  }) async {
    lastOrderStatusUpdate = status;
    lastStatusLat = latitude;
    final idx = orders.indexWhere((o) => o.id == id);
    if (idx != -1) {
      orders[idx] = orders[idx].copyWith(status: status);
    }
  }

  @override
  Future<HalanOrderModel?> assignOrderCourier(
    String id, {
    required String courierId,
    String? notes,
  }) async {
    assignedCalls.add((id, courierId));
    final idx = orders.indexWhere((o) => o.id == id);
    if (idx != -1) {
      final courier = users.where((u) => u.id == courierId).firstOrNull;
      orders[idx] = orders[idx].copyWith(
        courierId: courierId,
        courierName: courier?.name ?? 'مندوب',
      );
      return orders[idx];
    }
    return null;
  }

  @override
  Future<void> autoAssignOrder(String id) async {
    autoAssignCalls += 1;
  }

  @override
  Future<HalanOrderModel?> publishOrder(String id) async {
    publishCalls += 1;
    return getOrderById(id);
  }

  @override
  Future<CreateHalanOrderResult> createOrder(
    Map<String, dynamic> payload,
  ) async {
    lastCreatePayload = payload;
    return const CreateHalanOrderResult(
      splitMode: true,
      bookingIds: ['b1', 'b2'],
      message: 'تم الإنشاء',
    );
  }

  @override
  Future<HalanOrderModel?> updateOrder(
    String id,
    Map<String, dynamic> payload,
  ) async {
    lastUpdateOrderPayload = payload;
    return getOrderById(id);
  }

  @override
  Future<List<HalanOrderModel>> getCourierHistory({
    String period = 'today',
    String? courierId,
    String? customDate,
  }) async {
    lastHistoryPeriod = period;
    return List<HalanOrderModel>.from(historyOrders);
  }
}

Widget _wrap(
  Widget child, {
  required AuthSessionState session,
  required _FakePartnerRepository repo,
  _FakeProvidersRepository? providersRepo,
  _FakeSocketService? socket,
  _FakeLocationAdapter? locationAdapter,
}) {
  return ProviderScope(
    overrides: [
      authSessionProvider.overrideWith(() => _StubAuthSessionNotifier(session)),
      partnerRepositoryProvider.overrideWithValue(repo),
      if (providersRepo != null)
        providersRepositoryProvider.overrideWithValue(providersRepo),
      socketServiceProvider.overrideWithValue(socket ?? _FakeSocketService()),
      notificationsRepositoryProvider
          .overrideWithValue(_FakeNotificationsRepo()),
      courierLocationAdapterProvider
          .overrideWithValue(locationAdapter ?? _FakeLocationAdapter()),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      home: child,
    ),
  );
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Phase 5B Unit Helpers & Parsing Tests', () {
    test('filterHalanOrders handles all 9 tabs, effective readiness, and search',
        () {
      final now = DateTime(2026, 6, 15, 12);
      final orders = [
        HalanOrderModel(
          id: '1',
          displayId: '101',
          orderNumber: 'ORD-101',
          customerName: 'أحمد حسن',
          customerPhone: '01012345678',
          deliveryAddress: 'الحي الأول',
          status: 'pending',
          source: 'manual',
          createdAt: now,
        ),
        HalanOrderModel(
          id: '2',
          displayId: '102',
          orderNumber: 'ORD-102',
          customerName: 'سارة علي',
          customerPhone: '01112345678',
          deliveryAddress: 'الحي الثاني',
          status: 'confirmed',
          source: 'qareeblak',
          subOrders: const [
            HalanSubOrderModel(
              id: 's1',
              providerName: 'مطعم النيل',
              status: 'completed',
            ),
          ],
          providersReadyForPickup: true,
          createdAt: now,
        ),
        HalanOrderModel(
          id: '3',
          displayId: '103',
          orderNumber: 'ORD-103',
          customerName: 'منى كامل',
          customerPhone: '01212345678',
          deliveryAddress: 'المنطقة المركزية',
          status: 'confirmed',
          source: 'qareeblak',
          providersReadyForPickup: false,
          createdAt: now,
        ),
        HalanOrderModel(
          id: '4',
          displayId: '104',
          orderNumber: 'ORD-104',
          customerName: 'كريم محمود',
          customerPhone: '01512345678',
          deliveryAddress: 'الجامعة',
          status: 'in_transit',
          source: 'whatsapp',
          createdAt: now,
        ),
        HalanOrderModel(
          id: '5',
          displayId: '105',
          orderNumber: 'ORD-105',
          customerName: 'نور الدين',
          customerPhone: '01099887766',
          deliveryAddress: 'ابني بيتك',
          status: 'delivered',
          source: 'qareeblak',
          isEdited: true,
          createdAt: now,
        ),
        HalanOrderModel(
          id: '6',
          displayId: '106',
          orderNumber: 'ORD-106',
          customerName: 'عميل شحن',
          customerPhone: '01000011122',
          deliveryAddress: 'الحي الثالث',
          status: 'pending',
          source: 'extra_service',
          orderType: 'extra_service',
          notes: 'خدمات إضافية - شحن كهرباء',
          createdAt: now,
        ),
        HalanOrderModel(
          id: '7',
          displayId: '107',
          orderNumber: 'ORD-107',
          customerName: 'ملغي',
          customerPhone: '01000000000',
          deliveryAddress: 'الحي الرابع',
          status: 'cancelled',
          source: 'manual',
          createdAt: now,
        ),
      ];

      expect(filterHalanOrders(orders, HalanOrderFilter.all).length, 7);
      expect(
        filterHalanOrders(orders, HalanOrderFilter.extraServices)
            .map((e) => e.id),
        ['6'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.pending).map((e) => e.id),
        ['1', '6'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.preparing).map((e) => e.id),
        ['3'],
      );
      // Order 2 is promoted to ready_for_pickup via subOrders + providersReadyForPickup!
      expect(
        filterHalanOrders(orders, HalanOrderFilter.ready).map((e) => e.id),
        ['2'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.inTransit).map((e) => e.id),
        ['4'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.delivered).map((e) => e.id),
        ['5'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.edited).map((e) => e.id),
        ['5'],
      );
      expect(
        filterHalanOrders(orders, HalanOrderFilter.cancelled).map((e) => e.id),
        ['7'],
      );
      expect(
        filterHalanOrders(
          orders,
          HalanOrderFilter.all,
          searchQuery: 'كريم',
        ).map((e) => e.id),
        ['4'],
      );
    });

    test('nextCourierOrderAction & formatEgyptWhatsAppNumber work accurately',
        () {
      final now = DateTime(2026, 6, 15, 12);
      final unassigned = HalanOrderModel(
        id: '1',
        displayId: '1',
        orderNumber: '1',
        customerName: 'ع',
        customerPhone: '01012345678',
        deliveryAddress: 'ع',
        status: 'pending',
        source: 'manual',
        createdAt: now,
      );
      final accept = nextCourierOrderAction(unassigned)!;
      expect(accept.isAcceptAction, true);
      expect(accept.nextStatus, 'assigned');

      final blockedPickup = unassigned.copyWith(
        courierId: '5',
        status: 'assigned',
        providersReadyForPickup: false,
      );
      final pickupAction = nextCourierOrderAction(blockedPickup)!;
      expect(pickupAction.nextStatus, 'picked_up');
      expect(pickupAction.blockedByProviders, true);

      final deliverNeedsFee = unassigned.copyWith(
        courierId: '5',
        status: 'in_transit',
        deliveryFee: 0,
      );
      final deliverAction = nextCourierOrderAction(deliverNeedsFee)!;
      expect(deliverAction.nextStatus, 'delivered');
      expect(deliverAction.requiresDeliveryFee, true);

      final delivered = deliverNeedsFee.copyWith(status: 'delivered');
      expect(nextCourierOrderAction(delivered), isNull);

      expect(formatEgyptWhatsAppNumber('01012345678'), '201012345678');
      expect(formatEgyptWhatsAppNumber('+20 111 222 3334'), '201112223334');
    });

    test('HalanOrderModel.fromJson parses sub_orders & stringified items', () {
      final parsed = HalanOrderModel.fromJson({
        'id': 99,
        'display_id': '9901',
        'customer_name': 'خالد',
        'customer_phone': '01011112222',
        'delivery_address': 'شارع 9',
        'status': 'confirmed',
        'source': 'qareeblak',
        'providers_ready_for_pickup': false,
        'sub_orders': [
          {
            'id': 11,
            'provider_id': 7,
            'provider_name': 'سوبر ماركت البركة',
            'status': 'confirmed',
            'items': jsonEncode([
              {'name': 'مياه', 'price': 10, 'quantity': 2},
            ]),
            'price': 20,
          },
        ],
      });

      expect(parsed.providersReadyForPickup, false);
      expect(parsed.subOrders.length, 1);
      expect(parsed.subOrders.first.providerName, 'سوبر ماركت البركة');
      expect(parsed.subOrders.first.items.first.name, 'مياه');
      expect(parsed.subOrders.first.items.first.lineTotal, 20);
    });
  });

  group('Phase 5B Partner Operations & Driver Widget Tests', () {
    testWidgets(
      'PartnerDriverScreen under TrackingGuard updates status, availability, pricing, order progression & map view',
      (tester) async {
        final futureExpiry = DateTime.now()
            .add(const Duration(hours: 12))
            .millisecondsSinceEpoch
            .toString();
        SharedPreferences.setMockInitialValues({
          'location_activation_expiry': futureExpiry,
        });

        final repo = _FakePartnerRepository(
          users: const [
            HalanUserModel(
              id: '5',
              name: 'كابتن كريم',
              username: 'kareem',
              role: 'courier',
              isAvailable: true,
              courierStatus: 'متاح',
            ),
          ],
          orders: [
            HalanOrderModel(
              id: '201',
              displayId: '2010',
              orderNumber: '2010',
              customerName: 'عميل سائق',
              customerPhone: '01099887766',
              pickupAddress: 'مطعم قريبلك',
              deliveryAddress: 'الحي الثاني فيلا 8',
              pickupLat: 27.275,
              pickupLng: 31.305,
              deliveryLat: 27.28,
              deliveryLng: 31.31,
              status: 'assigned',
              source: 'manual',
              courierId: '5',
              courierName: 'كابتن كريم',
              deliveryFee: 25,
              providersReadyForPickup: true,
              createdAt: DateTime(2026, 6, 15, 10),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const TrackingGuard(child: PartnerDriverScreen()),
            session: const AuthSessionState(
              isInitialized: true,
              isAuthenticated: true,
              isHalanSession: true,
              role: UserRole.partnerCourier,
              userId: '5',
              name: 'كابتن كريم',
            ),
            repo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('#2010'), findsOneWidget);
        expect(find.text('عميل سائق'), findsOneWidget);

        // Switch courier status chip
        await tester.tap(find.text('مشغول'));
        await tester.pumpAndSettle();
        expect(repo.lastCourierStatusUpdate, 'مشغول');

        // Toggle availability switch
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(repo.lastAvailabilityUpdate, false);

        // Expand & save inline delivery fee
        await tester.tap(find.text('تعديل التوصيل'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'رسوم التوصيل (ج.م)'),
          '40',
        );
        await tester.tap(find.text('حفظ التسعير'));
        await tester.pumpAndSettle();
        expect(repo.lastSavedDeliveryFee, 40);

        // Advance status (assigned -> picked_up)
        await tester.tap(find.text('تم الاستلام من المتجر'));
        await tester.pumpAndSettle();
        expect(repo.lastOrderStatusUpdate, 'picked_up');
        expect(repo.lastStatusLat, 27.27);

        // Toggle to Map view and verify FlutterMap renders cleanly
        await tester.tap(find.byIcon(LucideIcons.map));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(FlutterMap), findsOneWidget);
      },
    );

    testWidgets(
      'DriverDetailsScreen & PartnerStatsScreen render KPIs and period switching',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final now = DateTime.now();
        final repo = _FakePartnerRepository(
          users: const [
            HalanUserModel(
              id: '8',
              name: 'مندوب ماهر',
              username: 'maher',
              phone: '01234567890',
              role: 'courier',
              isAvailable: true,
              courierStatus: 'متاح',
            ),
          ],
          orders: [
            HalanOrderModel(
              id: '301',
              displayId: '3010',
              orderNumber: '3010',
              customerName: 'عميل ماهر',
              customerPhone: '01011223344',
              deliveryAddress: 'الحي الأول',
              status: 'delivered',
              source: 'qareeblak',
              courierId: '8',
              deliveryFee: 30,
              totalPrice: 180,
              createdAt: now,
            ),
          ],
          historyOrders: [
            HalanOrderModel(
              id: '401',
              displayId: '4010',
              orderNumber: '4010',
              customerName: 'عميل إحصائيات',
              customerPhone: '01055667788',
              deliveryAddress: 'الحي الثالث',
              status: 'delivered',
              source: 'manual',
              courierId: '8',
              deliveryFee: 45,
              totalPrice: 245,
              createdAt: now,
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const DriverDetailsScreen(driverId: '8'),
            session: const AuthSessionState(
              isInitialized: true,
              isAuthenticated: true,
              isHalanSession: true,
              role: UserRole.partnerSupervisor,
              userId: '2',
            ),
            repo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('مندوب ماهر'), findsWidgets);
        expect(find.text('#3010 • عميل ماهر'), findsOneWidget);
        expect(find.text('التتبع المباشر'), findsOneWidget);

        // Now pump PartnerStatsScreen
        await tester.pumpWidget(
          _wrap(
            const PartnerStatsScreen(),
            session: const AuthSessionState(
              isInitialized: true,
              isAuthenticated: true,
              isHalanSession: true,
              role: UserRole.partnerCourier,
              userId: '8',
            ),
            repo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(repo.lastHistoryPeriod, 'today');
        expect(find.text('#4010 • عميل إحصائيات'), findsOneWidget);

        await tester.tap(find.text('هذا الشهر'));
        await tester.pumpAndSettle();
        expect(repo.lastHistoryPeriod, 'month');
      },
    );

    testWidgets(
      'PartnerOrdersScreen filters 9 tabs & performs long-press bulk courier assign',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakePartnerRepository(
          users: const [
            HalanUserModel(
              id: '12',
              name: 'كابتن طارق',
              username: 'tarek',
              role: 'courier',
            ),
          ],
          orders: [
            HalanOrderModel(
              id: '501',
              displayId: '5010',
              orderNumber: '5010',
              customerName: 'عميل معلق',
              customerPhone: '01011111111',
              deliveryAddress: 'عنوان 1',
              status: 'pending',
              source: 'manual',
              createdAt: DateTime(2026, 6, 15, 9),
            ),
            HalanOrderModel(
              id: '502',
              displayId: '5020',
              orderNumber: '5020',
              customerName: 'عميل توصيل',
              customerPhone: '01022222222',
              deliveryAddress: 'عنوان 2',
              status: 'in_transit',
              source: 'whatsapp',
              createdAt: DateTime(2026, 6, 15, 10),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const PartnerOrdersScreen(),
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

        expect(find.text('#5010'), findsOneWidget);
        expect(find.text('#5020'), findsOneWidget);

        // Switch filter tab to 'قيد الانتظار'
        await tester.tap(find.widgetWithText(ChoiceChip, 'قيد الانتظار'));
        await tester.pumpAndSettle();
        expect(find.text('#5010'), findsOneWidget);
        expect(find.text('#5020'), findsNothing);

        // Long press order card to enter multi-select mode
        await tester.longPress(find.text('#5010'));
        await tester.pumpAndSettle();
        expect(find.text('تم تحديد 1 طلب'), findsOneWidget);

        await tester.tap(find.text('تعيين مندوب'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('كابتن طارق'));
        await tester.pumpAndSettle();

        expect(repo.assignedCalls, [('501', '12')]);
      },
    );

    testWidgets(
      'CreatePartnerOrderScreen supports ProviderSearchDropdown split-mode & submit',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakePartnerRepository(
          products: const [
            HalanProductModel(id: 'p1', name: 'بيتزا مارجريتا'),
          ],
        );
        final providersRepo = _FakeProvidersRepository(const [
          ProviderSearchResult(
            id: 'prv-1',
            name: 'مطعم الشام',
            category: 'مطاعم',
          ),
          ProviderSearchResult(
            id: 'prv-2',
            name: 'ماركت النيل',
            category: 'سوبر ماركت',
          ),
        ]);

        await tester.pumpWidget(
          _wrap(
            const CreatePartnerOrderScreen(),
            session: const AuthSessionState(
              isInitialized: true,
              isAuthenticated: true,
              isHalanSession: true,
              role: UserRole.partnerOwner,
              userId: '1',
            ),
            repo: repo,
            providersRepo: providersRepo,
          ),
        );
        await tester.pumpAndSettle();

        // Fill customer & delivery
        await tester.enterText(
          find.widgetWithText(TextFormField, 'اسم العميل *'),
          'محمود فتحي',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'رقم الهاتف *'),
          '01033445566',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'عنوان التوصيل *'),
          'الحي الخامس ش 4',
        );

        // Scroll to product & pick quick suggestion chip
        await tester.scrollUntilVisible(
          find.text('بيتزا مارجريتا'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -100));
        await tester.pumpAndSettle();
        await tester.tap(find.text('بيتزا مارجريتا'));
        await tester.pumpAndSettle();

        // Search provider 1 via ProviderSearchDropdown
        await tester.scrollUntilVisible(
          find.widgetWithText(TextField, 'ابحث عن متجر أو مقدم خدمة...'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -100));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'ابحث عن متجر أو مقدم خدمة...'),
          'الشام',
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text('مطعم الشام'), findsOneWidget);
        await tester.tap(find.text('مطعم الشام'));
        await tester.pumpAndSettle();

        // Add second item row and pick second provider to activate split-mode banner
        await tester.scrollUntilVisible(
          find.text('إضافة صنف'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('إضافة صنف'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.widgetWithText(TextField, 'ابحث عن متجر أو مقدم خدمة...'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'ابحث عن متجر أو مقدم خدمة...'),
          'النيل',
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ماركت النيل'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.textContaining('وضع التقسيم التلقائي'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('وضع التقسيم التلقائي'), findsOneWidget);

        // Submit form
        await tester.scrollUntilVisible(
          find.text('تأكيد وإنشاء الطلب'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تأكيد وإنشاء الطلب'));
        await tester.pumpAndSettle();

        expect(repo.lastCreatePayload, isNotNull);
        expect(repo.lastCreatePayload!['customerName'], 'محمود فتحي');
      },
    );

    testWidgets(
      'PartnerOrderDetailScreen shows sub-orders & triggers autoAssign/publish',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakePartnerRepository(
          users: const [
            HalanUserModel(
              id: '12',
              name: 'كابتن طارق',
              username: 'tarek',
              role: 'courier',
            ),
          ],
          orders: [
            HalanOrderModel(
              id: '701',
              displayId: '7010',
              orderNumber: '7010',
              customerName: 'هدى نبيل',
              customerPhone: '01099001122',
              pickupAddress: 'مطعم النخيل',
              deliveryAddress: 'ابني بيتك قطاع ب',
              status: 'pending',
              source: 'manual',
              deliveryFee: 25,
              items: const [
                HalanOrderItemModel(name: 'سندوتش شاورما', price: 75, quantity: 2),
              ],
              subOrders: const [
                HalanSubOrderModel(
                  id: 's-1',
                  providerName: 'مطعم النخيل',
                  status: 'confirmed',
                  items: [
                    HalanOrderItemModel(
                      name: 'سندوتش شاورما',
                      price: 75,
                      quantity: 2,
                    ),
                  ],
                  price: 150,
                ),
              ],
              createdAt: DateTime(2026, 6, 15, 11),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const PartnerOrderDetailScreen(orderId: '701'),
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

        expect(find.text('#7010'), findsOneWidget);
        expect(find.text('مطعم النخيل'), findsOneWidget);
        expect(find.text('الإجمالي الفرعي: 150 ج.م'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('تعيين تلقائي'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تعيين تلقائي'));
        await tester.pumpAndSettle();
        expect(repo.autoAssignCalls, 1);

        await tester.tap(find.text('نشر للمناديب'));
        await tester.pumpAndSettle();
        expect(repo.publishCalls, 1);
      },
    );

    testWidgets(
      'EditPartnerOrderScreen saves updated manual order payload',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakePartnerRepository(
          users: const [
            HalanUserModel(
              id: '12',
              name: 'كابتن طارق',
              username: 'tarek',
              role: 'courier',
            ),
          ],
          orders: [
            HalanOrderModel(
              id: '701',
              displayId: '7010',
              orderNumber: '7010',
              customerName: 'هدى نبيل',
              customerPhone: '01099001122',
              pickupAddress: 'مطعم النخيل',
              deliveryAddress: 'ابني بيتك قطاع ب',
              status: 'pending',
              source: 'manual',
              deliveryFee: 25,
              items: const [
                HalanOrderItemModel(name: 'سندوتش شاورما', price: 75, quantity: 2),
              ],
              createdAt: DateTime(2026, 6, 15, 11),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const EditPartnerOrderScreen(orderId: '701'),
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

        expect(find.text('هدى نبيل'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('حفظ التعديلات'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ التعديلات'));
        await tester.pumpAndSettle();

        expect(repo.lastUpdateOrderPayload, isNotNull);
        expect(repo.lastUpdateOrderPayload!['customerName'], 'هدى نبيل');
      },
    );
  });
}
