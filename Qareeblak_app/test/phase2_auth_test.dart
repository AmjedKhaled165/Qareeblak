import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:qareeblak_app/core/auth/user_role.dart';
import 'package:qareeblak_app/core/theme/app_theme.dart';
import 'package:qareeblak_app/features/auth/domain/auth_validators.dart';
import 'package:qareeblak_app/features/auth/presentation/join_provider_screen.dart';
import 'package:qareeblak_app/features/auth/presentation/legal_screens.dart';
import 'package:qareeblak_app/features/auth/presentation/login_portal_screen.dart';
import 'package:qareeblak_app/features/auth/presentation/partner_login_screen.dart';
import 'package:qareeblak_app/features/auth/presentation/user_login_screen.dart';
import 'package:qareeblak_app/features/auth/presentation/widgets/auth_guard_modal.dart';

Widget _wrapRtl(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      locale: const Locale('ar', 'EG'),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('AuthValidators', () {
    test('validates Arabic and Latin multi-word names', () {
      expect(AuthValidators.isFullNameValid('أحمد محمد'), isTrue);
      expect(AuthValidators.isFullNameValid('Ahmed Khaled'), isTrue);
      expect(AuthValidators.isFullNameValid('أحمد'), isFalse);
      expect(AuthValidators.isFullNameValid('أحمد 123'), isFalse);
    });

    test('validates emails, phones, and OTP codes', () {
      expect(AuthValidators.isEmailValid('user@qareeblak.com'), isTrue);
      expect(AuthValidators.isEmailValid('bad-email'), isFalse);

      expect(AuthValidators.isPhoneValid('01012345678'), isTrue);
      expect(AuthValidators.isPhoneValid('12345'), isFalse);

      expect(AuthValidators.isOtpValid('123456'), isTrue);
      expect(AuthValidators.isOtpValid('12'), isFalse);
    });

    test('enforces strong password rules', () {
      expect(AuthValidators.isPasswordStrong('weak'), isFalse);
      expect(AuthValidators.isPasswordStrong('NoSymbol12'), isFalse);
      expect(AuthValidators.isPasswordStrong('Qareeblak@2026'), isTrue);
    });
  });

  group('UserRole mapping', () {
    test('maps customer, provider, partner, and admin strings accurately', () {
      expect(UserRole.fromBackendString('customer'), UserRole.customer);
      expect(UserRole.fromBackendString('pharmacy'), UserRole.provider);
      expect(UserRole.fromBackendString('restaurant'), UserRole.provider);
      expect(UserRole.fromBackendString('partner_owner'), UserRole.partnerOwner);
      expect(
        UserRole.fromBackendString('supervisor', isHalanSession: true),
        UserRole.partnerSupervisor,
      );
      expect(
        UserRole.fromBackendString('courier', isHalanSession: true),
        UserRole.partnerCourier,
      );
      expect(UserRole.fromBackendString('admin'), UserRole.admin);
    });
  });

  group('Phase 2 Auth & Legal Screens', () {
    testWidgets('LoginPortalScreen displays customer and partner cards', (
      tester,
    ) async {
      await tester.pumpWidget(_wrapRtl(const LoginPortalScreen()));
      await tester.pumpAndSettle();

      expect(find.text('أنا عميل'), findsOneWidget);
      expect(find.text('أنا مقدم خدمة'), findsOneWidget);
      expect(find.text('دخول كمستخدم'), findsOneWidget);
      expect(find.text('دخول كشريك'), findsOneWidget);
    });

    testWidgets('UserLoginScreen toggles register tab and password checklist', (
      tester,
    ) async {
      await tester.pumpWidget(_wrapRtl(const UserLoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('دخول'), findsOneWidget);
      await tester.tap(find.text('إنشاء حساب جديد'));
      await tester.pumpAndSettle();

      expect(find.text('الاسم بالكامل'), findsOneWidget);
      expect(find.text('8 أحرف على الأقل'), findsOneWidget);
      expect(find.text('متابعة وإنشاء حساب'), findsOneWidget);
    });

    testWidgets('PartnerLoginScreen renders partner login UI', (tester) async {
      await tester.pumpWidget(_wrapRtl(const PartnerLoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('بوابة مقدمي الخدمة'), findsOneWidget);
      expect(find.text('اسم المستخدم أو البريد الإلكتروني'), findsOneWidget);
      expect(find.text('انضم إلينا الآن'), findsOneWidget);
    });

    testWidgets('JoinProviderScreen renders form fields', (tester) async {
      await tester.pumpWidget(_wrapRtl(const JoinProviderScreen()));
      await tester.pumpAndSettle();

      expect(find.text('انضم لشركاء النجاح'), findsOneWidget);
      expect(find.text('بيانات النشاط التجاري'), findsOneWidget);
      expect(find.text('إنشاء حسابي مجاناً 🚀'), findsOneWidget);
    });

    testWidgets('PrivacyScreen, TermsScreen, and AuthGuardModal render', (
      tester,
    ) async {
      await tester.pumpWidget(_wrapRtl(const PrivacyScreen()));
      await tester.pumpAndSettle();
      expect(find.text('سياسة الخصوصية'), findsWidgets);

      await tester.pumpWidget(_wrapRtl(const TermsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('شروط الاستخدام'), findsWidgets);

      await tester.pumpWidget(
        _wrapRtl(AuthGuardModal(onLogin: () {})),
      );
      await tester.pumpAndSettle();
      expect(find.text('يجب تسجيل الدخول'), findsOneWidget);
      expect(find.text('تسجيل الدخول / إنشاء حساب'), findsOneWidget);
    });
  });
}
