import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/auth/presentation/widgets/auth_guard_modal.dart';
import 'package:qareeblak_app/features/explore/domain/category_utils.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/explore/presentation/craftsmen_screen.dart';
import 'package:qareeblak_app/features/explore/presentation/discovery_providers.dart';
import 'package:qareeblak_app/features/explore/presentation/explore_screen.dart';
import 'package:qareeblak_app/features/explore/presentation/housing_screen.dart';
import 'package:qareeblak_app/features/explore/presentation/provider_details_screen.dart';
import 'package:qareeblak_app/features/home/presentation/home_screen.dart';
import 'package:qareeblak_app/features/home/presentation/widgets/extra_service_modal.dart';

class _StubProvidersListNotifier extends ProvidersListNotifier {
  _StubProvidersListNotifier(this._items);

  final List<ProviderModel> _items;

  @override
  Future<List<ProviderModel>> build() async => _items;
}

Widget _wrapScreen(
  Widget child, {
  List<ProviderModel> providers = const [],
  ProviderModel? detailProvider,
}) {
  return ProviderScope(
    overrides: [
      providersListProvider.overrideWith(
        () => _StubProvidersListNotifier(providers),
      ),
      if (detailProvider != null)
        providerDetailProvider(detailProvider.id).overrideWith(
          (ref) async => detailProvider,
        ),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

const _sampleProviders = [
  ProviderModel(
    id: 'p1',
    name: 'مطعم الشام للمشويات',
    category: 'مطاعم',
    location: 'أسيوط الجديدة - الحي الأول',
    phone: '01012345678',
    rating: 4.8,
    reviewsCount: 42,
    isOnline: true,
    services: [
      ServiceItemModel(
        id: 's1',
        name: 'وجبة مشويات ميكس',
        description: 'كفتة وشيش طاووق مع أرز',
        price: 200,
        offer: ServiceOfferModel(type: 'discount', discountPercent: 25),
      ),
      ServiceItemModel(
        id: 's2',
        name: 'ساندوتش شاورما',
        price: 60,
        offer: ServiceOfferModel(
          type: 'bundle',
          bundleCount: 2,
          bundleFreeCount: 1,
        ),
      ),
    ],
    reviewsList: [
      ReviewModel(
        id: 'r1',
        userName: 'سارة أحمد',
        rating: 5,
        comment: 'الأكل ممتاز وسريع',
      ),
    ],
  ),
  ProviderModel(
    id: 'p2',
    name: 'صيدلية النور الحديثة',
    category: 'صيدليات',
    location: 'الحي الثاني - السنتر',
    phone: '01098765432',
    rating: 4.9,
    reviewsCount: 18,
    isOnline: true,
    services: [
      ServiceItemModel(
        id: 's3',
        name: 'بانادول إكسترا',
        price: 50,
        offer: ServiceOfferModel(type: 'discount', discountPercent: 10),
      ),
    ],
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Phase 3A unit tests', () {
    test('normalizeArabicText normalizes alef, ta marbuta, and alef maksura', () {
      expect(normalizeArabicText('أسيوط الجديدة'), 'اسيوط الجديده');
      expect(normalizeArabicText('صيدلية الرحمة'), 'صيدليه الرحمه');
      expect(normalizeArabicText('مستشفى الشفاء'), 'مستشفي الشفاء');
      expect(normalizeArabicText('إيجار شقة مفروشة'), 'ايجار شقه مفروشه');
    });

    test('inferCategoryFromQuery infers category across normalized keywords', () {
      expect(inferCategoryFromQuery('عايز سباك شاطر'), 'صنايعية');
      expect(inferCategoryFromQuery('السباك'), 'صنايعية');
      expect(inferCategoryFromQuery('سكن طلاب بنات'), 'سكن');
      expect(inferCategoryFromQuery('أدوية صيدلية'), 'صيدليات');
      expect(inferCategoryFromQuery('بيتزا مشويات'), 'مطاعم');
      expect(inferCategoryFromQuery('كلمة غير معروفة تماما'), isNull);
    });

    test('ServiceItemModel computes discount and bundle free quantity', () {
      const discountItem = ServiceItemModel(
        id: '1',
        name: 'برجر',
        price: 200,
        offer: ServiceOfferModel(type: 'discount', discountPercent: 25),
      );
      expect(discountItem.hasActiveDiscount, isTrue);
      expect(discountItem.effectivePrice, 150);
      expect(discountItem.offer?.badgeLabel, 'خصم 25%');

      const bundleItem = ServiceItemModel(
        id: '2',
        name: 'شاورما',
        price: 60,
        offer: ServiceOfferModel(
          type: 'bundle',
          bundleCount: 2,
          bundleFreeCount: 1,
        ),
      );
      expect(bundleItem.hasActiveBundle, isTrue);
      expect(bundleItem.offer?.badgeLabel, 'اشتر 2 + 1 هدية');
      expect(bundleItem.bundleFreeQuantityFor(5), 2);

      final expiredItem = ServiceItemModel(
        id: '3',
        name: 'عصير',
        price: 40,
        offer: ServiceOfferModel(
          type: 'discount',
          discountPercent: 50,
          endDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      expect(expiredItem.hasActiveDiscount, isFalse);
      expect(expiredItem.effectivePrice, 40);
    });

    test('ExtraServiceOrderPayload.toJson matches backend delivery order shape', () {
      const payload = ExtraServiceOrderPayload(
        customerName: 'أحمد علي',
        customerPhone: '01012345678',
        customerId: 'u_1',
        deliveryAddress: 'الحي الثاني مجاورة 3',
        serviceType: ExtraServiceType.utility,
        utilityType: UtilityType.gas,
        amountSpecified: true,
        chargeAmount: 200,
        notes: 'الدور الرابع',
      );
      final json = payload.toJson();
      expect(json['order_type'], 'extra_service');
      expect(json['source'], 'qareeblak_extra_service');
      expect(json['delivery_fee'], 20);
      expect(json['customer_phone'], '01012345678');
      final item = (json['items'] as List).first as Map<String, dynamic>;
      expect(item['name_ar'], 'شحن كارت غاز');
      expect(item['utility_type'], 'gas');
      expect(item['charge_amount'], 200.0);
    });

    test('ProviderModel.fromJson parses Postgres strings safely', () {
      final model = ProviderModel.fromJson(const {
        'id': 'prov_10',
        'name': 'فطاطري المدينة',
        'category': 'مطاعم',
        'location': 'أسيوط الجديدة',
        'rating': '4.75',
        'reviews': '19',
        'isOnline': false,
        'services': [
          {
            'id': 9,
            'name': 'فطيرة مشكل جبن',
            'price': '120.5',
            'has_offer': true,
            'offer_type': 'discount',
            'discount_percent': 10,
          },
        ],
      });
      expect(model.id, 'prov_10');
      expect(model.rating, 4.75);
      expect(model.reviewsCount, 19);
      expect(model.isOnline, isFalse);
      expect(model.services.length, 1);
      expect(model.services.first.effectivePrice, closeTo(108.45, 0.01));
    });
  });

  group('Phase 3A widget tests', () {
    testWidgets('HomeScreen displays hero, 9 categories, extra services, and addToOrder banner',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const HomeScreen(addToOrderId: '99'),
          providers: _sampleProviders,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المنصة الأكبر في أسيوط الجديدة'), findsOneWidget);
      expect(find.text('أنت الآن تضيف منتجات للطلب #99'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('مطاعم وكافيهات'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('مطاعم وكافيهات'), findsOneWidget);
      expect(find.text('خدمات سيارات'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('خدمات إضافية وسريعة'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('خدمات إضافية وسريعة'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('سجّل كمقدم خدمة الآن'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('سجّل كمقدم خدمة الآن'), findsOneWidget);
    });

    testWidgets('ExtraServiceModal switches utility options and triggers AuthGuardModal for guests',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => ExtraServiceModal.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('طلب مندوب خدمة'), findsOneWidget);
      expect(find.text('⚡ كهرباء'), findsOneWidget);

      // Submit while unauthenticated -> opens AuthGuardModal
      await tester.ensureVisible(find.text('تسجيل الدخول لإتمام الطلب'));
      await tester.tap(find.text('تسجيل الدخول لإتمام الطلب'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthGuardModal), findsOneWidget);
    });

    testWidgets('ExploreScreen renders categories, switches view mode, and shows inline Extra Services',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(const ExploreScreen(), providers: _sampleProviders),
      );
      await tester.pumpAndSettle();

      expect(find.text('مطعم الشام للمشويات'), findsOneWidget);
      expect(find.byIcon(LucideIcons.list), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.list));
      await tester.pumpAndSettle();
      expect(find.text('01012345678'), findsOneWidget);

      // Select 'خدمات إضافية' chip
      await tester.tap(find.text('خدمات إضافية 🚀'));
      await tester.pumpAndSettle();
      expect(find.text('شحن كروت (كهرباء / مياه / غاز)'), findsOneWidget);
    });

    testWidgets(
        'CraftsmenScreen and HousingScreen render filters and empty states without mock listings',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(const CraftsmenScreen(), providers: const []),
      );
      await tester.pumpAndSettle();

      expect(find.text('خدمة صنايعية أسيوط الجديدة 🛠️'), findsOneWidget);
      expect(find.text('سباكة 🚰'), findsOneWidget);
      expect(find.text('لا يوجد صنايعية متاحون حالياً'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _wrapScreen(
          const CraftsmenScreen(),
          providers: const [
            ProviderModel(
              id: 'real-craft-1',
              name: 'الأسطى طارق - سباكة',
              category: 'صنايعي - سباك',
              location: 'أسيوط الجديدة - الحي الأول',
              rating: 4.9,
              reviewsCount: 14,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الأسطى طارق - سباكة'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _wrapScreen(const HousingScreen(), providers: const []),
      );
      await tester.pumpAndSettle();

      expect(find.text('دليل سكن الطلاب والسماسرة المعتمدين 🏠'), findsOneWidget);
      expect(find.text('لا توجد خيارات سكن متاحة حالياً'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _wrapScreen(
          const HousingScreen(),
          providers: const [
            ProviderModel(
              id: 'real-house-1',
              name: 'سكن الجامعة المميز',
              category: 'سكن طلاب - بنين',
              location: 'أسيوط الجديدة - الحي الثاني',
              hasWifi: true,
              rating: 4.8,
              reviewsCount: 9,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('سكن الجامعة المميز'), findsOneWidget);
      expect(find.text('واي فاي مجاني'), findsWidgets);
    });

    testWidgets('ProviderDetailsScreen renders standard storefront, offers, and reviews',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const ProviderDetailsScreen(providerId: 'p1'),
          providers: _sampleProviders,
          detailProvider: _sampleProviders[0],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('وجبة مشويات ميكس'), findsOneWidget);
      expect(find.text('خصم 25%'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('اشتر 2 + 1 هدية'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('اشتر 2 + 1 هدية'), findsOneWidget);

      // Switch to Reviews tab
      await tester.scrollUntilVisible(
        find.text('التقييمات (1)'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('التقييمات (1)'));
      await tester.pumpAndSettle();
      expect(find.text('الأكل ممتاز وسريع'), findsOneWidget);
    });

    testWidgets('ProviderDetailsScreen renders PharmacyProviderLayout for pharmacies',
        (tester) async {
      await tester.pumpWidget(
        _wrapScreen(
          const ProviderDetailsScreen(providerId: 'p2'),
          providers: _sampleProviders,
          detailProvider: _sampleProviders[1],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تواصل مع الصيدلية'), findsOneWidget);
      expect(find.text('أرسل صورة الروشتة'), findsOneWidget);
      expect(find.text('بانادول إكسترا'), findsOneWidget);
    });
  });
}
