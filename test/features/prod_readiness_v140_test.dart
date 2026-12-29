import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/config/app_build_info.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/router/app_router.dart';
import 'package:hisab_mate/core/services/app_update_service.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/repositories/auth_repository.dart';
import 'package:hisab_mate/features/about/presentation/about_screen.dart';
import 'package:hisab_mate/features/about/presentation/legal_document_screen.dart';
import 'package:hisab_mate/features/auth/presentation/auth_screen.dart';
import 'package:hisab_mate/features/shell/splash_loading_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledAuthRepository implements AuthRepository {
  _ControlledAuthRepository({
    AppUser? initialUser,
    required this.userStreamController,
  }) : _user = initialUser;

  final StreamController<AppUser?> userStreamController;
  AppUser? _user;
  int deleteAccountCalls = 0;

  @override
  Stream<AppUser?> watchCurrentUser() => userStreamController.stream;

  @override
  AppUser? get currentUserSync => _user;

  @override
  Future<AppUser> signInWithGoogle() async {
    throw UnimplementedError();
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> updateProfile(AppUser updatedUser) async {
    _user = updatedUser;
    userStreamController.add(updatedUser);
  }

  @override
  Future<void> signOut() async {
    _user = null;
    userStreamController.add(null);
  }

  @override
  Future<void> deleteAccount() async {
    deleteAccountCalls++;
    _user = null;
    userStreamController.add(null);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('AppUpdateService', () {
    test('isNewerVersion compares semantic versions accurately', () {
      expect(AppUpdateService.isNewerVersion('1.4.0', '1.4.1'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.4.0', 'v1.5.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.4.0+6', 'v2.0.0-beta.1'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.4.0', '1.4.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.4.0', 'v1.4.0+99'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.4.2', '1.4.1'), isFalse);
    });

    test('checkForUpdate parses update available with APK asset URL', () async {
      final client = MockClient((request) async {
        expect(request.headers['Accept'], 'application/vnd.github+json');
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.5.0',
            'html_url':
                'https://github.com/itxiftekhar/budget/releases/tag/v1.5.0',
            'body': 'Bug fixes and speed improvements.',
            'assets': [
              {
                'name': 'SHA256SUMS.txt',
                'browser_download_url': 'https://example.test/SHA256SUMS.txt',
                'size': 120,
              },
              {
                'name': 'HisabMate-v1.5.0.apk',
                'browser_download_url':
                    'https://example.test/HisabMate-v1.5.0.apk',
                'size': 25 * 1024 * 1024,
              },
            ],
          }),
          200,
        );
      });

      final service = AppUpdateService(httpClient: client);
      final result = await service.checkForUpdate(currentVersion: '1.4.0');

      expect(result.isUpdateAvailable, isTrue);
      expect(result.currentVersion, '1.4.0');
      expect(result.latestVersion, '1.5.0');
      expect(
        result.apkDownloadUrl,
        'https://example.test/HisabMate-v1.5.0.apk',
      );
      expect(result.apkSizeBytes, 25 * 1024 * 1024);
      expect(result.releaseNotes, 'Bug fixes and speed improvements.');
    });

    test('checkForUpdate reports up-to-date when tags match', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'tag_name': 'v1.4.0',
            'html_url':
                'https://github.com/itxiftekhar/budget/releases/tag/v1.4.0',
            'assets': const <Object>[],
          }),
          200,
        );
      });

      final service = AppUpdateService(httpClient: client);
      final result = await service.checkForUpdate(currentVersion: '1.4.0');
      expect(result.isUpdateAvailable, isFalse);
      expect(result.latestVersion, '1.4.0');
    });

    test('checkForUpdate throws AppUpdateException on HTTP 500', () async {
      final client = MockClient((_) async {
        return http.Response('Server Error', 500);
      });

      final service = AppUpdateService(httpClient: client);
      expect(
        () => service.checkForUpdate(currentVersion: '1.4.0'),
        throwsA(
          isA<AppUpdateException>().having(
            (e) => e.message,
            'message',
            contains('HTTP 500'),
          ),
        ),
      );
    });
  });

  group('SplashLoadingScreen & Auth bootstrap', () {
    testWidgets(
      'shows SplashLoadingScreen while live session loads, then transitions to AuthScreen',
      (tester) async {
        final controller = StreamController<AppUser?>.broadcast();
        addTearDown(controller.close);
        final fakeAuth = _ControlledAuthRepository(
          userStreamController: controller,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(
                const AppEnvironment(
                  backendMode: BackendMode.neonLive,
                  isFirebaseInitialized: false,
                  isNeonConfigured: true,
                ),
              ),
              authRepositoryProvider.overrideWithValue(fakeAuth),
            ],
            child: const HisabMateApp(),
          ),
        );

        await tester.pump();
        expect(find.byType(SplashLoadingScreen), findsOneWidget);
        expect(find.text('HisabMate'), findsOneWidget);

        controller.add(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(SplashLoadingScreen), findsNothing);
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.text('Welcome to HisabMate'), findsOneWidget);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        // Google Sign-In is enabled in Neon Live mode in v1.5.0+.
        expect(find.text('Continue with Google'), findsOneWidget);
      },
    );

    testWidgets(
      'AuthScreen shows Continue with Google outside Neon Live mode',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(
                const AppEnvironment(
                  backendMode: BackendMode.firebaseLive,
                  isFirebaseInitialized: true,
                ),
              ),
              authRepositoryProvider.overrideWithValue(InMemoryHostelStore()),
            ],
            child: const MaterialApp(
              home: AuthScreen(initialStage: AuthFlowStage.login),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('Continue with Google'), findsOneWidget);
      },
    );
  });

  group('About, Legal & Public Routes', () {
    testWidgets(
      'renders AboutScreen with version metadata, update check result, and legal links',
      (tester) async {
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'tag_name': 'v${AppBuildInfo.version}',
              'html_url': AppBuildInfo.releasesUrl,
              'assets': const <Object>[],
            }),
            200,
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appUpdateServiceProvider.overrideWithValue(
                AppUpdateService(httpClient: mockClient),
              ),
            ],
            child: const MaterialApp(home: AboutScreen()),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('HisabMate'), findsOneWidget);
        expect(find.text(AppBuildInfo.displayVersion), findsOneWidget);

        await tester.tap(find.text('Check for Updates'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'You are on the latest version (${AppBuildInfo.version}).',
          ),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Terms & Conditions'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Terms & Conditions'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Privacy Policy'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Privacy Policy'), findsOneWidget);
      },
    );

    testWidgets(
      '/legal/terms and /legal/privacy are reachable while signed out in live mode',
      (tester) async {
        final controller = StreamController<AppUser?>.broadcast();
        addTearDown(controller.close);
        final fakeAuth = _ControlledAuthRepository(
          userStreamController: controller,
        );

        final container = ProviderContainer(
          overrides: [
            appEnvironmentProvider.overrideWithValue(
              const AppEnvironment(
                backendMode: BackendMode.neonLive,
                isFirebaseInitialized: false,
                isNeonConfigured: true,
              ),
            ),
            authRepositoryProvider.overrideWithValue(fakeAuth),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const HisabMateApp(),
          ),
        );

        controller.add(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AuthScreen), findsOneWidget);

        final router = container.read(appRouterProvider);
        router.go('/legal/terms');
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        expect(find.text('Terms & Conditions'), findsWidgets);

        router.go('/legal/privacy');
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        expect(find.text('Privacy Policy'), findsWidgets);
      },
    );

    testWidgets(
      'Delete Account & Cloud Data dialog calls deleteAccount, routes to /auth, and fits 320x640',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final liveUser = HostelSeedData.demoUser.copyWith(
          onboardingCompleted: true,
        );
        final controller = StreamController<AppUser?>.broadcast();
        addTearDown(controller.close);
        final fakeAuth = _ControlledAuthRepository(
          initialUser: liveUser,
          userStreamController: controller,
        );
        final store = InMemoryHostelStore();

        final container = ProviderContainer(
          overrides: [
            appEnvironmentProvider.overrideWithValue(
              const AppEnvironment(
                backendMode: BackendMode.neonLive,
                isFirebaseInitialized: false,
                isNeonConfigured: true,
              ),
            ),
            authRepositoryProvider.overrideWithValue(fakeAuth),
            walletRepositoryProvider.overrideWithValue(store),
            contactRepositoryProvider.overrideWithValue(store),
            loanRepositoryProvider.overrideWithValue(store),
            budgetRepositoryProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const HisabMateApp(),
          ),
        );

        controller.add(liveUser);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final router = container.read(appRouterProvider);
        router.go('/profile');
        await tester.pumpAndSettle();

        // Single SwitchListTile invariant.
        expect(find.byType(SwitchListTile), findsOneWidget);

        final deleteTile = find.text('Delete Account & Cloud Data');
        await tester.ensureVisible(deleteTile);
        await tester.tap(deleteTile);
        await tester.pumpAndSettle();

        expect(find.text('Delete Account & Cloud Data?'), findsOneWidget);
        await tester.tap(find.text('Delete Permanently'));
        await tester.pumpAndSettle();

        expect(fakeAuth.deleteAccountCalls, 1);
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
