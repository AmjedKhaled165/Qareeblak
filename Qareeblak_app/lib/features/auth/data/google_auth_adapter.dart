import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/env_config.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/network/api_exceptions.dart';

@immutable
class GoogleAuthCredentials {
  const GoogleAuthCredentials({
    required this.email,
    required this.firebaseIdToken,
    this.name,
    this.googleUid,
    this.avatar,
  });

  final String email;
  final String firebaseIdToken;
  final String? name;
  final String? googleUid;
  final String? avatar;
}

abstract class GoogleAuthAdapter {
  Future<GoogleAuthCredentials?> signIn();
  Future<void> signOut();
}

class FirebaseGoogleAuthAdapter implements GoogleAuthAdapter {
  static Future<void>? _initFuture;

  Future<void> _ensureGoogleInitialized() async {
    _initFuture ??= GoogleSignIn.instance.initialize(
      serverClientId: EnvConfig.googleServerClientId.isNotEmpty
          ? EnvConfig.googleServerClientId
          : null,
    );
    try {
      await _initFuture;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  @override
  Future<GoogleAuthCredentials?> signIn() async {
    final ready = await initializeFirebaseSafely();
    if (!ready) {
      throw const ApiException(
        message: 'خدمة تسجيل الدخول عبر Google غير مهيأة على هذا الجهاز.',
      );
    }

    await _ensureGoogleInitialized();

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw ApiException(
        message: 'تعذر تسجيل الدخول عبر Google: ${e.description ?? e.code.name}',
      );
    }

    final googleAuth = account.authentication;
    String? accessToken;
    try {
      final authz = await account.authorizationClient
          .authorizationForScopes(const ['email', 'profile']);
      accessToken = authz?.accessToken;
    } catch (_) {}

    if (googleAuth.idToken == null && accessToken == null) {
      throw const ApiException(
        message: 'تعذر الحصول على رمز التحقق من Google.',
      );
    }

    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
      accessToken: accessToken,
    );

    final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
    final fbUser = userCred.user;
    final firebaseIdToken = await fbUser?.getIdToken(true);
    final resolvedEmail = (fbUser?.email ?? account.email).trim();

    if (firebaseIdToken == null ||
        firebaseIdToken.isEmpty ||
        resolvedEmail.isEmpty) {
      throw const ApiException(
        message: 'تعذر إتمام المصادقة عبر Firebase.',
      );
    }

    return GoogleAuthCredentials(
      email: resolvedEmail,
      firebaseIdToken: firebaseIdToken,
      name: (fbUser?.displayName ?? account.displayName)?.trim(),
      googleUid: fbUser?.uid ?? account.id,
      avatar: (fbUser?.photoURL ?? account.photoUrl)?.trim(),
    );
  }

  @override
  Future<void> signOut() async {
    try {
      if (isFirebaseInitialized) {
        await FirebaseAuth.instance.signOut();
      }
      await _ensureGoogleInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}

final googleAuthAdapterProvider = Provider<GoogleAuthAdapter>((ref) {
  return FirebaseGoogleAuthAdapter();
});
