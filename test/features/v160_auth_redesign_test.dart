import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/repositories/auth_repository.dart';
import 'package:hisab_mate/features/auth/presentation/auth_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AccountNotLinkedAuthRepo implements AuthRepository {
  @override
  AppUser? get currentUserSync => null;

  @override
  Stream<AppUser?> watchCurrentUser() => const Stream<AppUser?>.empty();

  @override
  Future<AppUser> signInWithGoogle() async {
    throw Exception('account_not_linked');
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return HostelSeedData.demoUser;
  }

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) async {
    return HostelSeedData.demoUser;
  }

  @override
  Future<void> updateProfile(AppUser updatedUser) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('HisabMate v1.6.0 FinFlex-inspired AuthScreen', () {
    testWidgets(
      'fresh user walks 3-step info pages (Next -> Next -> Sign Up) and persists intro seen',
      (tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AuthScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Slide 1
        expect(find.text('Welcome to HisabMate'), findsOneWidget);
        expect(find.text('Next'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('auth_intro_dots')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey<String>('auth_intro_next_btn')));
        await tester.pumpAndSettle();

        // Slide 2
        expect(find.text('Every Wallet, Smartly Coupled'), findsOneWidget);
        expect(find.text('Next'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey<String>('auth_intro_next_btn')));
        await tester.pumpAndSettle();

        // Slide 3
        expect(find.text('Stay On Pace Every Single Day'), findsOneWidget);
        expect(find.text('Sign Up'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey<String>('auth_intro_next_btn')));
        await tester.pumpAndSettle();

        // Lands on Register screen and persists flag
        expect(find.text('Create Your Account'), findsOneWidget);
        expect(find.text('Create Account with Email'), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(AuthIntroNotifier.introSeenPrefsKey), isTrue);
      },
    );

    testWidgets(
      'Skip pill and Sign in link jump straight from Slide 1 to Login and persist flag',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(InMemoryHostelStore()),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AuthScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey<String>('auth_intro_skip_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
        expect(find.text('Sign in with Email'), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(AuthIntroNotifier.introSeenPrefsKey), isTrue);

        // Replay tour and verify Sign in link returns to Login
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('auth_replay_tour_btn')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('auth_replay_tour_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Welcome to HisabMate'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('auth_intro_signin_btn')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('auth_intro_signin_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
      },
    );

    test('AuthIntroNotifier detects legacy returning users and remembers email', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeModeNotifier.prefsKey: 'dark',
      });
      final prefs = await SharedPreferences.getInstance();
      final legacy = AuthIntroNotifier.readFromPrefs(prefs);
      expect(legacy.hasSeenIntro, isTrue);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final freshPrefs = await SharedPreferences.getInstance();
      final fresh = AuthIntroNotifier.readFromPrefs(freshPrefs);
      expect(fresh.hasSeenIntro, isFalse);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(authIntroProvider.notifier).recordSuccessfulAuth(
            email: 'mate@hostel.edu.bd',
            rememberMe: true,
          );
      expect(
        freshPrefs.getBool(AuthIntroNotifier.introSeenPrefsKey),
        isTrue,
      );
      expect(
        freshPrefs.getString(AuthIntroNotifier.rememberedEmailPrefsKey),
        'mate@hostel.edu.bd',
      );
    });

    testWidgets(
      'returning user opens directly on Login with remembered email pre-filled',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AuthIntroNotifier.introSeenPrefsKey: true,
          AuthIntroNotifier.rememberedEmailPrefsKey: 'iftekhar@hostel.edu.bd',
        });
        final prefs = await SharedPreferences.getInstance();
        final seeded = AuthIntroNotifier.readFromPrefs(prefs);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initialAuthIntroStateProvider.overrideWithValue(seeded),
              inMemoryStoreProvider.overrideWithValue(InMemoryHostelStore()),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AuthScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Skip'), findsNothing);
        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
        expect(find.text('iftekhar@hostel.edu.bd'), findsOneWidget);
      },
    );

    testWidgets(
      'Register optional Phone & bKash drawer toggles cleanly and account_not_linked guides user on Login',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initialAuthIntroStateProvider.overrideWithValue(
                const AuthIntroState(hasSeenIntro: true),
              ),
              authRepositoryProvider.overrideWithValue(
                _AccountNotLinkedAuthRepo(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AuthScreen(initialStage: AuthFlowStage.register),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Optional fields start collapsed
        expect(find.text('BD Phone (Optional)'), findsNothing);
        expect(find.text('bKash Receipt Number (Optional)'), findsNothing);

        final toggle = find.byKey(
          const ValueKey<String>('auth_toggle_optional_numbers_btn'),
        );
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(find.text('BD Phone (Optional)'), findsOneWidget);
        expect(find.text('bKash Receipt Number (Optional)'), findsOneWidget);

        // Trigger account_not_linked via Google Sign-In -> switches to Login with friendly message
        final googleBtn = find.text('Continue with Google');
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
        expect(
          find.text(
            'This email already has an Email & Password account. Sign in with your password below.',
          ),
          findsOneWidget,
        );
      },
    );

    for (final stage in AuthFlowStage.values) {
      for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'zero RenderFlex overflow at 320x640 + keyboard viewInsets 260 (${stage.name}, ${themeMode.name})',
          (tester) async {
            tester.view.physicalSize = const Size(320, 640);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            final errors = <FlutterErrorDetails>[];
            final prevOnError = FlutterError.onError;
            FlutterError.onError = errors.add;
            try {
              await tester.pumpWidget(
                ProviderScope(
                  overrides: [
                    inMemoryStoreProvider
                        .overrideWithValue(InMemoryHostelStore()),
                  ],
                  child: MaterialApp(
                    theme: AppTheme.light,
                    darkTheme: AppTheme.dark,
                    themeMode: themeMode,
                    home: MediaQuery(
                      data: const MediaQueryData(
                        size: Size(320, 640),
                        viewInsets: EdgeInsets.only(bottom: 260),
                      ),
                      child: AuthScreen(initialStage: stage),
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
            } finally {
              FlutterError.onError = prevOnError;
            }

            expect(
              errors,
              isEmpty,
              reason: errors.map((e) => e.exceptionAsString()).join('\n'),
            );
          },
        );
      }
    }
  });
}
