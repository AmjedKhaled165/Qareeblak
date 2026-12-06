import 'package:firebase_core/firebase_core.dart';

/// Whether Firebase has been initialized in the current isolate.
bool get isFirebaseInitialized => Firebase.apps.isNotEmpty;

/// Safely initializes Firebase using the platform's native configuration
/// (`google-services.json` on Android, `GoogleService-Info.plist` on iOS).
///
/// Returns `true` when Firebase is ready; returns `false` without throwing in
/// widget tests or environments without native Firebase configuration.
Future<bool> initializeFirebaseSafely() async {
  try {
    if (Firebase.apps.isNotEmpty) return true;
    await Firebase.initializeApp();
    return Firebase.apps.isNotEmpty;
  } catch (_) {
    return false;
  }
}
