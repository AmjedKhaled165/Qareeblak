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
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/chat/presentation/chat_providers.dart';
import 'package:qareeblak_app/features/notifications/presentation/notifications_provider.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/partner/presentation/providers/courier_tracking_provider.dart';
import 'package:qareeblak_app/features/tracking/data/tracking_repository.dart';
import 'package:qareeblak_app/features/tracking/domain/tracking_models.dart';
import 'package:qareeblak_app/features/tracking/presentation/track_detail_screen.dart';

class _RecordingSocketService extends SocketService {
  _RecordingSocketService() {
    onEmitForTesting = (event, data) {
      emitted.add((event, data));
    };
  }

  final List<(String, dynamic)> emitted = [];
  final Map<String, List<void Function(dynamic)>> _testListeners = {};

  @override
  void on(String event, void Function(dynamic data) handler) {
    super.on(event, handler);
    _testListeners.putIfAbsent(event, () => []).add(handler);
  }

  @override
  void off(String event, [void Function(dynamic data)? handler]) {
    super.off(event, handler);
    if (handler != null) {
      _testListeners[event]?.remove(handler);
    } else {
      _testListeners.remove(event);
    }
  }

  void simulateIncoming(String event, dynamic payload) {
    final handlers = List<void Function(dynamic)>.from(
      _testListeners[event] ?? const [],
    );
    for (final h in handlers) {
      h(payload);
    }
  }
}

class _StubCourierSession extends AuthSessionNotifier {
  @override
  AuthSessionState build() => const AuthSessionState(
        isInitialized: true,
        isAuthenticated: true,
        isHalanSession: true,
        role: UserRole.partnerCourier,
        userId: 'enc_courier_77',
        displayId: '77',
        name: 'كريم المندوب',
      );
}

class _FakeCourierLocationAdapter implements CourierLocationAdapter {
  final StreamController<GpsFix> _ctrl = StreamController<GpsFix>.broadcast();

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<GpsFix?> getCurrentFix() async => const GpsFix(
        latitude: 27.270,
        longitude: 31.300,
        heading: 45,
        speed: 12,
        accuracy: 5,
      );

  @override
  Stream<GpsFix> watchFixes() => _ctrl.stream;

  void emitFix(GpsFix fix) => _ctrl.add(fix);

  Future<void> dispose() => _ctrl.close();
}

class _StubCustomerTrackingRepo extends TrackingRepository {
  _StubCustomerTrackingRepo(this._order)
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final TrackedOrderModel _order;

  @override
  Future<TrackedOrderModel> getOrderDetail(String id) async => _order;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Phase 2B Socket.io Notification & Session ID Matching', () {
    test('matchesNotificationRecipient matches encodedUserId and numeric displayId', () {
      expect(
        matchesNotificationRecipient(
          const {'userId': '42', 'encodedUserId': 'enc_u_42'},
          userId: 'enc_u_42',
          displayId: '42',
        ),
        isTrue,
      );

      expect(
        matchesNotificationRecipient(
          const {'userId': '42'},
          userId: 'enc_u_42',
          displayId: '42',
        ),
        isTrue,
      );

      expect(
        matchesNotificationRecipient(
          const {'userId': '99', 'encodedUserId': 'enc_u_99'},
          userId: 'enc_u_42',
          displayId: '42',
        ),
        isFalse,
      );

      expect(
        matchesNotificationRecipient(
          const {'notification': {'id': 1, 'title': 'تنبيه'}},
          userId: 'enc_u_42',
        ),
        isTrue,
      );
    });

    test('matchesSessionUserPayload matches encodedId, userId, and displayId safely', () {
      expect(
        matchesSessionUserPayload(
          const {'id': '77', 'encodedId': 'enc_u_77', 'role': 'partner'},
          userId: 'enc_u_77',
          displayId: '77',
        ),
        isTrue,
      );

      expect(
        matchesSessionUserPayload(
          const {'id': 77},
          userId: 'enc_u_77',
          displayId: '77',
        ),
        isTrue,
      );

      expect(
        matchesSessionUserPayload(
          const {'id': '12', 'encodedId': 'enc_u_12'},
          userId: 'enc_u_77',
          displayId: '77',
        ),
        isFalse,
      );
    });
  });

  group('Phase 2B Chat Presence & Typing Contracts', () {
    test('parsePharmacistOnlineStatus parses status/isOnline and filters by providerId', () {
      expect(
        parsePharmacistOnlineStatus(
          const {'providerId': '15', 'encodedProviderId': 'enc_p_15', 'status': 'online'},
          expectedProviderId: 'enc_p_15',
        ),
        isTrue,
      );
      expect(
        parsePharmacistOnlineStatus(
          const {'providerId': '15', 'status': 'offline', 'isOnline': false},
          expectedProviderId: '15',
        ),
        isFalse,
      );
      expect(
        parsePharmacistOnlineStatus(
          const {'providerId': '88', 'encodedProviderId': 'enc_p_88', 'status': 'online'},
          expectedProviderId: 'enc_p_15',
        ),
        isNull,
      );
      expect(
        parsePharmacistOnlineStatus(const {'isOnline': true}),
        isTrue,
      );
    });

    test('isSelfTypingEvent identifies self via userType, userId, or encodedUserId', () {
      expect(
        isSelfTypingEvent(
          const {'userType': 'customer', 'userName': 'أحمد'},
          selfSenderType: 'customer',
        ),
        isTrue,
      );
      expect(
        isSelfTypingEvent(
          const {'userId': 55, 'encodedUserId': 'enc_u_55', 'userName': 'أحمد'},
          selfSenderType: 'customer',
          userId: 'enc_u_55',
          displayId: '55',
        ),
        isTrue,
      );
      expect(
        isSelfTypingEvent(
          const {'userType': 'pharmacist', 'userId': 99, 'encodedUserId': 'enc_u_99'},
          selfSenderType: 'customer',
          userId: 'enc_u_55',
          displayId: '55',
        ),
        isFalse,
      );
    });
  });

  group('Phase 2B SocketService Emission & Tracking Room Contracts', () {
    test('SocketService emits aligned payloads, ref-counts admin_room, and replays presence on reconnect', () {
      final socket = _RecordingSocketService();

      socket.joinUserRoom(userId: 'enc_u_10', userType: 'provider');
      socket.emitPharmacistOnline('enc_p_25');
      socket.emitTyping(
        consultationId: '501',
        userName: 'د. سارة',
        userType: 'pharmacist',
      );
      socket.emitSendServiceOffer(
        consultationId: '501',
        providerId: 'enc_p_25',
        providerName: 'صيدلية الشفاء',
        serviceName: 'استشارة دوائية',
        estimatedPrice: 120,
      );
      socket.emitAcceptServiceOffer(
        consultationId: '501',
        messageId: 700,
        customerId: 'enc_u_10',
        offer: const {'serviceName': 'استشارة دوائية', 'estimatedPrice': 120},
      );
      socket.joinAdminRoom();
      socket.joinAdminRoom();
      expect(socket.adminRoomRefCount, 2);

      socket.setActiveCourierOrderIds(['ord_1', 'ord_2']);
      socket.emitDriverOnline('enc_c_7');
      socket.emitDriverLocation(
        courierId: 'enc_c_7',
        latitude: 27.27,
        longitude: 31.30,
        driverName: 'كريم',
      );

      // Simulate reconnect replay
      socket.emitted.clear();
      socket.replayActiveRoomsForTesting();

      expect(
        socket.emitted.any((e) => e.$1 == 'join-admin'),
        isTrue,
      );
      expect(
        socket.emitted.any((e) => e.$1 == 'pharmacist-online' && e.$2 == 'enc_p_25'),
        isTrue,
      );
      expect(
        socket.emitted.any((e) => e.$1 == 'driver-online' && e.$2 == 'enc_c_7'),
        isTrue,
      );

      socket.leaveAdminRoom();
      expect(socket.adminRoomRefCount, 1);
      socket.leaveAdminRoom();
      expect(socket.adminRoomRefCount, 0);
      expect(socket.emitted.any((e) => e.$1 == 'leave-admin'), isTrue);

      socket.emitPharmacistOffline('enc_p_25');
      expect(socket.onlineProviderIds, isEmpty);
      socket.dispose();
    });

    test('DriverLocationUpdate.matchesDriverId supports both numeric and encoded driver IDs', () {
      final update = DriverLocationUpdate.tryFromSocketMap(const {
        'driverId': 77,
        'encodedDriverId': 'enc_courier_77',
        'latitude': 27.275,
        'longitude': 31.305,
        'timestamp': '2026-12-06T12:00:00Z',
      });

      expect(update, isNotNull);
      expect(update!.matchesDriverId('77'), isTrue);
      expect(update.matchesDriverId('enc_courier_77'), isTrue);
      expect(update.matchesDriverId('99'), isFalse);
    });

    test('CourierTrackingNotifier includes active orderId and orderIds in sendLocation pings', () async {
      SharedPreferences.setMockInitialValues({});
      final socket = _RecordingSocketService();
      final adapter = _FakeCourierLocationAdapter();

      final container = ProviderContainer(
        overrides: [
          authSessionProvider.overrideWith(_StubCourierSession.new),
          socketServiceProvider.overrideWithValue(socket),
          courierLocationAdapterProvider.overrideWithValue(adapter),
        ],
      );
      addTearDown(() async {
        await adapter.dispose();
        container.dispose();
      });

      final notifier = container.read(courierTrackingProvider.notifier);
      notifier.setActiveOrderIds(['ord_enc_1', 'ord_enc_2']);
      await notifier.startTracking();

      final locEvents =
          socket.emitted.where((e) => e.$1 == 'sendLocation').toList();
      expect(locEvents, isNotEmpty);
      final payload = Map<String, dynamic>.from(locEvents.last.$2 as Map);
      expect(payload['orderId'], 'ord_enc_1');
      expect(payload['orderIds'], ['ord_enc_1', 'ord_enc_2']);
      expect(payload['courierId'], 'enc_courier_77');
    });

    testWidgets('TrackDetailScreen joins order & courier rooms and cleans up on dispose', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final socket = _RecordingSocketService();
      final order = TrackedOrderModel.fromJson(const {
        'id': 'enc_parent_50',
        'display_id': '50',
        'order_number': '50',
        'customer_name': 'محمد علي',
        'status': 'in_transit',
        'halan_order_id': '808',
        'encoded_halan_order_id': 'enc_halan_808',
        'courier_id': 77,
        'courierId': 'enc_courier_77',
        'courier_name': 'كريم المندوب',
        'delivery_fee': 25,
        'total_price': 150,
        'items': [
          {'name': 'وجبة', 'price': 150, 'quantity': 1},
        ],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socketServiceProvider.overrideWithValue(socket),
            trackingRepositoryProvider.overrideWithValue(
              _StubCustomerTrackingRepo(order),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.lightTheme,
            home: const TrackDetailScreen(
              trackingId: 'enc_parent_50',
              showLiveMap: false,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(
        socket.emitted.any(
          (e) => e.$1 == 'join-tracking' && e.$2 == 'enc_parent_50',
        ),
        isTrue,
      );
      expect(
        socket.emitted.any(
          (e) => e.$1 == 'join-driver-tracking' && e.$2 == 'enc_courier_77',
        ),
        isTrue,
      );
      expect(
        socket.emitted.any(
          (e) => e.$1 == 'join-tracking' && e.$2 == 'enc_halan_808',
        ),
        isTrue,
      );

      // Push live courier location ping
      socket.simulateIncoming('updateLocation', const {
        'driverId': 77,
        'encodedDriverId': 'enc_courier_77',
        'latitude': 27.281,
        'longitude': 31.312,
        'name': 'كريم المندوب',
      });
      await tester.pump();

      // Dispose screen and verify all rooms leave cleanly
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(
        socket.emitted.any(
          (e) => e.$1 == 'leave-driver-tracking' && e.$2 == 'enc_courier_77',
        ),
        isTrue,
      );
      expect(
        socket.emitted.any(
          (e) => e.$1 == 'leave-tracking' && e.$2 == 'enc_halan_808',
        ),
        isTrue,
      );
      expect(
        socket.emitted.any(
          (e) => e.$1 == 'leave-tracking' && e.$2 == 'enc_parent_50',
        ),
        isTrue,
      );
    });
  });
}
