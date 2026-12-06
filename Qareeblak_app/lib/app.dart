import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/auth/auth_session_provider.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/observability/error_reporter.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/app_toast.dart';
import 'core/widgets/offline_banner.dart';

class QareeblakApp extends ConsumerWidget {
  const QareeblakApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);

    ref.read(pushNotificationServiceProvider.notifier).attachRouter(router);
    ref.listen<AuthSessionState>(authSessionProvider, (prev, next) {
      if (prev?.isAuthenticated != next.isAuthenticated ||
          prev?.isGuest != next.isGuest ||
          prev?.role != next.role) {
        unawaited(
          ref.read(errorReporterProvider).setSessionContext(
                isAuthenticated: next.isAuthenticated,
                isGuest: next.isGuest,
                role: next.role.name,
              ),
        );
      }
      if (next.isAuthenticated &&
          !next.isGuest &&
          !(prev?.isAuthenticated == true && prev?.userId == next.userId)) {
        unawaited(
          ref
              .read(pushNotificationServiceProvider.notifier)
              .syncCurrentTokenWithBackend(),
        );
      }
    });

    return MaterialApp.router(
      title: 'قريبلك',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      scaffoldMessengerKey: AppToast.messengerKey,
      routerConfig: router,
      builder: (context, child) {
        return Column(
          children: [
            const OfflineBanner(),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        );
      },
    );
  }
}
