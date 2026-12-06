import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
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
import 'package:qareeblak_app/core/network/dio_client.dart';
import 'package:qareeblak_app/core/network/socket_service.dart';
import 'package:qareeblak_app/core/storage/secure_storage_service.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/admin/data/admin_repository.dart';
import 'package:qareeblak_app/features/admin/domain/admin_models.dart';
import 'package:qareeblak_app/features/admin/presentation/shell/admin_security_gate_provider.dart';
import 'package:qareeblak_app/features/admin/presentation/wheel/admin_wheel_screen.dart';

class _StubAdminAuthNotifier extends AuthSessionNotifier {
  @override
  AuthSessionState build() => const AuthSessionState(
        isInitialized: true,
        isAuthenticated: true,
        role: UserRole.admin,
        userId: 'admin-1',
        name: 'مدير',
      );
}

class _VerifiedGate extends AdminSecurityGateNotifier {
  @override
  AdminSecurityGateState build() => const AdminSecurityGateState(
        isInitialized: true,
        isVerified: true,
      );
}

class _HardLuckAdminRepo extends AdminRepository {
  _HardLuckAdminRepo({this.throwOnLogin = false})
      : super(
          DioClient(
            storage: SecureStorageService(),
            onSessionExpired: () async {},
          ),
        );

  final bool throwOnLogin;
  bool updatedPrize = false;

  @override
  Future<AdminLoginCheckResult> verifyAdminLogin({
    required String identifier,
    required String password,
  }) async {
    if (throwOnLogin) {
      throw StateError('Simulated network client crash');
    }
    return const AdminLoginCheckResult(ok: true);
  }

  @override
  Future<List<AdminWheelPrizeModel>> getWheelPrizes() async => const [
        AdminWheelPrizeModel(
          id: 'p_hl',
          name: 'حظ أوفر المرة القادمة',
          prizeType: 'hard_luck',
          prizeValue: 0,
          probability: 40,
          color: '#64748B',
        ),
      ];

  @override
  Future<void> updateWheelPrize(String id, Map<String, dynamic> payload) async {
    updatedPrize = id == 'p_hl' && payload['prize_type'] == 'hard_luck';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  test('SocketService.off removes only targeted handler when callback provided', () {
    final socket = SocketService();
    void handlerA(dynamic _) {}
    void handlerB(dynamic _) {}

    socket.on('order-updated', handlerA);
    socket.on('order-updated', handlerB);
    expect(socket.listenerCount('order-updated'), 2);

    socket.off('order-updated', handlerA);
    expect(socket.listenerCount('order-updated'), 1);

    socket.off('order-updated');
    expect(socket.listenerCount('order-updated'), 0);
    socket.dispose();
  });

  test('AdminSecurityGateNotifier resets isSubmitting when login throws unexpectedly', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        authSessionProvider.overrideWith(_StubAdminAuthNotifier.new),
        adminRepositoryProvider.overrideWithValue(
          _HardLuckAdminRepo(throwOnLogin: true),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.read(adminSecurityGateProvider);
    await Future<void>.delayed(Duration.zero);
    final ok = await container
        .read(adminSecurityGateProvider.notifier)
        .submitCredentials(identifier: 'admin', password: 'secret');

    expect(ok, false);
    final gate = container.read(adminSecurityGateProvider);
    expect(gate.isSubmitting, false);
    expect(gate.errorMessage, isNotNull);
  });

  testWidgets('AdminWheelScreen opens & saves existing hard_luck prize without dropdown assertion crash', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repo = _HardLuckAdminRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_StubAdminAuthNotifier.new),
          adminSecurityGateProvider.overrideWith(_VerifiedGate.new),
          adminRepositoryProvider.overrideWithValue(repo),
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
          home: const AdminWheelScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حظ أوفر المرة القادمة'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.pencil).first);
    await tester.pumpAndSettle();

    expect(find.text('تعديل الجائزة'), findsOneWidget);
    await tester.tap(find.text('حفظ الجائزة'));
    await tester.pumpAndSettle();

    expect(repo.updatedPrize, true);
  });
}
