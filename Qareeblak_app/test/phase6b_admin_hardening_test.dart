import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qareeblak_app/app.dart';
import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/api_endpoints.dart';
import 'package:qareeblak_app/core/network/connectivity_provider.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/notifications/push_notification_service.dart';
import 'package:qareeblak_app/core/router/app_routes.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/core/widgets/offline_banner.dart';
import 'package:qareeblak_app/features/admin/data/admin_repository.dart';
import 'package:qareeblak_app/features/admin/domain/admin_models.dart';
import 'package:qareeblak_app/features/admin/presentation/audit/admin_audit_log_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/catalog/admin_catalog_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/complaints/admin_complaints_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/finance/admin_finance_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/finance/admin_payouts_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/settings/admin_settings_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/shell/admin_security_gate_provider.dart';
import 'package:qareeblak_app/features/admin/presentation/wheel/admin_wheel_screen.dart';
import 'package:qareeblak_app/features/admin/presentation/zones/admin_zones_screen.dart';
import 'package:qareeblak_app/features/explore/data/providers_repository.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/partner/data/partner_repository.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;
}

class _VerifiedGateNotifier extends AdminSecurityGateNotifier {
  @override
  AdminSecurityGateState build() => const AdminSecurityGateState(
        isInitialized: true,
        isVerified: true,
      );
}

class _FakeHealthDioClient extends DioClient {
  _FakeHealthDioClient({required this.succeedHealth})
      : super(
          storage: SecureStorageService(),
          onSessionExpired: () async {},
        );

  bool succeedHealth;
  int healthCalls = 0;

  @override
  Future<Response<T>> request<T>(
    String path, {
    String method = 'GET',
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    if (path == ApiEndpoints.health) {
      healthCalls += 1;
    }
    if (!succeedHealth) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
        message: 'No internet',
      );
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'ok': true} as T,
    );
  }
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
  Future<ProvidersPageResponse> getProviders({
    String? lastId,
    int limit = 50,
    double? lastRating,
    String? category,
  }) async {
    return const ProvidersPageResponse(
      providers: [
        ProviderModel(
          id: '1',
          name: 'مطعم الشام',
          category: 'مطاعم',
          location: 'الحي الأول',
          rating: 4.9,
          reviewsCount: 10,
        ),
      ],
    );
  }
}

class _FakePartnerRepository extends PartnerRepository {
  _FakePartnerRepository()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<HalanProductModel> _products = [
    const HalanProductModel(id: '1', name: 'مياه معدنية'),
  ];

  @override
  Future<List<HalanProductModel>> getProducts() async =>
      List<HalanProductModel>.from(_products);

  @override
  Future<HalanProductModel> createProduct(String name) async {
    final added = HalanProductModel(id: '99', name: name);
    _products.add(added);
    return added;
  }

  @override
  Future<void> deleteProduct(String id) async {
    _products.removeWhere((p) => p.id == id);
  }
}

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  Map<String, dynamic>? lastCreatedPayout;
  final List<AdminWheelPrizeModel> wheelPrizes = [
    const AdminWheelPrizeModel(
      id: 'w1',
      name: 'خصم 20%',
      prizeType: 'discount_percent',
      prizeValue: 20,
      probability: 25,
      color: '#4F46E5',
    ),
  ];
  Map<String, dynamic>? lastCreatedWheelPrize;
  String? deletedWheelPrizeId;
  String? sentInvoiceOrderId;
  String? lastAuditActionFilter;
  int healthCheckCalls = 0;

  @override
  Future<AdminStatsModel> getStats() async => const AdminStatsModel(
        totalUsers: 150,
        totalProviders: 20,
        totalBookings: 400,
        totalRevenue: 15000,
      );

  @override
  Future<List<ProviderJoinRequestModel>> getJoinRequests() async => const [];

  @override
  Future<AdminFinanceSummaryModel> getFinanceSummary() async =>
      const AdminFinanceSummaryModel(
        totalRevenue: 50000,
        platformCommission: 5000,
        totalProviderEarnings: 45000,
        totalPayouts: 30000,
        completedOrders: 320,
      );

  @override
  Future<List<ProviderPerformanceModel>> getProvidersPerformance({
    int limit = 50,
    String? lastId,
  }) async =>
      const [
        ProviderPerformanceModel(
          providerId: '10',
          providerName: 'مطعم النيل',
          totalOrders: 60,
          completedOrders: 55,
          totalRevenue: 12000,
          commissionDue: 1200,
          totalPaid: 9000,
          netBalance: 1800,
        ),
      ];

  @override
  Future<Map<String, dynamic>> getProviderFinanceReport(String id) async =>
      {'total_payouts': 9000};

  @override
  Future<List<AdminOrderModel>> getProviderPerformanceOrders(
    String id, {
    int limit = 50,
    String? lastId,
  }) async =>
      [
        AdminOrderModel(
          id: '801',
          displayId: '8010',
          orderNumber: '8010',
          customerName: 'سالم',
          customerPhone: '01012345678',
          status: 'completed',
          price: 200,
          deliveryFee: 20,
          createdAt: DateTime(2026, 6, 15, 10),
        ),
      ];

  @override
  Future<List<AdminPayoutModel>> getPayouts({int limit = 50}) async => [
        AdminPayoutModel(
          id: 'PAY-1',
          providerId: '10',
          providerName: 'مطعم النيل',
          amount: 2500,
          method: 'bank_transfer',
          status: 'completed',
          createdAt: DateTime(2026, 6, 15),
        ),
      ];

  @override
  Future<void> createPayout({
    required String providerId,
    required double amount,
    String method = 'cash',
    String? reference,
  }) async {
    lastCreatedPayout = {
      'providerId': providerId,
      'amount': amount,
      'method': method,
      'reference': reference,
    };
  }

  @override
  Future<List<AdminWheelPrizeModel>> getWheelPrizes() async =>
      List<AdminWheelPrizeModel>.from(wheelPrizes);

  @override
  Future<void> createWheelPrize(Map<String, dynamic> payload) async {
    lastCreatedWheelPrize = payload;
    wheelPrizes.add(
      AdminWheelPrizeModel(
        id: 'w2',
        name: payload['name']?.toString() ?? 'جائزة',
        prizeType: payload['prize_type']?.toString() ?? 'discount_percent',
        prizeValue: (payload['prize_value'] as num?)?.toDouble() ?? 10,
      ),
    );
  }

  @override
  Future<void> deleteWheelPrize(String id) async {
    deletedWheelPrizeId = id;
    wheelPrizes.removeWhere((p) => p.id == id);
  }

  @override
  Future<List<Map<String, dynamic>>> getCatalogCategories() async => const [];

  @override
  Future<({List<AdminZoneModel> zones, bool isUnsupported})> getZones() async =>
      (zones: const <AdminZoneModel>[], isUnsupported: true);

  @override
  Future<({List<AdminComplaintModel> complaints, bool isUnsupported})>
      getComplaints() async =>
          (complaints: const <AdminComplaintModel>[], isUnsupported: true);

  @override
  Future<AdminAuditLogsPage> getAuditLogsPage({
    int page = 1,
    int limit = 30,
    String? action,
    String? userId,
    String? dateFrom,
  }) async {
    lastAuditActionFilter = action;
    final all = [
      AdminAuditLogModel(
        id: '1',
        adminName: 'المسؤول الأول',
        action: 'force_edit',
        entityType: 'order',
        entityId: '901',
        description: 'تعديل إجباري على رسوم التوصيل',
        ipAddress: '192.168.1.5',
        createdAt: DateTime(2026, 6, 15, 13),
      ),
      AdminAuditLogModel(
        id: '2',
        adminName: 'المسؤول الأول',
        action: 'ban',
        entityType: 'user',
        entityId: '44',
        description: 'حظر مستخدم مخالف',
        createdAt: DateTime(2026, 6, 15, 14),
      ),
    ];
    final filtered = action == null || action.isEmpty
        ? all
        : all.where((l) => l.action == action).toList();
    return AdminAuditLogsPage(logs: filtered, total: filtered.length);
  }

  @override
  Future<WhatsAppStatusModel> getWhatsAppStatus() async =>
      const WhatsAppStatusModel(
        connected: true,
        state: 'open',
        phoneNumber: '+201001122334',
      );

  @override
  Future<void> sendWhatsAppInvoice(String orderId) async {
    sentInvoiceOrderId = orderId;
  }

  @override
  Future<ServerHealthResult> checkServerHealth() async {
    healthCheckCalls += 1;
    return const ServerHealthResult(
      ok: true,
      message: 'الخادم يعمل بشكل طبيعي',
      latencyMs: 18,
    );
  }
}

Widget _wrap(
  Widget child, {
  required _FakeAdminRepository adminRepo,
  _FakeProvidersRepository? providersRepo,
  _FakePartnerRepository? partnerRepo,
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
      if (partnerRepo != null)
        partnerRepositoryProvider.overrideWithValue(partnerRepo),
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

  group('Phase 6B Hardening, Finance, Push & Connectivity Unit Tests', () {
    test('AdminFinanceSummaryModel & AdminWheelPrizeModel parse & compute cleanly',
        () {
      final summary = AdminFinanceSummaryModel.fromJson({
        'data': {
          'total_gross_value': 10000,
          'total_platform_commission': 1500,
          'total_provider_earnings': 8500,
          'total_payouts_made': 5000,
          'unpaid_bookings_count': 4,
        },
      });
      expect(summary.totalRevenue, 10000);
      expect(summary.platformCommission, 1500);
      expect(summary.totalProviderEarnings, 8500);
      expect(summary.totalPayouts, 5000);
      expect(summary.remainingPayouts, 3500);

      final prize = AdminWheelPrizeModel.fromJson({
        'id': 3,
        'name': 'توصيل مجاني',
        'prize_type': 'free_delivery',
        'prize_value': 0,
        'probability': 15,
        'color': '#10B981',
        'is_active': true,
      });
      expect(prize.arabicTypeLabel, 'توصيل مجاني');
      expect(prize.toJson()['prize_type'], 'free_delivery');
    });

    test('resolvePushDeepLink & PushNotificationService.initializeSafely work without Firebase config',
        () async {
      expect(
        resolvePushDeepLink({'type': 'chat_alert', 'consultationId': '42'}),
        '/chat/42',
      );
      expect(
        resolvePushDeepLink({
          'targetRole': 'partner',
          'halanOrderId': '909',
        }),
        '/partner/orders/909',
      );
      expect(
        resolvePushDeepLink({
          'targetRole': 'provider',
          'referenceId': '15',
        }),
        AppRoutes.providerDashboard,
      );
      expect(
        resolvePushDeepLink({'route': '/wheel'}),
        '/wheel',
      );

      final dio = _FakeHealthDioClient(succeedHealth: false);
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(dio)],
      );
      addTearDown(container.dispose);

      // Must complete cleanly without throwing even when server/Firebase absent
      await container
          .read(pushNotificationServiceProvider.notifier)
          .initializeSafely();
      final status = container.read(pushNotificationServiceProvider);
      expect(status.isInitialized, true);
      expect(status.isFirebaseConfigured, false);
    });

    test('ConnectivityNotifier transitions offline -> retry -> online', () async {
      final dio = _FakeHealthDioClient(succeedHealth: false);
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(dio)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(connectivityProvider.notifier);
      notifier.reportNetworkFailure('انقطع الاتصال');
      expect(container.read(connectivityProvider).isOffline, true);

      // Failed retry keeps offline
      expect(await notifier.retryConnection(), false);
      expect(container.read(connectivityProvider).isOffline, true);

      // Successful health probe restores online
      dio.succeedHealth = true;
      expect(await notifier.retryConnection(), true);
      expect(container.read(connectivityProvider).isOffline, false);
    });
  });

  group('Phase 6B Admin Screens & OfflineBanner Widget Tests', () {
    testWidgets(
      'AdminFinanceScreen & AdminPayoutsScreen render KPIs, drill-down sheet & create payout',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminFinanceScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('50000 ج.م'), findsOneWidget);
        expect(find.text('5000 ج.م'), findsOneWidget);
        expect(find.text('15000 ج.م'), findsOneWidget);
        expect(find.text('مطعم النيل'), findsOneWidget);

        // Open provider drill-down & close it cleanly
        await tester.tap(find.text('مطعم النيل'));
        await tester.pumpAndSettle();
        expect(find.text('التقرير المالي: مطعم النيل'), findsOneWidget);
        expect(find.text('#8010 • سالم'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'AdminPayoutsScreen lists payouts & creates new payout',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminPayoutsScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('2500 ج.م'), findsWidgets);
        await tester.tap(find.text('تسوية جديدة'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'المبلغ المصروف (ج.م) *'),
          '1200',
        );
        await tester.tap(find.text('تأكيد الصرف'));
        await tester.pumpAndSettle();

        expect(repo.lastCreatedPayout?['providerId'], '10');
        expect(repo.lastCreatedPayout?['amount'], 1200);
      },
    );

    testWidgets(
      'AdminWheelScreen performs create & delete prize CRUD',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminWheelScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('خصم 20%'), findsOneWidget);

        await tester.tap(find.text('إضافة جائزة'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'اسم الجائزة *'),
          'خصم جديد 50',
        );
        await tester.tap(find.text('حفظ الجائزة'));
        await tester.pumpAndSettle();

        expect(repo.lastCreatedWheelPrize?['name'], 'خصم جديد 50');

        // Delete first prize
        await tester.tap(find.byIcon(LucideIcons.trash2).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('حذف'));
        await tester.pumpAndSettle();
        expect(repo.deletedWheelPrizeId, 'w1');
      },
    );

    testWidgets(
      'AdminAuditLogScreen filters and expands log metadata',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminAuditLogScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('تعديل قسري #901'), findsOneWidget);
        await tester.tap(find.text('تعديل قسري #901'));
        await tester.pumpAndSettle();
        expect(find.text('IP: 192.168.1.5'), findsOneWidget);

        await tester.tap(find.widgetWithText(ChoiceChip, 'حظر'));
        await tester.pumpAndSettle();
        expect(repo.lastAuditActionFilter, 'ban');
      },
    );

    testWidgets(
      'AdminSettingsScreen manages WhatsApp status, invoice sending & server health check',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminSettingsScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('متصل'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'رقم الطلب لإرسال الفاتورة'),
          '707',
        );
        await tester.tap(find.text('إرسال فاتورة'));
        await tester.pumpAndSettle();
        expect(repo.sentInvoiceOrderId, '707');

        await tester.tap(find.text('فحص الآن'));
        await tester.pumpAndSettle();
        expect(repo.healthCheckCalls, greaterThanOrEqualTo(2));
      },
    );

    testWidgets(
      'AdminZonesScreen renders FlutterMap with graceful 404 fallback',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminZonesScreen(), adminRepo: repo),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.text('أسيوط الجديدة (النطاق التشغيلي)'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminComplaintsScreen handles graceful 404 fallback',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(const AdminComplaintsScreen(), adminRepo: repo),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('/admin/complaints'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminCatalogScreen falls back to provider categories & manages shared products',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _FakeAdminRepository();

        await tester.pumpWidget(
          _wrap(
            const AdminCatalogScreen(currentPath: AppRoutes.adminCatalog),
            adminRepo: repo,
            providersRepo: _FakeProvidersRepository(),
            partnerRepo: _FakePartnerRepository(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('مطاعم'), findsOneWidget);
        await tester.tap(find.text('المنتجات'));
        await tester.pumpAndSettle();
        expect(find.text('مياه معدنية'), findsOneWidget);
      },
    );

    testWidgets(
      'OfflineBanner shows when offline & retries via health endpoint',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final fakeDio = _FakeHealthDioClient(succeedHealth: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioClientProvider.overrideWithValue(fakeDio),
            ],
            child: const MaterialApp(
              locale: Locale('ar'),
              supportedLocales: [Locale('ar')],
              localizationsDelegates: [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Scaffold(
                body: Column(
                  children: [
                    OfflineBanner(),
                    Expanded(child: Center(child: Text('محتوى الصفحة'))),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('إعادة المحاولة'), findsNothing);

        final ctx = tester.element(find.text('محتوى الصفحة'));
        final container = ProviderScope.containerOf(ctx);
        container.read(connectivityProvider.notifier).reportNetworkFailure();
        await tester.pumpAndSettle();

        expect(find.text('إعادة المحاولة'), findsOneWidget);

        fakeDio.succeedHealth = true;
        await tester.tap(find.text('إعادة المحاولة'));
        await tester.pumpAndSettle();

        expect(fakeDio.healthCalls, 1);
        expect(find.text('إعادة المحاولة'), findsNothing);
      },
    );

    testWidgets(
      'QareeblakApp mounts OfflineBanner globally on root router',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          const ProviderScope(
            child: QareeblakApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(OfflineBanner), findsOneWidget);
      },
    );
  });
}
