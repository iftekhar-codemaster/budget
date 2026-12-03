import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/app_user.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/profile_settings_screen.dart';
import '../../features/auth/presentation/qr_scan_screen.dart';
import '../../features/budget/presentation/budget_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/lending/presentation/contact_ledger_screen.dart';
import '../../features/lending/presentation/lending_screen.dart';
import '../../features/shell/app_shell_screen.dart';
import '../../features/wallets/presentation/wallets_screen.dart';
import '../config/app_environment.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'rootNav');

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();

  ref.listen<AsyncValue<AppUser?>>(
    currentUserProvider,
    (_, _) => refreshNotifier.trigger(),
  );
  ref.listen<AppEnvironment>(
    appEnvironmentProvider,
    (_, _) => refreshNotifier.trigger(),
  );
  ref.listen<bool>(
    demoModeOverrideProvider,
    (_, _) => refreshNotifier.trigger(),
  );

  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/dashboard',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final env = ref.read(appEnvironmentProvider);
      final demoOverride = ref.read(demoModeOverrideProvider);
      final authAsync = ref.read(currentUserProvider);

      if (authAsync is AsyncLoading<AppUser?>) {
        return null;
      }

      final user = switch (authAsync) {
        AsyncData(:final value) => value,
        _ => null,
      };

      final isAuthRoute = state.matchedLocation == '/auth';

      if (env.backendMode == BackendMode.firebaseLive &&
          !demoOverride &&
          user == null) {
        return isAuthRoute ? null : '/auth';
      }

      if (isAuthRoute && (user != null || demoOverride)) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/lending',
                builder: (context, state) => const LendingScreen(),
                routes: [
                  GoRoute(
                    path: 'contact/:contactId',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) {
                      final contactId = state.pathParameters['contactId'] ?? '';
                      return ContactLedgerScreen(contactId: contactId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wallets',
                builder: (context, state) => const WalletsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/budget',
                builder: (context, state) => const BudgetScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/auth',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProfileSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/scan-qr',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const QrScanScreen(),
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
