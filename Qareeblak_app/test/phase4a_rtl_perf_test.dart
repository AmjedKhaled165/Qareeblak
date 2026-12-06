import 'dart:async';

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
import 'package:qareeblak_app/core/constants/app_spacing.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/cart/presentation/widgets/booking_modals/playgrounds_booking_modal.dart';
import 'package:qareeblak_app/features/chat/data/chat_repository.dart';
import 'package:qareeblak_app/features/chat/domain/chat_models.dart';
import 'package:qareeblak_app/features/chat/presentation/customer_consultation_chat_screen.dart';
import 'package:qareeblak_app/features/chat/presentation/provider_consultation_chat_screen.dart';
import 'package:qareeblak_app/features/explore/data/providers_repository.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/explore/presentation/discovery_providers.dart';
import 'package:qareeblak_app/features/explore/presentation/explore_screen.dart';
import 'package:qareeblak_app/features/explore/presentation/widgets/pharmacy_provider_layout.dart';
import 'package:qareeblak_app/features/home/presentation/home_screen.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/notifications/presentation/notifications_provider.dart';
import 'package:qareeblak_app/features/notifications/presentation/widgets/notifications_sheet.dart';

class _MutableAuthSessionNotifier extends AuthSessionNotifier {
  _MutableAuthSessionNotifier(this._initial);
  final AuthSessionState _initial;

  @override
  AuthSessionState build() => _initial;

  void setTestState(AuthSessionState next) {
    state = next;
  }
}

class _FakeSocketService extends SocketService {
  @override
  void on(String event, void Function(dynamic data) handler) {}

  @override
  void off(String event, [void Function(dynamic data)? handler]) {}

  @override
  void joinConsultation(String consultationId) {}

  @override
  void leaveConsultation(String consultationId) {}

  @override
  void emitTyping({
    required String consultationId,
    required String userType,
    String? userName,
    String? userId,
  }) {}

  @override
  void emitStopTyping(String consultationId) {}
}

class _FakeChatRepository extends ChatRepository {
  _FakeChatRepository(this._messages)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<ChatMessageModel> _messages;

  @override
  Future<ChatMessagesPage> getMessages(
    String consultationId, {
    int limit = 50,
    int? lastId,
  }) async {
    return ChatMessagesPage(
      messages: _messages,
      hasMore: false,
      consultation: const ConsultationModel(
        id: 'c-1',
        customerId: '1',
        providerId: '10',
        customerName: 'سارة',
        providerName: 'صيدلية الشفاء',
      ),
    );
  }
}

class _RaceNotificationsRepository extends NotificationsRepository {
  _RaceNotificationsRepository()
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  int fetchCount = 0;
  final List<Completer<List<NotificationModel>>> pendingFetches = [];

  @override
  Future<List<NotificationModel>> getNotifications({
    bool unreadOnly = false,
  }) {
    fetchCount++;
    final completer = Completer<List<NotificationModel>>();
    pendingFetches.add(completer);
    return completer.future;
  }

  @override
  Future<int> getUnreadCount() async => 0;
}

class _StaticNotificationsRepository extends NotificationsRepository {
  _StaticNotificationsRepository(this._items)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<NotificationModel> _items;

  @override
  Future<List<NotificationModel>> getNotifications({
    bool unreadOnly = false,
  }) async =>
      _items;

  @override
  Future<int> getUnreadCount() async =>
      _items.where((n) => !n.isRead).length;
}

class _FakeProvidersListNotifier extends ProvidersListNotifier {
  _FakeProvidersListNotifier(this._items);
  final List<ProviderModel> _items;

  @override
  Future<List<ProviderModel>> build() async => _items;
}

class _FakeProvidersRepository extends ProvidersRepository {
  _FakeProvidersRepository(this._provider)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final ProviderModel _provider;

  @override
  Future<ProviderModel> getProviderById(String id) async => _provider;
}

Widget _wrapScreen(
  Widget child, {
  List<dynamic> overrides = const [],
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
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
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: inner!,
        ),
      ),
      home: child,
    ),
  );
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 4A — RTL, Overflow & Riverpod Hardening', () {
    testWidgets(
        '4.1 Chat bubbles use BorderRadiusDirectional tails aligned cleanly in RTL',
        (tester) async {
      final messages = [
        ChatMessageModel(
          id: 1,
          consultationId: 'c-1',
          senderType: 'customer',
          message: 'رسالة العميل',
          createdAt: DateTime(2026, 6, 15, 10, 0),
        ),
        ChatMessageModel(
          id: 2,
          consultationId: 'c-1',
          senderType: 'pharmacist',
          senderName: 'صيدلية الشفاء',
          message: 'رد الصيدلي',
          createdAt: DateTime(2026, 6, 15, 10, 1),
        ),
      ];

      final auth = _MutableAuthSessionNotifier(
        const AuthSessionState(
          isInitialized: true,
          isAuthenticated: true,
          role: UserRole.customer,
          userId: '1',
          name: 'سارة',
        ),
      );

      await tester.pumpWidget(
        _wrapScreen(
          const CustomerConsultationChatScreen(
            consultationId: 'c-1',
            providerId: '10',
            providerName: 'صيدلية الشفاء',
          ),
          overrides: [
            authSessionProvider.overrideWith(() => auth),
            chatRepositoryProvider.overrideWithValue(
              _FakeChatRepository(messages),
            ),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      Container? findBubbleForText(String msg) {
        final containers = tester.widgetList<Container>(
          find.ancestor(
            of: find.text(msg),
            matching: find.byType(Container),
          ),
        );
        for (final c in containers) {
          if (c.decoration is BoxDecoration) {
            final dec = c.decoration! as BoxDecoration;
            if (dec.borderRadius is BorderRadiusDirectional) return c;
          }
        }
        return null;
      }

      final myBubble = findBubbleForText('رسالة العميل');
      final otherBubble = findBubbleForText('رد الصيدلي');
      expect(myBubble, isNotNull);
      expect(otherBubble, isNotNull);

      final myRadius = (myBubble!.decoration! as BoxDecoration).borderRadius!
          as BorderRadiusDirectional;
      expect(myRadius.bottomStart, const Radius.circular(4));
      expect(
        myRadius.bottomEnd,
        const Radius.circular(AppSpacing.radiusLg),
      );

      final otherRadius = (otherBubble!.decoration! as BoxDecoration)
          .borderRadius! as BorderRadiusDirectional;
      expect(
        otherRadius.bottomStart,
        const Radius.circular(AppSpacing.radiusLg),
      );
      expect(otherRadius.bottomEnd, const Radius.circular(4));

      // Verify ProviderConsultationChatScreen mirrors outgoing/incoming tails too
      final provAuth = _MutableAuthSessionNotifier(
        const AuthSessionState(
          isInitialized: true,
          isAuthenticated: true,
          role: UserRole.provider,
          userId: '10',
          name: 'صيدلية الشفاء',
        ),
      );

      await tester.pumpWidget(
        _wrapScreen(
          const ProviderConsultationChatScreen(
            consultationId: 'c-1',
            customerName: 'سارة',
            providerId: '10',
          ),
          overrides: [
            authSessionProvider.overrideWith(() => provAuth),
            chatRepositoryProvider.overrideWithValue(
              _FakeChatRepository(messages),
            ),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final provMineBubble = findBubbleForText('رد الصيدلي');
      final provOtherBubble = findBubbleForText('رسالة العميل');
      expect(provMineBubble, isNotNull);
      expect(provOtherBubble, isNotNull);

      final provMineRadius = (provMineBubble!.decoration! as BoxDecoration)
          .borderRadius! as BorderRadiusDirectional;
      expect(provMineRadius.bottomStart, const Radius.circular(4));
      expect(
        provMineRadius.bottomEnd,
        const Radius.circular(AppSpacing.radiusLg),
      );
    });

    testWidgets(
        '4.2 Narrow 320px viewport with 1.3x text scale renders fixed widgets without overflow',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sampleProviders = [
        ProviderModel(
          id: 'p-1',
          name: 'صيدلية النور الحديثة في أسيوط الجديدة',
          category: 'صيدلية',
          location: 'الحي الأول - مجاورة ثانية',
          rating: 4.8,
          reviewsCount: 25,
          isOnline: true,
          services: [
            ServiceItemModel(
              id: 's-1',
              name: 'فيتامين سي فوار 1000 مجم عبوة اقتصادية',
              price: 120,
              offer: const ServiceOfferModel(
                type: 'discount',
                discountPercent: 25,
              ),
            ),
          ],
        ),
        const ProviderModel(
          id: 'p-2',
          name: 'مطعم الشام الملكي للمشويات',
          category: 'مطاعم',
          location: 'الحي الثاني',
          rating: 4.6,
          reviewsCount: 15,
          isOnline: true,
        ),
      ];

      final notifRepo = _StaticNotificationsRepository([
        NotificationModel(
          id: 1,
          userId: '1',
          title: 'عرض جديد',
          message: 'خصم 25% على طلبات الصيدلية اليوم فقط',
          type: 'info',
          isRead: false,
          createdAt: DateTime(2026, 6, 15, 12),
        ),
        NotificationModel(
          id: 2,
          userId: '1',
          title: 'تحديث الطلب',
          message: 'تم تعيين المندوب لطلبك رقم 105',
          type: 'info',
          isRead: false,
          createdAt: DateTime(2026, 6, 15, 11),
        ),
      ]);

      _MutableAuthSessionNotifier makeCustomerAuth() =>
          _MutableAuthSessionNotifier(
        const AuthSessionState(
          isInitialized: true,
          isAuthenticated: true,
          role: UserRole.customer,
          userId: '1',
          name: 'أحمد محمود',
        ),
      );

      // 1) NotificationsSheet at 320px + 1.3x
      await tester.pumpWidget(
        _wrapScreen(
          const Scaffold(body: NotificationsSheet()),
          textScale: 1.3,
          overrides: [
            authSessionProvider.overrideWith(makeCustomerAuth),
            notificationsRepositoryProvider.overrideWithValue(notifRepo),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 2) PharmacyProviderLayout at 320px + 1.3x
      await tester.pumpWidget(
        _wrapScreen(
          PharmacyProviderLayout(provider: sampleProviders.first),
          textScale: 1.3,
          overrides: [
            authSessionProvider.overrideWith(makeCustomerAuth),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 3) ExploreScreen at 320px + 1.3x (with active filter toolbar + 2-col grid)
      await tester.pumpWidget(
        _wrapScreen(
          const ExploreScreen(initialQuery: 'صيدلية'),
          textScale: 1.3,
          overrides: [
            authSessionProvider.overrideWith(makeCustomerAuth),
            providersListProvider
                .overrideWith(() => _FakeProvidersListNotifier(sampleProviders)),
            notificationsRepositoryProvider.overrideWithValue(notifRepo),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 4) HomeScreen at 320px + 1.3x
      await tester.pumpWidget(
        _wrapScreen(
          const HomeScreen(),
          textScale: 1.3,
          overrides: [
            authSessionProvider.overrideWith(makeCustomerAuth),
            providersListProvider
                .overrideWith(() => _FakeProvidersListNotifier(sampleProviders)),
            notificationsRepositoryProvider.overrideWithValue(notifRepo),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 5) PlaygroundsBookingModal at 320px + 1.3x
      final playgroundProvider = ProviderModel(
        id: 'pg-1',
        name: 'ملعب النيل الخماسي المكيف',
        category: 'حجز ملاعب',
        location: 'حي الجامعة',
        services: const [
          ServiceItemModel(
            id: 'avail-1',
            name: '__AVAILABILITY__',
            description: '200',
            price: 200,
          ),
        ],
      );
      await tester.pumpWidget(
        _wrapScreen(
          Scaffold(
            body: PlaygroundsBookingModal(provider: playgroundProvider),
          ),
          textScale: 1.3,
          overrides: [
            authSessionProvider.overrideWith(makeCustomerAuth),
            providersRepositoryProvider.overrideWithValue(
              _FakeProvidersRepository(playgroundProvider),
            ),
            socketServiceProvider.overrideWithValue(_FakeSocketService()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test(
        '4.2 exploreIndexedCatalogProvider memoizes indexing across search/filter updates',
        () async {
      final providers = [
        const ProviderModel(
          id: '1',
          name: 'مطعم النيل',
          category: 'مطاعم',
          location: 'أسيوط الجديدة',
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          providersListProvider
              .overrideWith(() => _FakeProvidersListNotifier(providers)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(providersListProvider.future);
      final catalogBefore = container.read(exploreIndexedCatalogProvider);

      container.read(exploreFilterProvider.notifier).setSearchQuery('نيل');
      container.read(exploreFilterProvider.notifier).setCategory('مطاعم');
      container
          .read(exploreFilterProvider.notifier)
          .setSortBy(ExploreSortOption.topRated);

      final catalogAfter = container.read(exploreIndexedCatalogProvider);
      expect(identical(catalogBefore, catalogAfter), true);
    });

    test(
        '4.3 Scoped authSessionProvider.select ignores unrelated field updates & generation token blocks stale async races',
        () async {
      final repo = _RaceNotificationsRepository();
      final authNotifier = _MutableAuthSessionNotifier(
        const AuthSessionState(
          isInitialized: true,
          isAuthenticated: true,
          isGuest: false,
          userId: 'user-A',
          displayId: 'A',
          phone: '01000000001',
          avatar: 'a1.png',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith(() => authNotifier),
          notificationsRepositoryProvider.overrideWithValue(repo),
          socketServiceProvider.overrideWithValue(_FakeSocketService()),
        ],
      );
      addTearDown(container.dispose);

      // Initial microtask refresh starts fetch #1 for user-A
      final sub = container.listen(notificationsProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(repo.fetchCount, 1);

      // Mutate unrelated session fields (phone, avatar) -> .select does NOT rebuild/refetch!
      authNotifier.setTestState(
        authNotifier.state.copyWith(
          phone: '01099999999',
          avatar: 'a2.png',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repo.fetchCount, 1);

      // Switch userId to user-B -> rebuilds and starts fetch #2 for user-B
      authNotifier.setTestState(
        const AuthSessionState(
          isInitialized: true,
          isAuthenticated: true,
          isGuest: false,
          userId: 'user-B',
          displayId: 'B',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repo.fetchCount, 2);

      // Complete user-B fetch first with B's notification
      repo.pendingFetches[1].complete([
        NotificationModel(
          id: 200,
          userId: 'user-B',
          title: 'User B',
          message: 'إشعار المستخدم B',
          type: 'info',
          isRead: false,
          createdAt: DateTime(2026, 6, 15, 13),
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(notificationsProvider).items.map((e) => e.id).toList(),
        [200],
      );

      // Now complete stale user-A fetch #1 -> MUST NOT overwrite user-B's state!
      repo.pendingFetches[0].complete([
        NotificationModel(
          id: 100,
          userId: 'user-A',
          title: 'Stale User A',
          message: 'إشعار قديم من حساب A',
          type: 'info',
          isRead: false,
          createdAt: DateTime(2026, 6, 15, 12),
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(notificationsProvider).items.map((e) => e.id).toList(),
        [200],
      );
    });
  });
}
