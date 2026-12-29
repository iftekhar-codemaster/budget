import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/features/auth/presentation/auth_screen.dart';
import 'package:hisab_mate/features/auth/presentation/profile_settings_screen.dart';
import 'package:hisab_mate/features/auth/presentation/qr_scan_screen.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/dashboard_screen.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/lending/presentation/lending_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/widgets/wallet_brand_card.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const mobileSize = Size(360, 800);
  const tabletSize = Size(840, 900);

  Future<void> runWithCapturedErrors(
    WidgetTester tester,
    Size viewportSize,
    Future<void> Function(List<FlutterErrorDetails> capturedErrors) body,
  ) async {
    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final capturedErrors = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      capturedErrors.add(details);
    };

    try {
      await body(capturedErrors);
      expect(
        capturedErrors,
        isEmpty,
        reason: capturedErrors.map((e) => e.exceptionAsString()).join('\n'),
      );
    } finally {
      FlutterError.onError = previousOnError;
    }
  }

  Widget buildHarness({
    required Widget child,
    required ThemeMode themeMode,
    required InMemoryHostelStore store,
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) {
    return ProviderScope(
      overrides: [
        inMemoryStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        builder: (context, widget) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(viewInsets: viewInsets),
            child: widget ?? const SizedBox.shrink(),
          );
        },
        home: child,
      ),
    );
  }

  Future<void> scrollIfScrollable(
    WidgetTester tester, {
    bool useLast = false,
  }) async {
    final verticalScrollables = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    if (verticalScrollables.evaluate().isNotEmpty) {
      final target =
          useLast ? verticalScrollables.last : verticalScrollables.first;
      await tester.drag(target, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.drag(target, const Offset(0, 350));
      await tester.pumpAndSettle();
    }
  }

  final screenCases = <(String, Widget Function(), List<String>, List<String>)>[
    (
      'DashboardScreen',
      () => const DashboardScreen(),
      ['HisabMate', 'Pabo (To Receive)', 'Debo (To Pay)'],
      ['Recent Hostel Activity'],
    ),
    (
      'LendingScreen',
      () => const LendingScreen(),
      ['1-on-1 Khata (Pabo / Debo)', 'Total Pabo', 'Total Debo'],
      const [],
    ),
    (
      'ContactLedgerScreen',
      () => const ContactLedgerScreen(contactId: 'c_rakib'),
      ['Rakib', 'Settle Up'],
      const [],
    ),
    (
      'WalletsScreen',
      () => const WalletsScreen(),
      [
        'Wallets (Cash / bKash / Nagad)',
        'Total Available Balance',
        'Hand Cash',
        'bKash',
        'Nagad',
      ],
      ['Recent Wallet Activity'],
    ),
    (
      'BudgetScreen',
      () => const BudgetScreen(),
      ['Monthly Budget & Spending', 'Safe Today'],
      ['Category Spending Mix'],
    ),
    (
      'AuthScreen (Intro)',
      () => const AuthScreen(initialStage: AuthFlowStage.intro),
      ['Welcome to HisabMate', 'Skip', 'Next'],
      const [],
    ),
    (
      'AuthScreen (Login)',
      () => const AuthScreen(initialStage: AuthFlowStage.login),
      ['Hi, Welcome Back 👋', 'Continue with Google'],
      ['Try Instant Hostel Demo Mode'],
    ),
    (
      'AuthScreen (Register)',
      () => const AuthScreen(initialStage: AuthFlowStage.register),
      ['Create Your Account', 'Create Account with Email'],
      ['Continue with Google'],
    ),
    (
      'ProfileSettingsScreen',
      () => const ProfileSettingsScreen(),
      ['Profile & Settings'],
      ['Edit Profile & Payment Numbers'],
    ),
    (
      'QrScanScreen',
      () => const QrScanScreen(),
      ['Scan Roommate QR', 'Find & Link Roommate'],
      const [],
    ),
  ];

  group('All Main Screens at Narrow Mobile (360x800) in Light & Dark Themes', () {
    for (final (name, builder, expectedTexts, scrolledTexts) in screenCases) {
      for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          '$name renders without overflow in ${themeMode.name} mode at 360x800',
          (WidgetTester tester) async {
            await runWithCapturedErrors(tester, mobileSize, (_) async {
              final store = InMemoryHostelStore(
                seedClock: DateTime(2026, 12, 15, 14, 0),
              );
              await tester.pumpWidget(
                buildHarness(
                  child: builder(),
                  themeMode: themeMode,
                  store: store,
                ),
              );
              await tester.pumpAndSettle();

              for (final expected in expectedTexts) {
                final finder = find.text(expected);
                expect(
                  finder,
                  findsWidgets,
                  reason: 'Expected "$expected" on $name (${themeMode.name})',
                );
              }

              for (final scrolledExpected in scrolledTexts) {
                final finder = find.text(scrolledExpected);
                await tester.scrollUntilVisible(
                  finder,
                  250,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.pumpAndSettle();
                expect(
                  finder,
                  findsWidgets,
                  reason:
                      'Expected "$scrolledExpected" after scroll on $name (${themeMode.name})',
                );
              }

              await scrollIfScrollable(tester);
            });
          },
        );
      }
    }
  });

  group('Tablet/Wide (840x900) Responsive Multi-Column & Constrained Layouts', () {
    for (final (name, builder, expectedTexts, scrolledTexts) in screenCases) {
      for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          '$name renders cleanly at 840x900 in ${themeMode.name} mode',
          (WidgetTester tester) async {
            await runWithCapturedErrors(tester, tabletSize, (_) async {
              final store = InMemoryHostelStore(
                seedClock: DateTime(2026, 12, 15, 14, 0),
              );
              await tester.pumpWidget(
                buildHarness(
                  child: builder(),
                  themeMode: themeMode,
                  store: store,
                ),
              );
              await tester.pumpAndSettle();

              for (final expected in expectedTexts) {
                expect(find.text(expected), findsWidgets);
              }

              for (final scrolledExpected in scrolledTexts) {
                final finder = find.text(scrolledExpected);
                await tester.scrollUntilVisible(
                  finder,
                  250,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.pumpAndSettle();
                expect(finder, findsWidgets);
              }

              await scrollIfScrollable(tester);
            });
          },
        );
      }
    }

    testWidgets(
      'WalletsScreen stacks cards on 360x800 and lays out 2-column grid on 840x900',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await runWithCapturedErrors(tester, mobileSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const WalletsScreen(),
              themeMode: ThemeMode.light,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          final cashPos = tester.getTopLeft(
            find.descendant(
              of: find.byType(WalletBrandCard),
              matching: find.text('Hand Cash'),
            ),
          );
          final bkashPos = tester.getTopLeft(
            find.descendant(
              of: find.byType(WalletBrandCard),
              matching: find.text('bKash'),
            ),
          );
          expect(bkashPos.dy, greaterThan(cashPos.dy + 40));
        });

        await runWithCapturedErrors(tester, tabletSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const WalletsScreen(),
              themeMode: ThemeMode.dark,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          final cashPos = tester.getTopLeft(
            find.descendant(
              of: find.byType(WalletBrandCard),
              matching: find.text('Hand Cash'),
            ),
          );
          final bkashPos = tester.getTopLeft(
            find.descendant(
              of: find.byType(WalletBrandCard),
              matching: find.text('bKash'),
            ),
          );
          expect((cashPos.dy - bkashPos.dy).abs(), lessThan(20));
          expect(bkashPos.dx, greaterThan(cashPos.dx + 150));
        });
      },
    );

    testWidgets(
      'BudgetScreen places SafeToSpendGauge & CategoryDonutCard side-by-side on 840x900',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await runWithCapturedErrors(tester, mobileSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const BudgetScreen(),
              themeMode: ThemeMode.dark,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          final safePos = tester.getTopLeft(find.text('Safe Today'));
          final mixPos = tester.getTopLeft(find.text('Category Spending Mix'));
          expect(mixPos.dy, greaterThan(safePos.dy + 40));
        });

        await runWithCapturedErrors(tester, tabletSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const BudgetScreen(),
              themeMode: ThemeMode.light,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          final safePos = tester.getTopLeft(find.text('Safe Today'));
          final mixPos = tester.getTopLeft(find.text('Category Spending Mix'));
          expect((safePos.dy - mixPos.dy).abs(), lessThan(80));
          expect(mixPos.dx, greaterThan(safePos.dx + 150));
        });
      },
    );

    testWidgets(
      'DashboardScreen places Active Roommate Balances & Recent Activity side-by-side on 840x900',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await runWithCapturedErrors(tester, mobileSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const DashboardScreen(),
              themeMode: ThemeMode.light,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('Active Roommate Balances'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final balancesStartX = tester
              .getTopLeft(find.text('Active Roommate Balances'))
              .dx;
          await tester.scrollUntilVisible(
            find.text('Recent Hostel Activity'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final activityPos = tester.getTopLeft(
            find.text('Recent Hostel Activity'),
          );
          // Single-column stacked layout aligns left edges horizontally
          expect((activityPos.dx - balancesStartX).abs(), lessThan(20));
        });

        await runWithCapturedErrors(tester, tabletSize, (_) async {
          await tester.pumpWidget(
            buildHarness(
              child: const DashboardScreen(),
              themeMode: ThemeMode.dark,
              store: store,
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('Active Roommate Balances'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final balancesPos = tester.getTopLeft(
            find.text('Active Roommate Balances'),
          );
          final activityPos = tester.getTopLeft(
            find.text('Recent Hostel Activity'),
          );
          expect((balancesPos.dy - activityPos.dy).abs(), lessThan(20));
          expect(activityPos.dx, greaterThan(balancesPos.dx + 150));
        });
      },
    );
  });

  group('AppShellScreen Navigation & Interactive Modals with Keyboard Insets', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'AppShellScreen tabs & Quick Log modal render without overflow (${themeMode.name}, 360x800 + viewInsets)',
        (WidgetTester tester) async {
          await runWithCapturedErrors(tester, mobileSize, (_) async {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: mobileSize,
                    viewInsets: EdgeInsets.only(bottom: 280),
                  ),
                  child: const HisabMateApp(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            if (themeMode == ThemeMode.light) {
              await tester.tap(find.byTooltip('Toggle Theme'));
              await tester.pumpAndSettle();
            }

            // Switch across all 5 icon-only shell tabs using Tooltip
            const tabAssertions = <String, String>{
              'Khata': '1-on-1 Khata (Pabo / Debo)',
              'Wallets': 'Wallets (Cash / bKash / Nagad)',
              'Budget': 'Monthly Budget & Spending',
              'Profile': 'Profile & Settings',
            };
            for (final entry in tabAssertions.entries) {
              await tester.tap(find.byTooltip(entry.key));
              await tester.pumpAndSettle();
              expect(find.text(entry.value), findsOneWidget);
            }
            await tester.tap(find.byTooltip('Home'));
            await tester.pumpAndSettle();
            expect(find.text('HisabMate'), findsOneWidget);

            // Open Quick Log modal via Dashboard notched Quick Log button
            await tester.tap(find.text('Quick Log'));
            await tester.pumpAndSettle();

            expect(find.text('Amount (৳ Tk)'), findsOneWidget);
            expect(find.text('1-on-1 Loan'), findsOneWidget);
            expect(find.text('My Expense'), findsOneWidget);
            expect(find.text('Repayment'), findsOneWidget);

            // Switch through all 3 modes with keyboard viewInsets active
            await tester.tap(find.text('My Expense'));
            await tester.pumpAndSettle();
            expect(find.text('Category'), findsOneWidget);

            await tester.tap(find.text('Repayment'));
            await tester.pumpAndSettle();
            expect(find.text('I Paid Back'), findsOneWidget);

            await tester.tap(find.text('1-on-1 Loan'));
            await tester.pumpAndSettle();
            expect(find.text('I Lent (Pabo)'), findsOneWidget);
          });
        },
      );

      testWidgets(
        'WalletTransferSheet renders without overflow (${themeMode.name}, 360x800 + viewInsets)',
        (WidgetTester tester) async {
          await runWithCapturedErrors(tester, mobileSize, (_) async {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              buildHarness(
                child: const WalletsScreen(),
                themeMode: themeMode,
                store: store,
                viewInsets: const EdgeInsets.only(bottom: 280),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byTooltip('Cash-Out / Transfer'));
            await tester.pumpAndSettle();

            expect(find.text('Cash-Out & Wallet Transfer'), findsOneWidget);
            expect(
              find.text('Transfer / Cash-Out Amount (৳)'),
              findsOneWidget,
            );
            expect(find.text('৳0 Fee (Free / Send Money)'), findsOneWidget);

            await scrollIfScrollable(tester, useLast: true);
          });
        },
      );

      testWidgets(
        'BudgetPlanEditorSheet renders without overflow (${themeMode.name}, 360x800 + viewInsets)',
        (WidgetTester tester) async {
          await runWithCapturedErrors(tester, mobileSize, (_) async {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              buildHarness(
                child: const BudgetScreen(),
                themeMode: themeMode,
                store: store,
                viewInsets: const EdgeInsets.only(bottom: 280),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byTooltip('Edit Budget Plan'));
            await tester.pumpAndSettle();

            expect(find.text('Edit Budget & Cycle'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('budget_total_limit_field')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('save_budget_plan_btn')),
              findsOneWidget,
            );

            await scrollIfScrollable(tester, useLast: true);
          });
        },
      );
    }
  });
}
