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
import '../theme/app_motion.dart';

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
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          return AppShellScreen(navigationShell: navigationShell);
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return _AnimatedBranchContainer(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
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
        pageBuilder: (context, state) => _fadeThroughPage(
          context: context,
          state: state,
          child: const AuthScreen(),
        ),
      ),
      GoRoute(
        path: '/setup',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final isRerun = state.uri.queryParameters['rerun'] == 'true';
          return _fadeThroughPage(
            context: context,
            state: state,
            child: SetupWizardScreen(isRerun: isRerun),
          );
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

CustomTransitionPage<void> _fadeThroughPage({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  final spatial = AppMotion.spatialEnabled(context);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: spatial ? AppMotion.rootFade : AppMotion.snappy,
    reverseTransitionDuration: spatial ? AppMotion.state : AppMotion.instant,
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      return _FadeThroughTransition(
        animation: animation,
        child: pageChild,
      );
    },
  );
}

class _FadeThroughTransition extends StatefulWidget {
  const _FadeThroughTransition({
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  State<_FadeThroughTransition> createState() => _FadeThroughTransitionState();
}

class _FadeThroughTransitionState extends State<_FadeThroughTransition> {
  late CurvedAnimation _curved;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _bindAnimation();
  }

  @override
  void didUpdateWidget(covariant _FadeThroughTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curved.dispose();
      _bindAnimation();
    }
  }

  void _bindAnimation() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: AppMotion.decelerate,
      reverseCurve: AppMotion.exit,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.025),
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = FadeTransition(opacity: _curved, child: widget.child);
    if (!AppMotion.spatialEnabled(context)) {
      return fade;
    }
    return SlideTransition(position: _slide, child: fade);
  }
}

/// Keeps every inactive shell branch strictly `Offstage(offstage: true)` and
/// `TickerMode(enabled: false)` while preserving identical element tree shape
/// so branch Navigators, scroll positions, and test finders (`skipOffstage: true`)
/// remain intact across animated tab switches.
class _AnimatedBranchContainer extends StatefulWidget {
  const _AnimatedBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<_AnimatedBranchContainer> createState() =>
      _AnimatedBranchContainerState();
}

class _AnimatedBranchContainerState extends State<_AnimatedBranchContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  late final Animation<double> _fadeAnimation;
  Animation<Offset> _slideAnimation =
      const AlwaysStoppedAnimation<Offset>(Offset.zero);
  int _direction = 1;
  bool _spatial = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.state,
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.decelerate,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(_curved);
    _rebuildSlideTween();
  }

  void _rebuildSlideTween() {
    _slideAnimation = Tween<Offset>(
      begin: Offset(0.02 * _direction, 0),
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spatial = AppMotion.spatialEnabled(context);
    if (!_spatial && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      _direction = widget.currentIndex > oldWidget.currentIndex ? 1 : -1;
      _rebuildSlideTween();
      if (!_spatial) {
        _controller.value = 1.0;
      } else {
        _controller.duration = AppMotion.state;
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: <Widget>[
        for (var i = 0; i < widget.children.length; i++)
          _buildBranch(
            isActive: widget.currentIndex == i,
            child: widget.children[i],
          ),
      ],
    );
  }

  Widget _buildBranch({required bool isActive, required Widget child}) {
    return Offstage(
      offstage: !isActive,
      child: TickerMode(
        enabled: isActive,
        child: FadeTransition(
          opacity:
              isActive && _spatial ? _fadeAnimation : kAlwaysCompleteAnimation,
          child: SlideTransition(
            position: isActive && _spatial
                ? _slideAnimation
                : const AlwaysStoppedAnimation<Offset>(Offset.zero),
            child: child,
          ),
        ),
      ),
    );
  }
}
