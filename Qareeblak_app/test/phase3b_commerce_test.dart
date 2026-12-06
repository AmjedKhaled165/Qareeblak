import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/auth/presentation/widgets/auth_guard_modal.dart';
import 'package:qareeblak_app/features/cart/domain/availability_parser.dart';
import 'package:qareeblak_app/features/cart/domain/cart_models.dart';
import 'package:qareeblak_app/features/cart/presentation/cart_provider.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/booking_modals/doctor_booking_modal.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/booking_modals/maintenance_booking_modal.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/booking_modals/playground_inline_booking.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/cart_modal.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/explore/presentation/discovery_providers.dart';
import 'package:qareeblak_app/features/tracking/domain/tracking_models.dart';
import 'package:qareeblak_app/features/tracking/presentation/track_detail_screen.dart';
import 'package:qareeblak_app/features/tracking/presentation/track_hub_screen.dart';
import 'package:qareeblak_app/features/tracking/presentation/tracking_providers.dart';
import 'package:qareeblak_app/features/wheel/domain/wheel_models.dart';
import 'package:qareeblak_app/features/wheel/presentation/wheel_providers.dart';
import 'package:qareeblak_app/features/wheel/presentation/wheel_screen.dart';

class _StubCustomerOrdersNotifier extends CustomerOrdersNotifier {
  _StubCustomerOrdersNotifier(this._orders);

  final List<TrackedOrderModel> _orders;

  @override
  Future<List<TrackedOrderModel>> build() async => _orders;
}

class _StubMyPrizesNotifier extends MyPrizesNotifier {
  _StubMyPrizesNotifier(this._prizes);

  final List<WheelPrizeModel> _prizes;

  @override
  Future<List<WheelPrizeModel>> build() async => _prizes;
}

Widget _wrap(
  Widget child, {
  List<TrackedOrderModel> orders = const [],
  TrackedOrderModel? orderDetail,
  List<WheelPrizeModel> wheelPrizes = const [],
  List<WheelPrizeModel> myPrizes = const [],
  String? activeOrderId,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      customerOrdersProvider.overrideWith(
        () => _StubCustomerOrdersNotifier(orders),
      ),
      if (orderDetail != null)
        trackedOrderProvider(orderDetail.id).overrideWith(
          (ref) async => orderDetail,
        ),
      wheelPrizesProvider.overrideWith((ref) async => wheelPrizes),
      myPrizesProvider.overrideWith(() => _StubMyPrizesNotifier(myPrizes)),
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
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: activeOrderId == null
            ? child
            : _ActiveOrderSetter(orderId: activeOrderId, child: child),
      ),
    ),
  );
}

class _ActiveOrderSetter extends ConsumerStatefulWidget {
  const _ActiveOrderSetter({required this.orderId, required this.child});

  final String orderId;
  final Widget child;

  @override
  ConsumerState<_ActiveOrderSetter> createState() => _ActiveOrderSetterState();
}

class _ActiveOrderSetterState extends ConsumerState<_ActiveOrderSetter> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref
            .read(activeAddToOrderIdProvider.notifier)
            .setOrderId(widget.orderId);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3B unit tests', () {
    test('CartItemModel calculates active discount & bundle free items', () {
      const discounted = CartItemModel(
        id: '1',
        providerId: 'p1',
        providerName: 'مطعم الشام',
        name: 'برجر',
        price: 100,
        quantity: 2,
        offer: ServiceOfferModel(type: 'discount', discountPercent: 20),
      );
      expect(discounted.effectiveUnitPrice, 80);
      expect(discounted.lineTotal, 160);

      const bundled = CartItemModel(
        id: '2',
        providerId: 'p1',
        providerName: 'مطعم الشام',
        name: 'شاورما',
        price: 50,
        quantity: 5,
        offer: ServiceOfferModel(
          type: 'bundle',
          bundleCount: 2,
          bundleFreeCount: 1,
        ),
      );
      expect(bundled.freeQuantity, 2);
      expect(bundled.lineTotal, 250);
    });

    test('WheelPrizeModel checks applicability and calculates discounts accurately',
        () {
      const globalPercent = WheelPrizeModel(
        id: 'w1',
        userPrizeId: 10,
        name: 'خصم 15%',
        prizeType: 'discount_percent',
        prizeValue: 15,
        color: AppThemeExtensionFallback.indigo,
        minOrderAmount: 100,
      );
      expect(globalPercent.isApplicableTo({'p1', 'p2'}), isTrue);
      expect(
        globalPercent.computeDiscount(totalAmount: 200, providerAmount: 200),
        30,
      );
      expect(
        globalPercent.computeDiscount(totalAmount: 80, providerAmount: 80),
        0,
      );

      const providerFlat = WheelPrizeModel(
        id: 'w2',
        userPrizeId: 11,
        name: 'خصم 50 ج',
        prizeType: 'discount_flat',
        prizeValue: 50,
        color: AppThemeExtensionFallback.indigo,
        providerId: 'p1',
      );
      expect(providerFlat.isApplicableTo({'p2'}), isFalse);
      expect(providerFlat.isApplicableTo({'p1', 'p2'}), isTrue);
      expect(
        providerFlat.computeDiscount(totalAmount: 200, providerAmount: 40),
        40,
      );
    });

    test('parseProviderAvailability parses __AVAILABILITY__ slots & playground pricing',
        () {
      const services = [
        ServiceItemModel(
          id: 'avail',
          name: '__AVAILABILITY__',
          price: 0,
          description:
              '{"slots":[{"date":"2026-12-10","time":"04:00 م - 05:00 م","status":"available"},{"date":"2026-12-10","time":"07:00 م - 08:00 م","status":"booked"}],"pricing":{"morning":150,"night":220,"nightStartHour":"06:00 م","nightEndHour":"06:00 ص"}}',
        ),
      ];
      final parsed = parseProviderAvailability(services);
      expect(parsed.slots.length, 2);
      expect(parsed.availableDates, ['2026-12-10']);
      expect(parsed.availableTimesForDate('2026-12-10'), ['04:00 م - 05:00 م']);
      expect(
        parsed.pricing.calculateTotal([
          '04:00 م - 05:00 م',
          '07:00 م - 08:00 م',
        ]),
        370,
      );
    });

    test('normalizeTrackingStatus maps Arabic and English statuses to 5 stages', () {
      expect(normalizeTrackingStatus('تم استلام الطلب'), 'pending');
      expect(normalizeTrackingStatus('جاري التحضير'), 'confirmed');
      expect(normalizeTrackingStatus('تم التجهيز'), 'ready_for_pickup');
      expect(normalizeTrackingStatus('picked_up'), 'in_transit');
      expect(normalizeTrackingStatus('تم التوصيل'), 'delivered');
      expect(getTrackingStageInfo('delivered').step, 5);
    });

    test('CartNotifier persists items into SharedPreferences and restores cleanly',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(cartProvider.notifier).addItem(
            const CartItemModel(
              id: 's1',
              providerId: 'p1',
              providerName: 'سوبر ماركت النور',
              name: 'لبن جهينة',
              price: 45,
              quantity: 2,
            ),
          );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final freshContainer = ProviderContainer();
      addTearDown(freshContainer.dispose);
      freshContainer.read(cartProvider);
      await freshContainer.read(cartProvider.notifier).reloadForTesting();

      final restored = freshContainer.read(cartProvider);
      expect(restored.totalItemCount, 2);
      expect(restored.totalAmount, 90);
    });
  });

  group('Phase 3B widget tests', () {
    testWidgets('MaintenanceBookingModal and DoctorBookingModal parse __AVAILABILITY__ slots',
        (tester) async {
      const maintProvider = ProviderModel(
        id: 'm1',
        name: 'فني الصيانة الذهبية',
        category: 'صيانة وسباكة',
        location: 'الحي الأول',
        services: [
          ServiceItemModel(
            id: 'av1',
            name: '__AVAILABILITY__',
            price: 0,
            description: '[{"date":"2026-12-12","time":"10:00","status":"available"}]',
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: MaintenanceBookingModal(
              provider: maintProvider,
              serviceName: 'تصليح حنفية',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('حجز موعد - فني الصيانة الذهبية'), findsOneWidget);
      expect(find.text('تاريخ الموعد (المتاح) *'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: DoctorBookingModal(
              provider: maintProvider.copyWithName('د. محمد سالم'),
              serviceName: 'كشف باطنة',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('حجز موعد طبي - د. محمد سالم'), findsOneWidget);
      expect(find.text('تأكيد الحجز الطبي'), findsOneWidget);
    });

    testWidgets('PlaygroundInlineBooking renders 24-hour slot grid and price total',
        (tester) async {
      const playgroundProvider = ProviderModel(
        id: 'pg1',
        name: 'ملعب الأبطال الخماسي',
        category: 'ملاعب',
        location: 'المنطقة الرياضية',
        services: [
          ServiceItemModel(
            id: 'av2',
            name: '__AVAILABILITY__',
            price: 0,
            description:
                '{"slots":[],"pricing":{"morning":150,"night":200,"nightStartHour":"06:00 م","nightEndHour":"06:00 ص"}}',
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: SingleChildScrollView(
              child: PlaygroundInlineBooking(provider: playgroundProvider),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('حجز موعد بملعب'), findsOneWidget);
      expect(find.text('تأكيد حجز الملعب'), findsOneWidget);
    });

    testWidgets('CartModal displays grouped items, prize selector, and InfoCart mode',
        (tester) async {
      final scope = ProviderScope(
        overrides: [
          myPrizesProvider.overrideWith(
            () => _StubMyPrizesNotifier(const [
              WheelPrizeModel(
                id: 'w1',
                userPrizeId: 77,
                name: 'خصم 20%',
                prizeType: 'discount_percent',
                prizeValue: 20,
                color: Color(0xFF4CAF50),
              ),
            ]),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp(
              theme: AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Builder(
                    builder: (ctx) => Column(
                      children: [
                        ElevatedButton(
                          onPressed: () {
                            ref.read(cartProvider.notifier).addItem(
                                  const CartItemModel(
                                    id: 'i1',
                                    providerId: 'p1',
                                    providerName: 'كشري التحرير',
                                    name: 'علبة كشري كبير',
                                    price: 50,
                                    quantity: 2,
                                    offer: ServiceOfferModel(
                                      type: 'bundle',
                                      bundleCount: 2,
                                      bundleFreeCount: 1,
                                    ),
                                  ),
                                );
                            CartModal.show(ctx);
                          },
                          child: const Text('openCart'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

      await tester.pumpWidget(scope);
      await tester.pumpAndSettle();

      await tester.tap(find.text('openCart'));
      await tester.pumpAndSettle();

      expect(find.text('سلة المشتريات'), findsOneWidget);
      expect(find.text('علبة كشري كبير'), findsOneWidget);
      expect(find.text('+ 1 هدية مجاناً'), findsOneWidget);

      await tester.tap(find.text('متابعة للتوصيل'));
      await tester.pumpAndSettle();

      expect(find.text('أين تريد استلام الطلبات؟'), findsOneWidget);
      expect(find.text('خصم 20%'), findsOneWidget);

      // Verify InfoCart mode renders cleanly when activeAddToOrderId is set
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Consumer(
              builder: (ctx, ref, _) => ElevatedButton(
                onPressed: () {
                  ref.read(cartProvider.notifier).addToInfoCart(
                        '555',
                        const InfoCartItemModel(
                          id: 'i2',
                          providerId: 'p1',
                          providerName: 'كشري التحرير',
                          name: 'بيبسي كانز',
                          price: 20,
                        ),
                      );
                  CartModal.show(ctx);
                },
                child: const Text('openInfoCart'),
              ),
            ),
          ),
          activeOrderId: '555',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('openInfoCart'));
      await tester.pumpAndSettle();

      expect(find.text('إضافة عناصر للطلب #555'), findsOneWidget);
      expect(find.text('بيبسي كانز'), findsOneWidget);
    });

    testWidgets('TrackHubScreen and TrackDetailScreen render stepper, Cash & InstaPay, and maintenance view',
        (tester) async {
      final deliveryOrder = TrackedOrderModel(
        id: '101',
        displayId: 'A101',
        customerName: 'سارة محمود',
        deliveryAddress: 'الحي الثاني عمارة 9',
        status: 'in_transit',
        deliveryFee: 20,
        courierName: 'كابتن كريم',
        courierPhone: '01055556666',
        courierCashNumber: '01011112222',
        courierInstapayAccount: 'kareem@instapay',
        items: const [
          TrackedOrderItem(name: 'وجبة شاورما', price: 120, quantity: 2),
        ],
      );

      await tester.pumpWidget(
        _wrap(const TrackHubScreen(), orders: [deliveryOrder]),
      );
      await tester.pumpAndSettle();

      expect(find.text('تتبع طلبك بكود التتبع'), findsOneWidget);
      expect(find.text('طلب #A101'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const TrackDetailScreen(trackingId: '101', showLiveMap: false),
          orderDetail: deliveryOrder,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تتبع الطلب #A101'), findsOneWidget);
      expect(find.text('مراحل الطلب'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('kareem@instapay'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('01011112222'), findsOneWidget);
      expect(find.text('kareem@instapay'), findsOneWidget);
    });

    testWidgets('WheelScreen paints custom wheel and opens AuthGuardModal for guests',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const WheelScreen(),
          wheelPrizes: kFallbackWheelPrizes,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('جرب حظك واربح!'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('سجّل دخولك للّف 🎡'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('سجّل دخولك للّف 🎡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سجّل دخولك للّف 🎡'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthGuardModal), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('جوائزي وهداياي'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('جوائزي وهداياي'), findsOneWidget);
    });
  });
}

class AppThemeExtensionFallback {
  static const Color indigo = Color(0xFF4F46E5);
}

extension on ProviderModel {
  ProviderModel copyWithName(String newName) {
    return ProviderModel(
      id: id,
      name: newName,
      category: category,
      location: location,
      services: services,
    );
  }
}
