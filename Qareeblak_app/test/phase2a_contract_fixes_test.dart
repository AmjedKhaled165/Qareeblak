import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qareeblak_app/core/network/api_endpoints.dart';
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/features/admin/data/admin_repository.dart';
import 'package:qareeblak_app/features/admin/domain/admin_models.dart';
import 'package:qareeblak_app/features/auth/data/auth_repository.dart';
import 'package:qareeblak_app/features/chat/data/chat_repository.dart';
import 'package:qareeblak_app/features/partner/domain/partner_models.dart';
import 'package:qareeblak_app/features/tracking/data/tracking_repository.dart';
import 'package:qareeblak_app/features/wheel/domain/wheel_models.dart';

class _MemorySecureStorage extends SecureStorageService {
  final Map<String, String> _mem = {};

  @override
  Future<void> saveQareeblakToken(String token) async =>
      _mem['qareeblak_token'] = token;

  @override
  Future<String?> getQareeblakToken() async => _mem['qareeblak_token'];

  @override
  Future<void> saveHalanToken(String token) async =>
      _mem['halan_token'] = token;

  @override
  Future<String?> getHalanToken() async => _mem['halan_token'];

  @override
  Future<void> saveRefreshToken(String token) async =>
      _mem['refresh_token'] = token;

  @override
  Future<String?> getRefreshToken() async => _mem['refresh_token'];

  @override
  Future<void> saveCsrfToken(String token) async =>
      _mem['csrf_token'] = token;

  @override
  Future<String?> getCsrfToken() async => _mem['csrf_token'];

  @override
  Future<void> clearAll() async => _mem.clear();
}

typedef _AdapterHandler = ResponseBody Function(RequestOptions options);

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);
  final _AdapterHandler handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }
}

ResponseBody _jsonBody(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  group('Phase 2A HTTP API & Model Contracts', () {
    test('DioClient attaches halan_token to non-/halan routes and deduplicates csrfToken', () async {
      final storage = _MemorySecureStorage();
      await storage.saveHalanToken('halan-jwt-123');
      await storage.saveCsrfToken('csrf-abc');

      final client = DioClient(
        storage: storage,
        onSessionExpired: () async {},
      );

      late RequestOptions captured;
      client.dio.httpClientAdapter = _MockAdapter((options) {
        captured = options;
        return _jsonBody({'ok': true});
      });

      await client.request<Map<String, dynamic>>(
        ApiEndpoints.notifications,
        method: 'POST',
        data: {'test': true},
        options: Options(headers: {'Cookie': 'csrfToken=old-csrf; foo=bar'}),
      );

      expect(captured.headers['Authorization'], 'Bearer halan-jwt-123');
      expect(captured.headers['x-csrf-token'], 'csrf-abc');
      final cookie = captured.headers['Cookie']?.toString() ?? '';
      expect('csrfToken='.allMatches(cookie).length, 1);
      expect(cookie.contains('csrfToken=csrf-abc'), true);
      client.dio.close();
    });

    test('DioClient sends refreshToken in body and persists rotated refresh + halan_token', () async {
      final storage = _MemorySecureStorage();
      await storage.saveHalanToken('old-halan-token');
      await storage.saveRefreshToken('refresh-1');

      String? capturedRefreshBody;
      var callCount = 0;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        final bodyStr = await utf8.decoder.bind(req).join();
        if (req.uri.path == ApiEndpoints.refresh) {
          capturedRefreshBody = bodyStr;
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'success': true,
              'token': 'new-halan-token',
              'refreshToken': 'refresh-2',
            }));
          await req.response.close();
          return;
        }

        callCount += 1;
        if (callCount == 1) {
          req.response
            ..statusCode = 401
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'error': 'expired'}));
        } else {
          final auth = req.headers.value(HttpHeaders.authorizationHeader);
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'auth': auth}));
        }
        await req.response.close();
      });

      final client = DioClient(
        storage: storage,
        onSessionExpired: () async => fail('Should not expire after refresh'),
      );
      client.dio.options.baseUrl = 'http://127.0.0.1:${server.port}';

      final res = await client.request<Map<String, dynamic>>(ApiEndpoints.notifications);
      expect(res.data?['auth'], 'Bearer new-halan-token');
      expect(jsonDecode(capturedRefreshBody!)['refreshToken'], 'refresh-1');
      expect(await storage.getHalanToken(), 'new-halan-token');
      expect(await storage.getQareeblakToken(), isNull);
      expect(await storage.getRefreshToken(), 'refresh-2');
      client.dio.close();
    });

    test('TrackingRepository.rescheduleBooking sends strict UTC ISO-8601 ending in Z', () async {
      final storage = _MemorySecureStorage();
      await storage.saveQareeblakToken('q-token');
      final client = DioClient(storage: storage, onSessionExpired: () async {});

      late Map<String, dynamic> sentData;
      client.dio.httpClientAdapter = _MockAdapter((options) {
        sentData = Map<String, dynamic>.from(options.data as Map);
        return _jsonBody({'success': true, 'message': 'ok'});
      });

      final repo = TrackingRepository(client);
      await repo.rescheduleBooking(
        'ord_1',
        newDate: DateTime(2026, 12, 10, 14, 30),
      );

      final dateStr = sentData['newDate'].toString();
      expect(dateStr.endsWith('Z'), true);
      expect(sentData['updatedBy'], 'customer');
      client.dio.close();
    });

    test('resolveChatImageMediaType maps supported image extensions for multer', () {
      expect(resolveChatImageMediaType('photo.jpg').toString(), 'image/jpeg');
      expect(resolveChatImageMediaType('rx.PNG').toString(), 'image/png');
      expect(resolveChatImageMediaType('scan.webp').toString(), 'image/webp');
      expect(resolveChatImageMediaType('card.avif').toString(), 'image/avif');
    });

    test('HalanOrderModel parses price fallback and matches raw + encoded courier IDs', () {
      final order = HalanOrderModel.fromJson({
        'id': 'enc_order_1',
        'courier_id': 42,
        'courierId': 'enc_user_42',
        'price': '135.5',
        'source': 'manual',
      });

      expect(order.totalPrice, 135.5);
      expect(order.matchesCourier('42'), true);
      expect(order.matchesCourier('enc_user_42'), true);
      expect(order.matchesCourier('99'), false);
    });

    test('AdminPayoutModel, WhatsAppStatusModel, WheelPrizeModel & verifyCurrentAdminSession align with backend', () async {
      final payout = AdminPayoutModel.fromJson({
        'id': 9,
        'provider_id': 5,
        'provider_name': 'صيدلية النيل',
        'amount': '450.00',
        'payout_method': 'instapay',
        'reference_number': 'REF-88',
        'status': 'completed',
      });
      expect(payout.method, 'instapay');
      expect(payout.reference, 'REF-88');

      final wa = WhatsAppStatusModel.fromJson({
        'success': true,
        'status': {
          'instance': {
            'instanceName': 'qareeblak-main',
            'state': 'open',
          },
        },
      });
      expect(wa.connected, true);
      expect(wa.state, 'open');
      expect(wa.instanceName, 'qareeblak-main');

      final hardLuck = WheelPrizeModel.fromJson({
        'id': 1,
        'name': 'حظ أوفر',
        'prize_type': 'hard_luck',
        'prize_value': 0,
      });
      expect(hardLuck.isNoPrize, true);

      final scopedPrize = WheelPrizeModel.fromJson({
        'id': 2,
        'name': 'خصم الصيدلية',
        'prize_type': 'discount_percent',
        'prize_value': 15,
        'provider_id': 12,
        'encoded_provider_id': 'enc_prov_12',
      });
      expect(scopedPrize.isApplicableTo({'enc_prov_12'}), true);
      expect(scopedPrize.isApplicableTo({'12'}), true);
      expect(scopedPrize.isApplicableTo({'other'}), false);

      final storage = _MemorySecureStorage();
      await storage.saveQareeblakToken('owner-jwt');
      final client = DioClient(storage: storage, onSessionExpired: () async {});
      client.dio.httpClientAdapter = _MockAdapter((_) {
        return _jsonBody({
          'id': 'enc_u_1',
          'user_type': 'partner_owner',
          'name': 'Owner',
        });
      });
      final adminRepo = AdminRepository(client);
      expect(await adminRepo.verifyCurrentAdminSession(), true);
      client.dio.close();
    });

    test('AuthRepository.unwrapUserPayload and AdminRepository align with flat /auth/me & v2 WhatsApp endpoints', () async {
      final flat = AuthRepository.unwrapUserPayload({
        'id': 'enc_u_9',
        'display_id': 9,
        'user_type': 'Admin',
        'email': 'admin@qareeblak.com',
      });
      expect(flat?['id'], 'enc_u_9');
      expect(flat?['user_type'], 'Admin');

      final nested = AuthRepository.unwrapUserPayload({
        'user': {'id': 5, 'user_type': 'owner'},
      });
      expect(nested?['id'], 5);

      final nestedData = AuthRepository.unwrapUserPayload({
        'data': {
          'user': {'id': 7, 'user_type': 'customer'},
        },
      });
      expect(nestedData?['id'], 7);

      expect(AuthRepository.unwrapUserPayload({'error': 'Unauthorized'}), isNull);

      final storage = _MemorySecureStorage();
      await storage.saveQareeblakToken('admin-jwt');
      final client = DioClient(storage: storage, onSessionExpired: () async {});
      var roleToReturn = 'OWNER';
      client.dio.httpClientAdapter = _MockAdapter((options) {
        if (options.path == ApiEndpoints.login) {
          return _jsonBody({
            'success': true,
            'data': {
              'token': 'jwt_body_token',
              'refreshToken': 'refresh_from_body',
              'user': {'id': 1, 'user_type': 'Admin'},
            },
          });
        }
        return _jsonBody({
          'id': 'enc_admin_1',
          'user_type': roleToReturn,
          'email': 'admin@qareeblak.com',
        });
      });

      final adminRepo = AdminRepository(client, storage);
      expect(await adminRepo.verifyCurrentAdminSession(), true);
      roleToReturn = 'customer';
      expect(await adminRepo.verifyCurrentAdminSession(), false);

      final loginRes = await adminRepo.verifyAdminLogin(
        identifier: 'admin@qareeblak.com',
        password: 'SecretPassword!1',
      );
      expect(loginRes.ok, true);
      expect(loginRes.token, 'jwt_body_token');
      expect(await storage.getRefreshToken(), 'refresh_from_body');

      expect(ApiEndpoints.whatsappSendText, '/whatsapp/send-text');
      expect(ApiEndpoints.whatsappSendMedia, '/whatsapp/send-media');
      expect(ApiEndpoints.whatsappSendAudio, '/whatsapp/send-audio');
      expect(ApiEndpoints.whatsappSendLocation, '/whatsapp/send-location');
      expect(ApiEndpoints.whatsappFetchMedia, '/whatsapp/fetch-media');
      client.dio.close();
    });
  });
}
