import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/network/api_exceptions.dart';
import '../data/auth_repository.dart';
import '../data/google_auth_adapter.dart';
import '../domain/auth_models.dart';

@immutable
class AuthActionState {
  const AuthActionState({
    this.isLoading = false,
    this.error,
    this.errorType,
    this.infoMessage,
  });

  final bool isLoading;
  final String? error;
  final String? errorType;
  final String? infoMessage;

  AuthActionState copyWith({
    bool? isLoading,
    String? error,
    String? errorType,
    String? infoMessage,
    bool clearError = false,
    bool clearInfo = false,
  }) {
    return AuthActionState(
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
      errorType: clearError ? null : (errorType ?? this.errorType),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}

class AuthController extends Notifier<AuthActionState> {
  @override
  AuthActionState build() => const AuthActionState();

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  void clearError() {
    if (state.error != null || state.errorType != null) {
      state = state.copyWith(clearError: true);
    }
  }

  Future<bool> loginCustomer({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _repo.login(
        identifier: email,
        password: password,
      );
      if (result.role == UserRole.provider ||
          result.role == UserRole.admin ||
          (result.role?.isPartnerStaff ?? false)) {
        await _repo.logout();
        state = state.copyWith(
          isLoading: false,
          error:
              'عذراً، هذا الحساب مسجل كمقدم خدمة أو إدارة. الرجاء الدخول من بوابة الشركاء.',
        );
        return false;
      }
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      );
      return false;
    }
  }

  Future<bool> sendRegisterOtp(String email) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.sendRegisterOtp(email);
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'فشل إرسال رمز التحقق',
      );
      return false;
    }
  }

  Future<bool> registerCustomer({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String otp,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.register(
        name: name,
        email: email,
        password: password,
        phone: phone,
        otp: otp,
      );
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'رمز التحقق غير صحيح أو منتهي الصلاحية.',
      );
      return false;
    }
  }

  Future<bool> guestLogin() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.guestLogin();
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'تعذر تسجيل الدخول كزائر حالياً.',
      );
      return false;
    }
  }

  /// Signs in with Google via Firebase Auth and syncs with `POST /api/auth/google-sync`.
  /// Returns `AuthResult` so UI can route to `/complete-phone` when `phoneRequired`.
  Future<AuthResult> googleSignIn() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final creds = await ref.read(googleAuthAdapterProvider).signIn();
      if (creds == null) {
        const msg = 'تم إلغاء تسجيل الدخول عبر Google.';
        state = state.copyWith(isLoading: false, error: msg);
        return const AuthResult(success: false, error: msg);
      }

      final result = await _repo.googleSync(
        email: creds.email,
        firebaseIdToken: creds.firebaseIdToken,
        name: creds.name,
        googleUid: creds.googleUid,
        avatar: creds.avatar,
      );
      state = state.copyWith(isLoading: false);
      return result;
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
      return AuthResult(success: false, error: e.message);
    } catch (_) {
      const msg = 'فشل تسجيل الدخول عبر Google. يرجى المحاولة مرة أخرى.';
      state = state.copyWith(isLoading: false, error: msg);
      return const AuthResult(success: false, error: msg);
    }
  }

  Future<bool> forgotPassword(String email) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.forgotPassword(email);
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'تعذر إرسال رمز استعادة كلمة المرور.',
      );
      return false;
    }
  }

  Future<bool> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.resetPassword(token: token, newPassword: newPassword);
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'الرمز غير صحيح أو منتهي الصلاحية.',
      );
      return false;
    }
  }

  /// Mirrors `src/app/login/partner/page.tsx`:
  /// 1. Try `POST /halan/auth/login` (Owner, Supervisor, Courier).
  /// 2. Fall back to `POST /auth/login` (Service Provider / Admin).
  /// 3. Block customer accounts from entering partner/provider portals.
  Future<UserRole?> loginPartnerOrProvider({
    required String identifier,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      try {
        final halanResult = await _repo.halanPartnerLogin(
          identifier: identifier,
          password: password,
        );
        state = state.copyWith(isLoading: false);
        return halanResult.role;
      } catch (_) {
        // Fall back to regular provider/admin login when Halan auth fails.
      }

      final result = await _repo.login(
        identifier: identifier,
        password: password,
      );

      if (result.role == UserRole.customer || result.role == UserRole.guest) {
        await _repo.logout();
        state = state.copyWith(
          isLoading: false,
          error: 'هذا الحساب مسجل كعميل، الرجاء الدخول من بوابة العملاء.',
        );
        return null;
      }

      state = state.copyWith(isLoading: false);
      return result.role ?? UserRole.provider;
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error:
            'بيانات الدخول غير صحيحة. تأكد من اسم المستخدم/البريد الإلكتروني وكلمة المرور.',
      );
      return null;
    }
  }

  Future<bool> completePhone(String phone) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.updateProfile(ProfileUpdatePayload(phone: phone.trim()));
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'تعذر حفظ رقم الهاتف، حاول مرة أخرى',
      );
      return false;
    }
  }

  Future<bool> submitProviderRequest(ProviderRequestPayload payload) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.submitProviderRequest(payload);
      state = state.copyWith(isLoading: false);
      return true;
    } on ApiException catch (e) {
      final isNotFound = e.errorCode == 'NOT_FOUND' ||
          e.statusCode == 404 ||
          e.message.contains('غير موجود') ||
          e.message.contains('غير مسجل');
      state = state.copyWith(
        isLoading: false,
        error: e.message,
        errorType: isNotFound ? 'NOT_FOUND' : 'GENERIC',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'حدث خطأ في تسجيل الطلب. يرجى المحاولة مرة أخرى.',
      );
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await _repo.logout();
    state = state.copyWith(isLoading: false);
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthActionState>(AuthController.new);
