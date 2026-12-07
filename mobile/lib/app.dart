import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/debug/frame_meter.dart';
import 'features/demo/demo_mode.dart';
import 'features/demo/demo_overlay.dart';
import 'core/notifications/notification_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

class TerapiaEsquemaApp extends ConsumerWidget {
  const TerapiaEsquemaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    ref.watch(pushTokenSyncProvider); // token FCM: só após login e aceite

    return MaterialApp.router(
      title: AppTheme.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      scaffoldMessengerKey: demoMessengerKey,
      // Contador de quadros lentos: só existe com --dart-define=MEDIR_QUADROS.
      builder: (context, child) => DemoOverlay(
        router: router,
        child: kFrameMeterEnabled
            ? FrameMeter(router: router, child: child!)
            : child!,
      ),
      debugShowCheckedModeBanner: false,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
