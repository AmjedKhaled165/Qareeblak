import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/api_exceptions.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/admin/data/admin_repository.dart';
import 'package:qareeblak_app/features/admin/domain/admin_models.dart';
import 'package:qareeblak_app/features/admin/presentation/live/admin_live_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/orders/admin_orders_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/overview/admin_overview_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/overview/admin_requests_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/shell/admin_security_gate_provider.dart';
import 'package:qareeblak_app/features/admin/presentation/shell/admin_shell_scaffold.dart';
import 'package:qareeblak_app/features/admin/presentation/users/admin_users_screen.dart';
import 'package:qareeblak_app/features/explore/data/providers_repository.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;

  @override
  Future<void> setQareeblakSession({
    required String accessToken,
    required Map<String, dynamic> user,
    bool isGuest = false,
  }) async {
    state = state.copyWith(
      isInitialized: true,
      isAuthenticated: true,
      role: UserRole.admin,
      name: user['name']?.toString(),
    );
  }
}

class _VerifiedGateNotifier extends AdminSecurityGateNotifier {
  @override
  AdminSecurityGateState build() => const AdminSecurityGateState(
        isInitialized: true,
        isVerified: true,
      );
}

class _FakeSocketService extends SocketService {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  bool joinedManagers = false;

  @override
  void joinManagersFleet() {
    joinedManagers = true;
  }

  @override
  void leaveManagersFleet() {
    joinedManagers = false;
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

  void simulate(String event, dynamic payload) {
    for (final h in handlers[event] ?? const []) {
      h(payload);
    }
  }
}

class _FakeDio404 extends DioClient {
  _FakeDio404()
      : super(
          storage: SecureStorageService(),
          onSessionExpired: () async {},
        );

  @override
  Future<Response<T>> request<T>(
    String path, {
    String method = 'GET',
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    bool suppressAuthError = false,
  }) async {
    throw const ApiException(
      message: 'Not found',
      statusCode: 404,
    );
  }
}

class _FakeProvidersRepository extends ProvidersRepository {
  _FakeProvidersRepository(this._providers)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<ProviderModel> _providers;

  @override
  Future<ProvidersPageResponse> getProviders({
    String? lastId,
    int limit = 50,
    double? lastRating,
    String? category,
  }) async {
    return ProvidersPageResponse(
      providers: List<ProviderModel>.from(_providers),
    );
  }
}

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository({
    AdminStatsModel? stats,
    List<ProviderJoinRequestModel>? requests,
    List<AdminOrderModel>? orders,
    List<AdminUserModel>? users,
    List<AvailableCourierModel>? couriers,
  })  : stats = stats ?? const AdminStatsModel(),
        requests = List<ProviderJoinRequestModel>.from(requests ?? const []),
        orders = List<AdminOrderModel>.from(orders ?? const []),
        users = List<AdminUserModel>.from(users ?? const []),
        couriers = List<AvailableCourierModel>.from(couriers ?? const []),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final AdminStatsModel stats;
  final List<ProviderJoinRequestModel> requests;
  final List<AdminOrderModel> orders;
  final List<AdminUserModel> users;
  final List<AvailableCourierModel> couriers;

  int loginVerifyCalls = 0;
  int approveCalls = 0;
  int rejectCalls = 0;
  int deleteProviderCalls = 0;
  double? lastForceEditPrice;
  String? lastReassignCourierId;
  (String status, String reason)? lastForceStatus;
  bool returnUnsupportedDeleteOrder = true;
  (String id, bool banned, String? reason)? lastBanCall;
  Map<String, String?>? lastEditUserCall;
  String? lastResetPassword;

  @override
  Future<AdminLoginCheckResult> verifyAdminLogin({
    required String identifier,
    required String password,
  }) async {
    loginVerifyCalls += 1;
    if (identifier == 'admin@qareeblak.com' && password == 'ValidPass#2026') {
      return const AdminLoginCheckResult(
        ok: true,
        token: 'tok-admin',
        user: {
          'id': '1',
          'name': 'المسؤول الأول',
          'email': 'admin@qareeblak.com',
          'user_type': 'admin',
        },
      );
    }
    return const AdminLoginCheckResult(
      ok: false,
      errorMessage: 'كلمة المرور غير صحيحة',
    );
  }

  @override
  Future<AdminStatsModel> getStats() async => stats;

  @override
  Future<List<ProviderJoinRequestModel>> getJoinRequests() async =>
      List<ProviderJoinRequestModel>.from(requests);

  @override
  Future<void> approveJoinRequest(String id) async {
    approveCalls += 1;
    final idx = requests.indexWhere((r) => r.id == id);
    if (idx != -1) {
      final old = requests[idx];
      requests[idx] = ProviderJoinRequestModel(
        id: old.id,
        name: old.name,
        email: old.email,
        phone: old.phone,
        category: old.category,
        location: old.location,
        status: 'approved',
      );
    }
  }

  @override
  Future<void> rejectJoinRequest(String id) async {
    rejectCalls += 1;
  }

  @override
  Future<void> deleteProvider(String id) async {
    deleteProviderCalls += 1;
  }

  @override
  Future<AdminOrdersPage> getOrders({
    int? page,
    String? lastId,
    int limit = 25,
    String? status,
    String? type,
    String? search,
    String? dateFrom,
    String? dateTo,
  }) async {
    final filtered = orders.where((o) {
      if (status != null && status.isNotEmpty && o.status != status) {
        return false;
      }
      if (type != null && type.isNotEmpty && o.orderType != type) return false;
      if (search != null && search.isNotEmpty) {
        final q = search.toLowerCase();
        return o.customerName.toLowerCase().contains(q) ||
            o.displayId.toLowerCase().contains(q) ||
            o.providerName.toLowerCase().contains(q);
      }
      return true;
    }).toList();
    return AdminOrdersPage(orders: List<AdminOrderModel>.from(filtered));
  }

  @override
  Future<AdminOrderModel> getOrderById(String id) async {
    return orders.firstWhere((o) => o.id == id);
  }

  @override
  Future<List<AvailableCourierModel>> getAvailableCouriers() async =>
      List<AvailableCourierModel>.from(couriers);

  @override
  Future<void> forceEditOrder(
    String id, {
    double? price,
    double? deliveryFee,
    String? notes,
    List<AdminOrderItemModel>? items,
  }) async {
    lastForceEditPrice = price;
  }

  @override
  Future<void> reassignOrder(
    String id, {
    String? courierId,
    String? providerId,
  }) async {
    lastReassignCourierId = courierId;
  }

  @override
  Future<void> forceOrderStatus(
    String id, {
    required String status,
    required String reason,
  }) async {
    lastForceStatus = (status, reason);
  }

  @override
  Future<AdminEndpointResult> deleteOrder(
    String id, {
    bool hard = false,
  }) async {
    if (returnUnsupportedDeleteOrder) {
      return const AdminEndpointResult(
        success: false,
        isUnsupportedEndpoint: true,
        message: 'حذف الطلبات غير متاح حالياً على الخادم.',
      );
    }
    return const AdminEndpointResult(success: true, message: 'تم الحذف');
  }

  @override
  Future<AdminUsersPage> getUsers({
    int page = 1,
    int limit = 25,
    String? type,
    String? search,
    bool? banned,
  }) async {
    final filtered = users.where((u) {
      if (type != null && type.isNotEmpty && u.userType != type) return false;
      if (banned != null && u.isBanned != banned) return false;
      if (search != null && search.isNotEmpty) {
        final q = search.toLowerCase();
        return u.name.toLowerCase().contains(q) ||
            u.email.toLowerCase().contains(q);
      }
      return true;
    }).toList();
    return AdminUsersPage(
      users: List<AdminUserModel>.from(filtered),
      page: page,
      total: filtered.length,
      totalPages: 1,
    );
  }

  @override
  Future<AdminUserModel> getUserById(String id) async {
    return users.firstWhere((u) => u.id == id);
  }

  @override
  Future<void> banUser(
    String id, {
    required bool isBanned,
    String? reason,
  }) async {
    lastBanCall = (id, isBanned, reason);
  }

  @override
  Future<void> editUser(
    String id, {
    String? name,
    String? phone,
    String? email,
  }) async {
    lastEditUserCall = {'name': name, 'phone': phone, 'email': email};
  }

  @override
  Future<void> resetUserPassword(
    String id, {
    required String newPassword,
  }) async {
    lastResetPassword = newPassword;
  }
}

Widget _wrap(
  Widget child, {
  required _FakeAdminRepository adminRepo,
  _FakeProvidersRepository? providersRepo,
  _FakeSocketService? socket,
  bool verifiedGate = true,
}) {
  return ProviderScope(
    overrides: [
      authSessionProvider.overrideWith(
        () => _StubAuthSessionNotifier(
          const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            role: UserRole.admin,
            userId: '1',
            name: 'مسؤول أعلى',
          ),
        ),
      ),
      adminRepositoryProvider.overrideWithValue(adminRepo),
      if (providersRepo != null)
        providersRepositoryProvider.overrideWithValue(providersRepo),
      socketServiceProvider.overrideWithValue(socket ?? _FakeSocketService()),
      if (verifiedGate)
        adminSecurityGateProvider.overrideWith(_VerifiedGateNotifier.new),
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

  group('Phase 6A Admin Domain & Security Gate Unit Tests', () {
    test('AdminStatsModel, AdminOrderModel, AdminUserModel & LiveEvent parse cleanly',
        () {
      final nestedStats = AdminStatsModel.fromJson({
        'summary': {
          'total_users': 120,
          'total_providers': 24,
          'total_bookings': 450,
          'total_revenue': 18500,
          'pending_complaints': 3,
        },
        'bookingStats': [
          {'status': 'pending', 'count': 7},
          {'status': 'picked_up', 'count': 4},
        ],
        'topProviders': [
          {
            'id': 5,
            'name': 'مطعم الشام',
            'total_orders': 40,
            'total_revenue': 6400,
          },
        ],
      });
      expect(nestedStats.totalUsers, 120);
      expect(nestedStats.totalProviders, 24);
      expect(nestedStats.totalRevenue, 18500);
      expect(nestedStats.pendingOrdersCount, 7);
      expect(nestedStats.deliveringOrders, 4);
      expect(nestedStats.topProviders.first.name, 'مطعم الشام');

      final order = AdminOrderModel.fromJson({
        'id': 88,
        'display_id': '880',
        'customer_name': 'سمير',
        'customer_phone': '01012345678',
        'provider_name': 'صيدلية مصر',
        'status': 'delivering',
        'price': 100,
        'delivery_fee': 20,
        'items': '[{"name":"دواء","price":100,"quantity":1}]',
      });
      expect(order.grandTotal, 120);
      expect(order.arabicStatusLabel, 'قيد التوصيل');
      expect(order.items.first.name, 'دواء');

      final live = AdminLiveEventModel.fromSocket('new_booking', {
        'bookingId': 55,
        'customerName': 'منى',
        'status': 'pending',
      });
      expect(live.orderId, '55');
      expect(live.category, AdminLiveEventCategory.bookings);
    });

    test('AdminRepository.deleteOrder handles 404 gracefully without crashing',
        () async {
      final repo = AdminRepository(_FakeDio404());
      final result = await repo.deleteOrder('99');
      expect(result.success, false);
      expect(result.isUnsupportedEndpoint, true);
      expect(result.message, contains('غير متاح حالياً'));
    });

    test('AdminSecurityGateNotifier locks after 3 failed attempts & unlocks on valid login',
        () async {
      SharedPreferences.setMockInitialValues({});
      final repo = _FakeAdminRepository();
      final container = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith(
            () => _StubAuthSessionNotifier(
              const AuthSessionState(
                isInitialized: true,
                isAuthenticated: true,
                role: UserRole.admin,
                userId: '1',
              ),
            ),
          ),
          adminRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final gate = container.read(adminSecurityGateProvider.notifier);
      final t0 = DateTime(2026, 6, 15, 12, 0, 0);

      expect(
        await gate.submitCredentials(
          identifier: 'admin@qareeblak.com',
          password: 'wrong',
          now: t0,
        ),
        false,
      );
      expect(
        await gate.submitCredentials(
          identifier: 'admin@qareeblak.com',
          password: 'wrong',
          now: t0.add(const Duration(seconds: 2)),
        ),
        false,
      );
      expect(
        await gate.submitCredentials(
          identifier: 'admin@qareeblak.com',
          password: 'wrong',
          now: t0.add(const Duration(seconds: 4)),
        ),
        false,
      );

      final lockedState = container.read(adminSecurityGateProvider);
      expect(lockedState.failedAttempts, 3);
      expect(lockedState.isLockedOut(t0.add(const Duration(seconds: 10))), true);
      expect(repo.loginVerifyCalls, 3);

      // Subsequent attempt while locked should NOT hit verifyAdminLogin
      expect(
        await gate.submitCredentials(
          identifier: 'admin@qareeblak.com',
          password: 'ValidPass#2026',
          now: t0.add(const Duration(seconds: 10)),
        ),
        false,
      );
      expect(repo.loginVerifyCalls, 3);

      // After 30s lockout expires, valid login unlocks
      expect(
        await gate.submitCredentials(
          identifier: 'admin@qareeblak.com',
          password: 'ValidPass#2026',
          now: t0.add(const Duration(seconds: 40)),
        ),
        true,
      );
      expect(container.read(adminSecurityGateProvider).isVerified, true);
    });
  });

  group('Phase 6A Admin Widget Tests', () {
    testWidgets(
      'AdminShellScaffold shows Security Gate, locks after 3 failures & opens Drawer when unlocked',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(
            const AdminShellScaffold(
              title: 'لوحة المسؤول',
              currentPath: '/admin',
              body: Center(child: Text('محتوى محمي')),
            ),
            adminRepo: repo,
            verifiedGate: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('بوابة أمان وحماية مسؤول النظام'), findsOneWidget);
        expect(find.text('محتوى محمي'), findsNothing);

        await tester.enterText(
          find.widgetWithText(TextField, 'الاسم أو البريد الإلكتروني للمسؤول'),
          'admin@qareeblak.com',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'كلمة المرور المشفرة'),
          'bad',
        );

        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('تسجيل الدخول والتحقق الآمن'));
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('مغلق مؤقتاً'), findsOneWidget);

        // Unmount before pending 1s lockout timer outlives the test
        await tester.pumpWidget(const SizedBox());
        await tester.pump();

        // Verify unlocked state renders body and RTL Drawer sections
        await tester.pumpWidget(
          _wrap(
            const AdminShellScaffold(
              title: 'لوحة المسؤول',
              currentPath: '/admin',
              body: Center(child: Text('محتوى محمي')),
            ),
            adminRepo: repo,
            verifiedGate: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('محتوى محمي'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.text('المراقبة الحية'), findsOneWidget);
        expect(find.text('مركز الطلبات'), findsOneWidget);
        expect(find.text('إدارة المستخدمين'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminOverviewScreen renders KPIs & AdminRequestsScreen approves join request and deletes provider',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository(
          stats: const AdminStatsModel(
            totalUsers: 250,
            totalProviders: 32,
            totalBookings: 600,
            totalRevenue: 24500,
            pendingComplaints: 2,
          ),
          requests: const [
            ProviderJoinRequestModel(
              id: 'req-1',
              name: 'صيدلية الشفاء',
              email: 'shifa@mail.com',
              phone: '01012345678',
              category: 'صيدليات',
              location: 'الحي الأول',
              status: 'pending',
            ),
          ],
        );
        final providersRepo = _FakeProvidersRepository(const [
          ProviderModel(
            id: 'prv-9',
            name: 'مطعم النيل',
            category: 'مطاعم',
            location: 'الحي الثاني',
            rating: 4.8,
            reviewsCount: 12,
          ),
        ]);

        await tester.pumpWidget(
          _wrap(
            const AdminOverviewScreen(),
            adminRepo: repo,
            providersRepo: providersRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('250'), findsOneWidget);
        expect(find.text('24500 ج.م'), findsOneWidget);
        expect(
          find.text('يوجد 1 طلب انضمام معلق لمقدمي خدمات جدد'),
          findsOneWidget,
        );

        await tester.pumpWidget(
          _wrap(
            const AdminRequestsScreen(),
            adminRepo: repo,
            providersRepo: providersRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('صيدلية الشفاء'), findsOneWidget);
        await tester.tap(find.text('قبول'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('نعم، قبول'));
        await tester.pumpAndSettle();
        expect(repo.approveCalls, 1);

        // Switch to Registered Providers tab and delete provider
        await tester.tap(find.text('مقدمو الخدمات (1)'));
        await tester.pumpAndSettle();
        expect(find.text('مطعم النيل'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.trash2));
        await tester.pumpAndSettle();
        await tester.tap(find.text('نعم، احذف'));
        await tester.pumpAndSettle();
        expect(repo.deleteProviderCalls, 1);
      },
    );

    testWidgets(
      'AdminLiveScreen receives real-time Socket events and toggles Pause/Resume',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository(
          stats: const AdminStatsModel(
            activeCouriers: 9,
            deliveringOrders: 4,
            totalProviders: 20,
            totalUsers: 110,
          ),
        );
        final socket = _FakeSocketService();

        await tester.pumpWidget(
          _wrap(
            const AdminLiveScreen(),
            adminRepo: repo,
            socket: socket,
          ),
        );
        await tester.pumpAndSettle();

        expect(socket.joinedManagers, true);

        socket.simulate('new_booking', {
          'bookingId': '333',
          'customerName': 'عميل مباشر',
          'status': 'pending',
        });
        await tester.pump();

        expect(find.text('حجز جديد #333'), findsOneWidget);

        // Pause stream and verify incoming event is ignored
        await tester.tap(find.text('إيقاف مؤقت'));
        await tester.pump();
        socket.simulate('order-assigned', {'orderId': '444'});
        await tester.pump();
        expect(find.textContaining('444'), findsNothing);
      },
    );

    testWidgets(
      'AdminOrdersScreen opens God-Mode sheet for force-edit, reassign, force-status & graceful 404 delete',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository(
          couriers: const [
            AvailableCourierModel(
              id: '50',
              name: 'كابتن كريم',
              activeOrders: 1,
            ),
          ],
          orders: [
            AdminOrderModel(
              id: '901',
              displayId: '9010',
              orderNumber: '9010',
              customerName: 'طارق علي',
              customerPhone: '01099887766',
              providerName: 'سوبر ماركت البركة',
              status: 'pending',
              orderType: 'app',
              price: 120,
              deliveryFee: 20,
              items: const [
                AdminOrderItemModel(name: 'مياه', price: 60, quantity: 2),
              ],
              createdAt: DateTime(2026, 6, 15, 14),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const AdminOrdersScreen(currentPath: '/admin/orders'),
            adminRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('#9010'), findsOneWidget);
        await tester.tap(find.text('#9010'));
        await tester.pumpAndSettle();

        final sheetScroll = find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axis == Axis.vertical,
              ),
            )
            .first;

        // Try Delete Order -> verify graceful 404 Arabic message
        await tester.scrollUntilVisible(
          find.text('حذف الطلب'),
          200,
          scrollable: sheetScroll,
        );
        await tester.drag(sheetScroll, const Offset(0, -140));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حذف الطلب'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حذف'));
        await tester.pumpAndSettle();
        expect(find.textContaining('غير متاح حالياً'), findsOneWidget);

        // Switch to Force Edit
        await tester.ensureVisible(find.text('تعديل إجباري'));
        await tester.tap(find.text('تعديل إجباري'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'قيمة الطلب الإجمالية (ج.م)'),
          '175',
        );
        await tester.scrollUntilVisible(
          find.text('حفظ التعديل الإجباري'),
          200,
          scrollable: sheetScroll,
        );
        await tester.drag(sheetScroll, const Offset(0, -140));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ التعديل الإجباري'));
        await tester.pumpAndSettle();
        expect(repo.lastForceEditPrice, 175);

        // Switch to Reassign
        await tester.ensureVisible(find.text('إعادة التعيين'));
        await tester.tap(find.text('إعادة التعيين'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('بدون تغيير المندوب'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('كابتن كريم (1 طلبات)').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('تنفيذ إعادة التعيين'));
        await tester.pumpAndSettle();
        expect(repo.lastReassignCourierId, '50');

        // Switch to Force Status
        await tester.ensureVisible(find.text('تغيير الحالة'));
        await tester.tap(find.text('تغيير الحالة'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'سبب التغيير الإجباري *'),
          'تجاوز إداري لاختبار النظام',
        );
        await tester.tap(find.text('فرض الحالة الآن'));
        await tester.pumpAndSettle();
        expect(
          repo.lastForceStatus,
          ('pending', 'تجاوز إداري لاختبار النظام'),
        );
      },
    );

    testWidgets(
      'AdminUsersScreen filters users & AdminUserDetailsSheet bans, edits and resets password',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository(
          users: const [
            AdminUserModel(
              id: '77',
              name: 'ياسر محمد',
              email: 'yasser@mail.com',
              phone: '01012345678',
              userType: 'customer',
              isBanned: false,
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const AdminUsersScreen(currentPath: '/admin/users'),
            adminRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ياسر محمد'), findsOneWidget);
        await tester.tap(find.text('ياسر محمد'));
        await tester.pumpAndSettle();

        // Ban with reason
        await tester.enterText(
          find.widgetWithText(TextField, 'سبب الحظر *'),
          'إلغاء متكرر',
        );
        await tester.tap(find.text('حظر المستخدم'));
        await tester.pumpAndSettle();
        expect(repo.lastBanCall, ('77', true, 'إلغاء متكرر'));

        // Edit profile
        await tester.tap(find.text('تعديل'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'الاسم'),
          'ياسر أحمد',
        );
        await tester.tap(find.text('حفظ التعديلات'));
        await tester.pumpAndSettle();
        expect(repo.lastEditUserCall?['name'], 'ياسر أحمد');

        // Reset password enforcing strong rules
        await tester.tap(find.text('كلمة المرور'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'كلمة المرور الجديدة'),
          'weak',
        );
        await tester.tap(find.text('تعيين كلمة المرور'));
        await tester.pumpAndSettle();
        expect(repo.lastResetPassword, isNull);

        await tester.enterText(
          find.widgetWithText(TextField, 'كلمة المرور الجديدة'),
          'StrongPass#9',
        );
        await tester.tap(find.text('تعيين كلمة المرور'));
        await tester.pumpAndSettle();
        expect(repo.lastResetPassword, 'StrongPass#9');
      },
    );
  });
}
