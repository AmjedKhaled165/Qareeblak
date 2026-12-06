import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/auth/auth_session_provider.dart';
import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/chat/data/chat_repository.dart';
import 'package:qareeblak_app/features/chat/domain/chat_models.dart';
import 'package:qareeblak_app/features/chat/presentation/customer_consultation_chat_screen.dart';
import 'package:qareeblak_app/features/chat/presentation/provider_consultation_chat_screen.dart';
import 'package:qareeblak_app/features/chat/presentation/widgets/quote_builder_sheet.dart';
import 'package:qareeblak_app/features/notifications/data/notifications_repository.dart';
import 'package:qareeblak_app/features/notifications/domain/notification_model.dart';
import 'package:qareeblak_app/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:qareeblak_app/features/notifications/presentation/widgets/notifications_sheet.dart';

class _StubAuthSessionNotifier extends AuthSessionNotifier {
  _StubAuthSessionNotifier(this._initialState);

  final AuthSessionState _initialState;

  @override
  AuthSessionState build() => _initialState;
}

class _FakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = [];
  final Map<String, List<void Function(dynamic)>> handlers = {};

  @override
  void joinConsultation(String consultationId) {
    emitted.add(('join-consultation', consultationId));
  }

  @override
  void leaveConsultation(String consultationId) {
    emitted.add(('leave-consultation', consultationId));
  }

  @override
  void emitTyping({
    required String consultationId,
    required String userName,
    required String userType,
  }) {
    emitted.add(('typing', {'consultationId': consultationId, 'userName': userName}));
  }

  @override
  void emitStopTyping(String consultationId) {
    emitted.add(('stop-typing', consultationId));
  }

  @override
  void emitPharmacistOnline(String consultationId) {
    emitted.add(('pharmacist-online', consultationId));
  }

  @override
  void emitPharmacistOffline(String consultationId) {
    emitted.add(('pharmacist-offline', consultationId));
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
}

class _FakeChatRepository extends ChatRepository {
  _FakeChatRepository({
    List<ChatMessageModel>? seedMessages,
  })  : messages = List<ChatMessageModel>.from(seedMessages ?? const []),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<ChatMessageModel> messages;
  int startCalls = 0;
  int sendQuoteCalls = 0;
  int acceptQuoteCalls = 0;
  int readCalls = 0;

  @override
  Future<StartConsultationResult> startConsultation(String providerId) async {
    startCalls++;
    return const StartConsultationResult(consultationId: '501', isExisting: false);
  }

  @override
  Future<ChatMessagesPage> getMessages(
    String consultationId, {
    int limit = 50,
    int? lastId,
  }) async {
    return ChatMessagesPage(
      messages: List<ChatMessageModel>.from(messages),
      consultation: ConsultationModel(
        id: consultationId,
        customerId: '10',
        providerId: '25',
        providerName: 'صيدلية الشفاء',
        customerName: 'أحمد محمود',
      ),
      hasMore: false,
    );
  }

  @override
  Future<ChatMessageModel> sendMessage({
    required String consultationId,
    required String senderType,
    required String message,
  }) async {
    final saved = ChatMessageModel(
      id: messages.length + 100,
      consultationId: consultationId,
      senderType: senderType,
      message: message,
      createdAt: DateTime(2026, 12, 6, 12, 30),
    );
    messages.add(saved);
    return saved;
  }

  @override
  Future<int> markAsRead(String consultationId) async {
    readCalls++;
    return 1;
  }

  @override
  Future<ChatMessageModel> sendQuote({
    required String consultationId,
    required List<QuoteItemModel> items,
    String? appointmentDate,
    String? appointmentTime,
    String? appointmentType,
  }) async {
    sendQuoteCalls++;
    final total = items.fold<double>(0, (s, e) => s + e.price);
    final quoteJson = jsonEncode({
      'items': items.map((e) => e.toJson()).toList(),
      'totalPrice': total,
      'status': 'pending',
      'appointmentDate': ?appointmentDate,
      'appointmentTime': ?appointmentTime,
      'appointmentType': ?appointmentType,
    });
    final saved = ChatMessageModel(
      id: messages.length + 200,
      consultationId: consultationId,
      senderType: 'pharmacist',
      message: quoteJson,
      messageType: 'order_quote',
      createdAt: DateTime(2026, 12, 6, 12, 35),
    );
    messages.add(saved);
    return saved;
  }

  @override
  Future<AcceptQuoteResult> acceptQuote({
    required String consultationId,
    required int messageId,
    String addressArea = '',
    String addressDetails = '',
    String phone = '',
  }) async {
    acceptQuoteCalls++;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      final raw = messages[idx].message ?? '{}';
      final decoded = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      decoded['status'] = 'accepted';
      decoded['bookingId'] = '909';
      messages[idx] = messages[idx].copyWith(message: jsonEncode(decoded));
    }
    final sysMsg = ChatMessageModel(
      id: 999,
      consultationId: consultationId,
      senderType: 'customer',
      messageType: 'system',
      message: '✅ تم قبول العرض وإنشاء الطلب رقم #909',
      createdAt: DateTime(2026, 12, 6, 12, 40),
    );
    messages.add(sysMsg);
    return AcceptQuoteResult(bookingId: '909', systemMessage: sysMsg);
  }
}

class _FakeNotificationsRepository extends NotificationsRepository {
  _FakeNotificationsRepository({
    List<NotificationModel>? seed,
  })  : items = List<NotificationModel>.from(seed ?? const []),
        super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final List<NotificationModel> items;
  int markReadCalls = 0;
  int markAllCalls = 0;

  @override
  Future<List<NotificationModel>> getNotifications({
    bool unreadOnly = false,
  }) async {
    if (unreadOnly) {
      return items.where((n) => !n.isRead).toList();
    }
    return List<NotificationModel>.from(items);
  }

  @override
  Future<int> getUnreadCount() async {
    return items.where((n) => !n.isRead).length;
  }

  @override
  Future<void> markAsRead(int id) async {
    markReadCalls++;
    final idx = items.indexWhere((n) => n.id == id);
    if (idx != -1) {
      items[idx] = items[idx].copyWith(isRead: true);
    }
  }

  @override
  Future<void> markAllAsRead() async {
    markAllCalls++;
    for (var i = 0; i < items.length; i++) {
      items[i] = items[i].copyWith(isRead: true);
    }
  }
}

Widget _wrap(
  Widget child, {
  AuthSessionState? session,
  _FakeChatRepository? chatRepo,
  _FakeNotificationsRepository? notifRepo,
  _FakeSocketService? socket,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authSessionProvider.overrideWith(
        () => _StubAuthSessionNotifier(
          session ??
              const AuthSessionState(
                isInitialized: true,
                isAuthenticated: true,
                role: UserRole.customer,
                userId: '10',
                name: 'أحمد محمود',
                phone: '01012345678',
              ),
        ),
      ),
      if (chatRepo != null) chatRepositoryProvider.overrideWithValue(chatRepo),
      if (notifRepo != null)
        notificationsRepositoryProvider.overrideWithValue(notifRepo),
      if (socket != null) socketServiceProvider.overrideWithValue(socket),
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
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Phase 4A Domain Parsing & Deep Links', () {
    test('QuoteDataModel parses REST order_quote & Socket OFFER_PAYLOAD formats', () {
      final restRaw = jsonEncode({
        'items': [
          {'name': 'بنادول إكسترا', 'price': 45},
          {'name': 'فيتامين سي', 'price': 80},
        ],
        'totalPrice': 125,
        'status': 'accepted',
        'bookingId': 771,
      });
      final restQuote = QuoteDataModel.tryParseMessage(restRaw, 'order_quote');
      expect(restQuote, isNotNull);
      expect(restQuote!.items.length, 2);
      expect(restQuote.totalPrice, 125);
      expect(restQuote.isAccepted, isTrue);
      expect(restQuote.bookingId, '771');

      const offerRaw =
          'OFFER_PAYLOAD:{"type":"SERVICE_OFFER","serviceName":"صيانة تكييف","estimatedPrice":350,"status":"PENDING","appointmentDate":"2026-12-10","notes":"شامل الفحص"}';
      final offerQuote = QuoteDataModel.tryParseMessage(offerRaw, 'text');
      expect(offerQuote, isNotNull);
      expect(offerQuote!.isServiceOfferFormat, isTrue);
      expect(offerQuote.isCarService, isTrue);
      expect(offerQuote.items.first.name, 'صيانة تكييف');
      expect(offerQuote.totalPrice, 350);
      expect(offerQuote.isAccepted, isFalse);
    });

    test('NotificationModel resolves deep-link routes accurately by type', () {
      final chatNotif = NotificationModel.fromJson({
        'id': 1,
        'user_id': 10,
        'title': 'رسالة جديدة',
        'message': 'تم الرد على استشارتك',
        'type': 'chat_alert',
        'reference_id': '501',
        'is_read': false,
        'created_at': '2026-12-06T10:00:00Z',
      });
      expect(chatNotif.resolveRoutePath(), '/chat/501');

      final orderNotif = NotificationModel.fromJson({
        'id': 2,
        'user_id': 10,
        'title': 'تحديث الطلب',
        'message': 'المندوب في الطريق',
        'type': 'status_update',
        'reference_id': '889',
        'is_read': true,
      });
      expect(orderNotif.resolveRoutePath(), '/track/889');

      final infoNotif = NotificationModel.fromJson({
        'id': 3,
        'user_id': 10,
        'title': 'عرض اليوم',
        'message': 'خصم 20% بمناسبة الافتتاح',
        'type': 'info',
      });
      expect(infoNotif.resolveRoutePath(), isNull);
    });
  });

  group('Phase 4A Real-Time Notification Center UI', () {
    testWidgets('NotificationBellButton hides for guests and caps badge at 9+', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const NotificationBellButton(),
          session: const AuthSessionState(
            isInitialized: true,
            isAuthenticated: true,
            isGuest: true,
            role: UserRole.guest,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.bell), findsNothing);

      final fakeRepo = _FakeNotificationsRepository(
        seed: List.generate(
          11,
          (i) => NotificationModel(
            id: i + 1,
            userId: '10',
            title: 'إشعار ${i + 1}',
            message: 'تفاصيل الإشعار ${i + 1}',
            type: 'info',
            isRead: false,
            createdAt: DateTime(2026, 12, 6, 10, i),
          ),
        ),
      );

      await tester.pumpWidget(
        _wrap(
          const NotificationBellButton(),
          notifRepo: fakeRepo,
          socket: _FakeSocketService(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.bell), findsOneWidget);
      expect(find.text('9+'), findsOneWidget);
    });

    testWidgets('NotificationsSheet filters unread and marks all read', (tester) async {
      final fakeRepo = _FakeNotificationsRepository(
        seed: [
          NotificationModel(
            id: 1,
            userId: '10',
            title: 'إشعار غير مقروء',
            message: 'محتوى غير مقروء',
            type: 'info',
            isRead: false,
            createdAt: DateTime(2026, 12, 6, 11, 0),
          ),
          NotificationModel(
            id: 2,
            userId: '10',
            title: 'إشعار قديم مقروء',
            message: 'محتوى مقروء مسبقاً',
            type: 'info',
            isRead: true,
            createdAt: DateTime(2026, 12, 5, 11, 0),
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const NotificationsSheet(),
          notifRepo: fakeRepo,
          socket: _FakeSocketService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إشعار غير مقروء'), findsOneWidget);
      expect(find.text('إشعار قديم مقروء'), findsOneWidget);

      await tester.tap(find.text('غير المقروءة'));
      await tester.pumpAndSettle();
      expect(find.text('إشعار غير مقروء'), findsOneWidget);
      expect(find.text('إشعار قديم مقروء'), findsNothing);

      await tester.tap(find.text('تحديد الكل كمقروء'));
      await tester.pumpAndSettle();
      expect(fakeRepo.markAllCalls, 1);
      expect(find.text('لا توجد إشعارات غير مقروءة'), findsOneWidget);
    });
  });

  group('Phase 4A Customer & Provider Consultation Chat UI', () {
    testWidgets('Customer chat starts consultation, sends message & accepts quote', (tester) async {
      final quoteJson = jsonEncode({
        'items': [
          {'name': 'أوجمنتين 1 جم', 'price': 95},
        ],
        'totalPrice': 95,
        'status': 'pending',
      });
      final fakeRepo = _FakeChatRepository(
        seedMessages: [
          ChatMessageModel(
            id: 10,
            consultationId: '501',
            senderType: 'pharmacist',
            message: quoteJson,
            messageType: 'order_quote',
            createdAt: DateTime(2026, 12, 6, 12, 0),
          ),
        ],
      );
      final fakeSocket = _FakeSocketService();

      await tester.pumpWidget(
        _wrap(
          const CustomerConsultationChatScreen(
            providerId: '25',
            providerName: 'صيدلية الشفاء',
          ),
          chatRepo: fakeRepo,
          socket: fakeSocket,
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeRepo.startCalls, 1);
      expect(
        fakeSocket.emitted.any((e) => e.$1 == 'join-consultation' && e.$2 == '501'),
        isTrue,
      );
      expect(
        find.textContaining('ضمان المنصة 14 يوماً'),
        findsOneWidget,
      );
      expect(find.text('أوجمنتين 1 جم'), findsOneWidget);

      // Send a text message
      await tester.enterText(
        find.byType(TextField),
        'هل الدواء متوفر الآن؟',
      );
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(find.text('هل الدواء متوفر الآن؟'), findsOneWidget);

      // Accept quote confirmation sheet
      await tester.tap(find.text('قبول العرض وتأكيد الطلب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد القبول وإنشاء الطلب'));
      await tester.pumpAndSettle();

      expect(fakeRepo.acceptQuoteCalls, 1);
      expect(find.textContaining('طلب #909'), findsWidgets);
    });

    testWidgets('Provider chat opens Quote Builder, computes live total & sends quote', (tester) async {
      final fakeRepo = _FakeChatRepository(
        seedMessages: [
          ChatMessageModel(
            id: 1,
            consultationId: '501',
            senderType: 'customer',
            senderName: 'أحمد محمود',
            message: 'محتاج علاج للبرد',
            createdAt: DateTime(2026, 12, 6, 11, 50),
          ),
        ],
      );
      final fakeSocket = _FakeSocketService();

      await tester.pumpWidget(
        _wrap(
          const ProviderConsultationChatScreen(
            consultationId: '501',
            customerName: 'أحمد محمود',
            customerPhone: '01012345678',
          ),
          chatRepo: fakeRepo,
          socket: fakeSocket,
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeRepo.readCalls, greaterThanOrEqualTo(1));
      expect(
        fakeSocket.emitted.any((e) => e.$1 == 'pharmacist-online' && e.$2 == '25'),
        isTrue,
      );
      expect(find.text('محتاج علاج للبرد'), findsOneWidget);

      // Open Quote Builder modal
      await tester.tap(find.text('عرض سعر'));
      await tester.pumpAndSettle();
      expect(find.text('إنشاء عرض سعر'), findsOneWidget);
      expect(find.text('رحلة / موعد'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'اسم المنتج / الخدمة...'),
        'كونجستال أقراص',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'السعر'),
        '40',
      );
      await tester.pumpAndSettle();

      expect(find.text('40 ج.م'), findsWidgets);
      await tester.tap(find.text('إرسال العرض'));
      await tester.pumpAndSettle();

      expect(fakeRepo.sendQuoteCalls, 1);
      expect(find.text('كونجستال أقراص'), findsOneWidget);
    });

    testWidgets('QuoteBuilderSheet Car Service mode renders trip date and time fields', (tester) async {
      await tester.pumpWidget(
        _wrap(const QuoteBuilderSheet(isCarService: true)),
      );
      await tester.pumpAndSettle();

      expect(find.text('إرسال عرض توصيل / موعد'), findsOneWidget);
      expect(find.text('الخدمة'), findsOneWidget);
      expect(find.text('تاريخ الرحلة'), findsOneWidget);
      expect(find.text('وقت الرحلة'), findsOneWidget);
    });
  });
}
