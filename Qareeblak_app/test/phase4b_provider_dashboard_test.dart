import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/cart/domain/availability_parser.dart';
import 'package:qareeblak_app/features/chat/data/chat_repository.dart';
import 'package:qareeblak_app/features/chat/domain/chat_models.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/provider_dashboard/data/provider_dashboard_repository.dart';
import 'package:qareeblak_app/features/provider_dashboard/domain/provider_dashboard_models.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/provider_dashboard_screen.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/tabs/appointments/doctor_appointments_tab.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/tabs/appointments/maintenance_appointments_tab.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/tabs/appointments/playground_appointments_tab.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/widgets/order_detail_modal.dart';
import 'package:qareeblak_app/features/provider_dashboard/presentation/widgets/provider_order_modal.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._state);
  final AuthSessionState _state;

  @override
  AuthSessionState build() => _state;
}

class _FakeSocketService extends SocketService {
  @override
  void on(String event, void Function(dynamic data) handler) {}

  @override
  void off(String event, [void Function(dynamic data)? handler]) {}

  @override
  void emitPharmacistOnline(String consultationId) {}

  @override
  void emitPharmacistOffline(String consultationId) {}
}

class _FakeChatRepository extends ChatRepository {
  _FakeChatRepository()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  @override
  Future<List<ConsultationModel>> getProviderConsultations(
    String providerId, {
    String? status,
    int limit = 20,
    int? lastId,
  }) async {
    return const [
      ConsultationModel(
        id: '91',
        customerId: '7',
        providerId: '25',
        customerName: 'سارة علي',
        lastMessage: 'ممكن عرض سعر؟',
        unreadCount: 2,
      ),
    ];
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

class _FakeProviderDashboardRepository extends ProviderDashboardRepository {
  _FakeProviderDashboardRepository({
    required this.provider,
    this.bookings = const [],
    List<ServiceItemModel>? services,
  })  : services = List<ServiceItemModel>.from(services ?? provider.services),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  ProviderModel provider;
  final List<ProviderBookingModel> bookings;
  final List<ServiceItemModel> services;

  int toggleOnlineCalls = 0;
  bool? lastOnlineValue;
  String? savedAvailabilityJson;
  int statusUpdateCalls = 0;

  @override
  Future<ProviderModel?> getProviderByEmail(String email) async => provider;

  @override
  Future<ProviderModel?> getProviderById(String id) async => provider;

  @override
  Future<bool> toggleOnlineStatus(bool isOnline) async {
    toggleOnlineCalls++;
    lastOnlineValue = isOnline;
    provider = provider.copyWith(isOnline: isOnline);
    return isOnline;
  }

  @override
  Future<ProviderBookingsPage> getProviderBookings(
    String providerId, {
    int page = 1,
    int limit = 15,
    String? lastId,
  }) async {
    return ProviderBookingsPage(bookings: bookings, page: page, limit: limit);
  }

  @override
  Future<List<ServiceItemModel>> getProviderServices(String providerId) async {
    return List<ServiceItemModel>.from(services);
  }

  @override
  Future<void> updateBookingStatus(
    String bookingId,
    String status, {
    double? price,
  }) async {
    statusUpdateCalls++;
  }

  @override
  Future<ServiceItemModel> createService(ServiceMutationPayload payload) async {
    if (payload.name == '__AVAILABILITY__') {
      savedAvailabilityJson = payload.description;
    }
    final created = ServiceItemModel(
      id: 'svc_${services.length + 1}',
      name: payload.name,
      description: payload.description,
      price: payload.price,
      image: payload.image,
      offer: payload.offer,
    );
    services.add(created);
    return created;
  }

  @override
  Future<ServiceItemModel> updateService(
    String serviceId,
    ServiceMutationPayload payload,
  ) async {
    if (payload.name == '__AVAILABILITY__') {
      savedAvailabilityJson = payload.description;
    }
    final idx = services.indexWhere((s) => s.id == serviceId);
    final updated = ServiceItemModel(
      id: serviceId,
      name: payload.name,
      description: payload.description,
      price: payload.price,
      image: payload.image,
      offer: payload.offer,
    );
    if (idx != -1) services[idx] = updated;
    return updated;
  }
}

Widget _wrap(
  Widget child, {
  required _FakeProviderDashboardRepository repo,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authSessionProvider.overrideWith(
        () => _StubAuthSessionNotifier(
          const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            role: UserRole.provider,
            userId: '25',
            name: 'متجر النور',
            email: 'provider@qareeblak.app',
          ),
        ),
      ),
      providerDashboardRepositoryProvider.overrideWithValue(repo),
      chatRepositoryProvider.overrideWithValue(_FakeChatRepository()),
      notificationsRepositoryProvider.overrideWithValue(_FakeNotificationsRepo()),
      socketServiceProvider.overrideWithValue(_FakeSocketService()),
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

  group('Phase 4B Domain Serialization & Category Mode', () {
    test('ProviderBookingModel parses JSON string items & extracts price/phone/address', () {
      final booking = ProviderBookingModel.fromJson({
        'id': 405,
        'userName': 'أحمد حسن',
        'serviceName': 'صيانة تكييف',
        'providerName': 'فني التبريد',
        'status': 'customer_rescheduled',
        'appointmentType': 'maintenance',
        'items': jsonEncode([
          {'product_name': 'شحن فريون', 'unit_price': 250, 'quantity': 2},
        ]),
        'details':
            'الهاتف: 01012345678 | العنوان: الحي الثالث عمارة 4 | طلب من مقدم الخدمة',
      });

      expect(booking.id, '405');
      expect(booking.items.length, 1);
      expect(booking.items.first.name, 'شحن فريون');
      expect(booking.effectivePrice, 500);
      expect(booking.extractedPhone, '01012345678');
      expect(booking.extractedAddress, 'الحي الثالث عمارة 4');
      expect(booking.isAppointment, isTrue);
      expect(booking.isProviderInitiated, isTrue);
    });

    test('ServiceMutationPayload & ProviderOrderPayload serialize accurately', () {
      final svcPayload = ServiceMutationPayload(
        providerId: '25',
        name: 'وجبة شاورما',
        description: 'ساندوتش كبير + بطاطس',
        price: 120,
        offer: const ServiceOfferModel(type: 'discount', discountPercent: 15),
      );
      final svcJson = svcPayload.toJson();
      expect(svcJson['name'], 'وجبة شاورما');
      expect((svcJson['offer'] as Map)['discountPercent'], 15);

      const orderPayload = ProviderOrderPayload(
        items: [HalanOrderItem(name: 'بنادول', price: 45, quantity: 2)],
        customerPhone: '01122334455',
        deliveryAddress: 'الحي الأول',
      );
      final orderJson = orderPayload.toJson();
      expect((orderJson['items'] as List).length, 1);
      expect(orderJson['customerPhone'], '01122334455');
    });

    test('resolveAppointmentMode & __AVAILABILITY__ round-trip serialization', () {
      expect(resolveAppointmentMode('دكتور باطنة'), ProviderAppointmentMode.doctor);
      expect(resolveAppointmentMode('ملاعب كرة قدم'), ProviderAppointmentMode.playground);
      expect(resolveAppointmentMode('صيانة وسباكة'), ProviderAppointmentMode.maintenance);
      expect(resolveAppointmentMode('مطاعم'), ProviderAppointmentMode.none);

      final playgroundRaw = serializePlaygroundAvailability(
        slots: const [
          AvailabilitySlot(date: '2026-12-10', time: '06:00 م - 07:00 م', status: 'unavailable'),
        ],
        pricing: const PlaygroundPricing(morning: 120, night: 180),
      );
      final parsed = parseProviderAvailability([
        ServiceItemModel(
          id: 'avail1',
          name: '__AVAILABILITY__',
          description: playgroundRaw,
          price: 180,
        ),
      ]);
      expect(parsed.slots.length, 1);
      expect(parsed.slots.first.status, 'unavailable');
      expect(parsed.pricing.morning, 120);
      expect(parsed.pricing.night, 180);
    });
  });

  group('Phase 4B Provider Dashboard & Modals Widget Tests', () {
    testWidgets('ProviderDashboardScreen renders KPIs, toggles status, & switches category Appointments tab', (tester) async {
      // 1. Doctor provider -> DoctorAppointmentsTab
      final doctorRepo = _FakeProviderDashboardRepository(
        provider: const ProviderModel(
          id: '25',
          name: 'عيادة الدكتور خالد',
          category: 'دكتور أسنان',
          location: 'الحي الأول',
          rating: 4.8,
          reviewsCount: 14,
          isOnline: true,
        ),
        bookings: const [
          ProviderBookingModel(
            id: '101',
            userName: 'منة الله',
            serviceName: 'كشف عام',
            providerName: 'عيادة الدكتور خالد',
            status: 'pending',
            price: 200,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(const ProviderDashboardScreen(), repo: doctorRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text('عيادة الدكتور خالد'), findsOneWidget);
      expect(find.text('إجمالي الطلبات'), findsOneWidget);
      expect(find.text('متاح'), findsOneWidget);
      expect(find.text('المواعيد'), findsOneWidget);

      // Toggle online switch
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(doctorRepo.toggleOnlineCalls, 1);
      expect(doctorRepo.lastOnlineValue, isFalse);

      // Open Appointments tab -> DoctorAppointmentsTab
      await tester.tap(find.text('المواعيد'));
      await tester.pumpAndSettle();
      expect(find.byType(DoctorAppointmentsTab), findsOneWidget);

      // 2. Playground provider -> PlaygroundAppointmentsTab
      final pgRepo = _FakeProviderDashboardRepository(
        provider: const ProviderModel(
          id: '26',
          name: 'ملعب الأبطال',
          category: 'ملاعب رياضية',
          location: 'الحي الثاني',
        ),
      );
      await tester.pumpWidget(
        _wrap(const ProviderDashboardScreen(), repo: pgRepo),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('المواعيد'));
      await tester.pumpAndSettle();
      expect(find.byType(PlaygroundAppointmentsTab), findsOneWidget);
      expect(find.text('تسعيرة الملعب'), findsOneWidget);
    });

    testWidgets('OrderDetailModal enforces privacy rules and triggers action callbacks', (tester) async {
      var accepted = false;
      const restaurantBooking = ProviderBookingModel(
        id: '303',
        userName: 'محمد سمير',
        serviceName: 'وجبة كشري',
        providerName: 'مطعم الأصيل',
        status: 'pending',
        price: 90,
        details: 'الهاتف: 01099887766 | العنوان: الحي الأول',
      );

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: OrderDetailModal(
              booking: restaurantBooking,
              effectiveStatus: 'pending',
              providerCategory: 'مطاعم',
              isPharmacy: false,
              onAccept: () => accepted = true,
            ),
          ),
          repo: _FakeProviderDashboardRepository(
            provider: const ProviderModel(
              id: '1',
              name: 'مطعم الأصيل',
              category: 'مطاعم',
              location: 'الحي الأول',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Restaurant must hide customer phone
      expect(find.text('01099887766'), findsNothing);
      expect(find.text('****** (يظهر للمندوب فقط)'), findsOneWidget);
      await tester.tap(find.text('قبول الطلب'));
      await tester.pumpAndSettle();
      expect(accepted, isTrue);
    });

    testWidgets('ProviderOrderModal adds items, computes live total & returns payload', (tester) async {
      ProviderOrderPayload? result;

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(140, 44),
                  ),
                  onPressed: () async {
                    result = await ProviderOrderModal.show(context);
                  },
                  child: const Text('فتح الطلب'),
                ),
              ),
            ),
          ),
          repo: _FakeProviderDashboardRepository(
            provider: const ProviderModel(
              id: '2',
              name: 'صيدلية الرحمة',
              category: 'صيدلية',
              location: 'الحي الثالث',
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح الطلب'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'اسم الصنف / المنتج'),
        'فيتامين د',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'السعر'),
        '125',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'الكمية'),
        '2',
      );
      await tester.pumpAndSettle();

      expect(find.text('250 ج.م'), findsOneWidget);
      await tester.tap(find.text('إرسال الطلب للتوصيل'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.items.first.name, 'فيتامين د');
      expect(result!.items.first.lineTotal, 250);
    });

    testWidgets('MaintenanceAppointmentsTab renders slots and saves __AVAILABILITY__ JSON', (tester) async {
      final rawExisting = serializeAvailabilitySlots(const [
        AvailabilitySlot(date: '2026-12-20', time: '14:00', status: 'available'),
      ]);
      final maintRepo = _FakeProviderDashboardRepository(
        provider: const ProviderModel(
          id: '30',
          name: 'الورشة الهندسية',
          category: 'صيانة وتكييف',
          location: 'الحي الرابع',
        ),
        services: [
          ServiceItemModel(
            id: 'av_99',
            name: '__AVAILABILITY__',
            description: rawExisting,
            price: 0,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const Scaffold(body: MaintenanceAppointmentsTab()),
          repo: maintRepo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2026-12-20'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);

      await tester.ensureVisible(find.text('حفظ التغييرات'));
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pumpAndSettle();

      expect(maintRepo.savedAvailabilityJson, isNotNull);
      expect(maintRepo.savedAvailabilityJson, contains('2026-12-20'));
      expect(maintRepo.savedAvailabilityJson, contains('14:00'));
    });
  });
}
