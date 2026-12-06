import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qareeblak_app/core/network/api_exceptions.dart';
import 'package:qareeblak_app/core/network/error_mapper.dart';
import 'package:qareeblak_app/core/observability/error_reporter.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/explore/domain/discovery_models.dart';
import 'package:qareeblak_app/features/explore/presentation/craftsmen_screen.dart';
import 'package:qareeblak_app/features/explore/presentation/discovery_providers.dart';
import 'package:qareeblak_app/features/explore/presentation/housing_screen.dart';

class _EmptyProvidersNotifier extends ProvidersListNotifier {
  _EmptyProvidersNotifier(this._items);

  final List<ProviderModel> _items;
  int refreshCalls = 0;

  @override
  Future<List<ProviderModel>> build() async => _items;

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _FailingProvidersNotifier extends ProvidersListNotifier {
  @override
  Future<List<ProviderModel>> build() async {
    throw Exception('SocketException: Failed host lookup');
  }
}

class _FakeCrashlyticsBackend implements CrashlyticsBackend {
  bool? collectionEnabled;
  final List<FlutterErrorDetails> flutterErrors = [];
  final List<({Object error, StackTrace? stack, String? reason, bool fatal})>
      recordedErrors = [];
  final Map<String, Object> customKeys = {};

  @override
  Future<void> setCrashlyticsCollectionEnabled(bool enabled) async {
    collectionEnabled = enabled;
  }

  @override
  Future<void> recordFlutterFatalError(FlutterErrorDetails details) async {
    flutterErrors.add(details);
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    recordedErrors.add(
      (error: error, stack: stack, reason: reason, fatal: fatal),
    );
  }

  @override
  Future<void> setCustomKey(String key, Object value) async {
    customKeys[key] = value;
  }
}

Widget _wrapRtl(Widget child, List<dynamic> overrides) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides.cast(),
    child: MaterialApp(
      locale: const Locale('ar', 'EG'),
      theme: AppTheme.lightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

void main() {
  group('Phase 4B — Localization, Mock Cleanup & Release Hardening', () {
    test('formatArabicError maps technical exceptions safely without leaks', () {
      expect(
        formatArabicError(const ApiException(message: 'البيانات غير مكتملة')),
        'البيانات غير مكتملة',
      );

      expect(
        formatArabicError(
          const ApiException(
            statusCode: 500,
            message: '<!DOCTYPE html><html>Internal Server Error</html>',
          ),
        ),
        'حدث خطأ في الخادم، يرجى المحاولة مرة أخرى لاحقاً.',
      );

      expect(
        formatArabicError(
          const ApiException(
            isTimeout: true,
            message: 'Receive timeout exceeded',
          ),
        ),
        'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.',
      );

      final req = RequestOptions(path: '/test');
      expect(
        formatArabicError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.connectionTimeout,
          ),
        ),
        'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.',
      );

      expect(
        formatArabicError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.connectionError,
          ),
        ),
        'تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.',
      );

      expect(
        formatArabicError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.badResponse,
            response: Response<dynamic>(
              requestOptions: req,
              statusCode: 401,
              data: const {'message': 'Unauthorized'},
            ),
          ),
        ),
        'انتهت صلاحية الجلسة — يرجى تسجيل الدخول',
      );

      expect(
        formatArabicError(const SocketException('Connection refused')),
        'تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.',
      );

      expect(
        formatArabicError(TimeoutException('timeout')),
        'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مجدداً.',
      );

      expect(
        formatArabicError(const FormatException('Unexpected character')),
        'تعذر قراءة استجابة الخادم بشكل صحيح، يرجى المحاولة مجدداً.',
      );

      final unknown = formatArabicError(
        Exception('Null check operator used on a null value'),
      );
      expect(unknown, 'حدث خطأ غير متوقع، يرجى المحاولة مرة أخرى.');
      expect(unknown.contains('Exception'), isFalse);

      expect(
        formatArabicActionError(
          'تعذر حذف المنتج',
          Exception('Exception: SocketException: Failed host lookup'),
        ),
        'تعذر حذف المنتج: تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.',
      );

      expect(
        formatArabicError(Exception('رسالة عربية مخصصة')),
        'رسالة عربية مخصصة',
      );
    });

    testWidgets(
      'CraftsmenScreen and HousingScreen show Arabic empty/error states instead of mock Unsplash items',
      (tester) async {
        final craftsmenNotifier = _EmptyProvidersNotifier(const []);
        await tester.pumpWidget(
          _wrapRtl(
            const CraftsmenScreen(),
            [providersListProvider.overrideWith(() => craftsmenNotifier)],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('لا يوجد صنايعية متاحون حالياً'), findsOneWidget);
        expect(find.text('تحديث القائمة'), findsOneWidget);
        expect(find.textContaining('الأسطى مصطفى كمال'), findsNothing);

        await tester.ensureVisible(find.text('تحديث القائمة'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تحديث القائمة'));
        await tester.pump();
        expect(craftsmenNotifier.refreshCalls, 1);

        final housingNotifier = _EmptyProvidersNotifier(const []);
        await tester.pumpWidget(
          _wrapRtl(
            const HousingScreen(),
            [providersListProvider.overrideWith(() => housingNotifier)],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('لا توجد خيارات سكن متاحة حالياً'), findsOneWidget);
        expect(find.text('تحديث القائمة'), findsOneWidget);
        expect(find.textContaining('سكن الفردوس للطلاب'), findsNothing);

        // Error state maps raw exception cleanly to Arabic retry UI.
        await tester.pumpWidget(
          _wrapRtl(
            const CraftsmenScreen(),
            [
              providersListProvider.overrideWith(
                () => _FailingProvidersNotifier(),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('تعذر الاتصال بالخادم. تأكد من اتصالك بالإنترنت.'),
          findsOneWidget,
        );
      },
    );

    test(
      'AppErrorReporter safely no-ops without Firebase and records non-PII context when enabled',
      () async {
        final uninitBackend = _FakeCrashlyticsBackend();
        final offlineReporter = AppErrorReporter(
          backend: uninitBackend,
          isFirebaseReadyCheck: () => false,
          enableCollectionOverride: true,
        );

        await offlineReporter.initialize(firebaseReady: false);
        expect(offlineReporter.isEnabled, isFalse);

        final details = FlutterErrorDetails(exception: StateError('test'));
        offlineReporter.recordFlutterError(details);
        expect(
          offlineReporter.recordPlatformError(
            StateError('platform'),
            StackTrace.current,
          ),
          isTrue,
        );
        await offlineReporter.recordError(
          StateError('nonfatal'),
          StackTrace.current,
        );
        await offlineReporter.setSessionContext(
          isAuthenticated: true,
          isGuest: false,
          role: 'customer',
        );

        expect(uninitBackend.collectionEnabled, isNull);
        expect(uninitBackend.flutterErrors, isEmpty);
        expect(uninitBackend.recordedErrors, isEmpty);
        expect(uninitBackend.customKeys, isEmpty);

        final readyBackend = _FakeCrashlyticsBackend();
        final activeReporter = AppErrorReporter(
          backend: readyBackend,
          isFirebaseReadyCheck: () => true,
          enableCollectionOverride: true,
        );

        await activeReporter.initialize(firebaseReady: true);
        expect(activeReporter.isEnabled, isTrue);
        expect(readyBackend.collectionEnabled, isTrue);

        activeReporter.recordFlutterError(details);
        expect(readyBackend.flutterErrors, hasLength(1));

        expect(
          activeReporter.recordPlatformError(
            ArgumentError('bad arg'),
            StackTrace.current,
          ),
          isTrue,
        );
        expect(readyBackend.recordedErrors.last.fatal, isTrue);

        await activeReporter.setSessionContext(
          isAuthenticated: true,
          isGuest: false,
          role: 'partnerCourier',
        );
        expect(readyBackend.customKeys, {
          'auth_state': 'authenticated',
          'user_role': 'partnerCourier',
          'is_guest': false,
        });
        expect(readyBackend.customKeys.containsKey('email'), isFalse);
        expect(readyBackend.customKeys.containsKey('phone'), isFalse);
      },
    );
  });
}
