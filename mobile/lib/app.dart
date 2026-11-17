import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/config_required_screen.dart';
import 'services/firebase/firebase_providers.dart';
import 'services/repository_providers.dart';

class SkillSwapApp extends ConsumerWidget {
  const SkillSwapApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Fire-and-forget: promotes the configured admin email once, so the
    // admin area is fully authorized without a manual Firestore edit.
    ref.watch(adminRoleBootstrapProvider);
    final bootstrap = ref.watch(firebaseBootstrapProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    if (bootstrap.failed) {
      return MaterialApp(
        title: 'SkillSwap',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        home: ConfigRequiredScreen(
          reason: bootstrap.failureReason ?? 'Unknown configuration issue.',
        ),
      );
    }

    return MaterialApp.router(
      title: 'SkillSwap',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
