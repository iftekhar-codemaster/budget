import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/notifications/reminder_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_motion.dart';
import 'core/theme/app_theme.dart';
import 'data/providers/repository_providers.dart';
import 'domain/models/app_user.dart';
import 'features/shell/splash_loading_screen.dart';

class HisabMateApp extends ConsumerWidget {
  const HisabMateApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(reminderStartupSyncProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final env = ref.watch(appEnvironmentProvider);
    final demoOverride = ref.watch(demoModeOverrideProvider);
    final authAsync = ref.watch(currentUserProvider);

    final showBootstrapSplash =
        env.isLiveMode && !demoOverride && authAsync is AsyncLoading<AppUser?>;

    return MaterialApp.router(
      title: 'HisabMate',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      themeAnimationStyle: AppMotion.themeStyle(context),
      routerConfig: router,
      builder: (context, child) {
        final content = showBootstrapSplash
            ? const KeyedSubtree(
                key: ValueKey<String>('bootstrap_splash'),
                child: SplashLoadingScreen(),
              )
            : KeyedSubtree(
                key: const ValueKey<String>('app_content'),
                child: child ?? const SizedBox.shrink(),
              );

        return AnimatedSwitcher(
          duration: AppMotion.durationFor(context, AppMotion.state),
          switchInCurve: AppMotion.decelerate,
          switchOutCurve: AppMotion.exit,
          child: content,
        );
      },
    );
  }
}
