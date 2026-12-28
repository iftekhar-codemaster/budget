import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/app_user.dart';
import '../../features/about/presentation/about_screen.dart';
import '../../features/about/presentation/legal_document_screen.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/profile_settings_screen.dart';
import '../../features/auth/presentation/qr_scan_screen.dart';
import '../../features/budget/presentation/budget_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/lending/presentation/contact_ledger_screen.dart';
import '../../features/lending/presentation/lending_screen.dart';
import '../../features/onboarding/presentation/setup_wizard_screen.dart';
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

      final location = state.matchedLocation;
      final isPublicInfoRoute =
          location == '/about' || location.startsWith('/legal/');
      if (isPublicInfoRoute) {
        return null;
      }

      final isAuthRoute = location == '/auth';
      final isSetupRoute = location == '/setup';
      final isSetupRerun = state.uri.queryParameters['rerun'] == 'true';
      final isLiveSession = env.isLiveMode && !demoOverride;

      if (isLiveSession && user == null) {
        return isAuthRoute ? null : '/auth';
      }

      if (isLiveSession && user != null && !user.onboardingCompleted) {
        return isSetupRoute ? null : '/setup';
      }

      if (isAuthRoute && (user != null || demoOverride)) {
        return '/dashboard';
      }

      if (isSetupRoute && !isSetupRerun) {
        if (!isLiveSession || (user != null && user.onboardingCompleted)) {
          return '/dashboard';
        }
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
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileSettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'scan-qr',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => const QrScanScreen(),
                  ),
                ],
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
        path: '/setup',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final isRerun = state.uri.queryParameters['rerun'] == 'true';
          return SetupWizardScreen(isRerun: isRerun);
        },
      ),
      GoRoute(
        path: '/about',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: '/legal/:docType',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final docType = state.pathParameters['docType'] ?? 'terms';
          return LegalDocumentScreen(documentType: docType);
        },
      ),
      GoRoute(
        path: '/settings',
        redirect: (_, _) => '/profile',
      ),
      GoRoute(
        path: '/settings/scan-qr',
        redirect: (_, _) => '/profile/scan-qr',
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
