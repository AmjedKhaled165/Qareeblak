import 'dart:async';
import 'dart:ui';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/firebase/firebase_bootstrap.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/observability/error_reporter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final firebaseReady = await initializeFirebaseSafely();
  if (firebaseReady) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  final container = ProviderContainer();
  final errorReporter = container.read(errorReporterProvider);
  await errorReporter.initialize(firebaseReady: firebaseReady);
  FlutterError.onError = errorReporter.recordFlutterError;
  PlatformDispatcher.instance.onError = errorReporter.recordPlatformError;

  unawaited(
    container
        .read(pushNotificationServiceProvider.notifier)
        .initializeSafely()
        .catchError((_) {}),
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const QareeblakApp(),
    ),
  );
}
