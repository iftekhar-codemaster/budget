import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/constants/quick_presets.dart';
import 'package:hisab_mate/core/theme/app_colors.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/core/widgets/app_toast.dart';
import 'package:hisab_mate/core/widgets/counterparty_resolution_card.dart';
import 'package:hisab_mate/core/widgets/quick_log_sheet.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('R1 Theme Tokens, Typography & Presets', () {
    test('AppColors defines R1 tokens and preserves compile-time constants', () {
      expect(AppColors.lightCanvas, const Color(0xFFF6F7FA));
      expect(AppColors.lightSurface, const Color(0xFFFFFFFF));
      expect(AppColors.obsidian, const Color(0xFF141519));
      expect(AppColors.indigoStart, const Color(0xFF7B72F7));
      expect(AppColors.indigoEnd, const Color(0xFF9087FF));
      expect(AppColors.apricot, const Color(0xFFF7C578));
      expect(AppColors.mintPositive, const Color(0xFF16A34A));
      expect(AppColors.paboGreen, const Color(0xFF22C55E));
      expect(AppColors.coralNegative, const Color(0xFFEF4444));
      expect(AppColors.deboCoral, const Color(0xFFEF4444));
      expect(AppColors.darkBackground, const Color(0xFF0D0E12));
      expect(AppColors.handCashEmerald, const Color(0xFF16A34A));
      expect(AppColors.bkashPink, const Color(0xFFE2136E));
      expect(AppColors.nagadOrange, const Color(0xFFF7941D));
      expect(AppColors.customWalletIndigo, const Color(0xFF7B72F7));
    });

    test('AppTheme propagates Plus Jakarta Sans + fallback across textTheme & explicit styles', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Plus Jakarta Sans');
        expect(
          theme.textTheme.bodyMedium?.fontFamilyFallback,
          const <String>['Inter', 'Roboto', 'sans-serif'],
        );
        expect(
          theme.textTheme.headlineLarge?.fontFamily,
          'Plus Jakarta Sans',
        );
        expect(
          theme.appBarTheme.titleTextStyle?.fontFamily,
          'Plus Jakarta Sans',
        );
        expect(
          theme.snackBarTheme.contentTextStyle?.fontFamily,
          'Plus Jakarta Sans',
        );
        expect(
          theme.chipTheme.labelStyle?.fontFamily,
          'Plus Jakarta Sans',
        );
        final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(
          cardShape.borderRadius,
          BorderRadius.circular(24),
        );
      }

      expect(AppTheme.light.scaffoldBackgroundColor, const Color(0xFFF6F7FA));
      expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF0D0E12));
    });

    test('QuickPresets includes 4 instant lend presets in paisa', () {
      expect(
        QuickPresets.instantLendPresetsPaisa,
        const <int>[2000, 4000, 5000, 10000],
      );
      expect(QuickPresets.microAmountsPaisa.length, 6);
    });
  });

  group('AppToast', () {
    testWidgets('shows obsidian floating snackbar with apricot UNDO action', (
      WidgetTester tester,
    ) async {
      var undoTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () {
                    AppToast.show(
                      context,
                      message: 'Lent ৳50 to Rakib',
                      undoLabel: 'UNDO',
                      onUndo: () => undoTapped = true,
                    );
                  },
                  child: const Text('Trigger Toast'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Toast'));
      await tester.pumpAndSettle();

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.obsidian);
      expect(snackBar.behavior, SnackBarBehavior.floating);
      expect(
        snackBar.margin,
        const EdgeInsets.fromLTRB(16, 0, 16, 16),
      );
      expect(find.text('Lent ৳50 to Rakib'), findsOneWidget);
      expect(find.text('UNDO'), findsOneWidget);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(undoTapped, isTrue);
    });
  });

  group('QuickLogSheet', () {
    testWidgets(
      'validates > 0, supports +20 bump, logs loan with Smart Wallet Coupling & UNDO',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final initialWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final initialCash = initialWallets
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa;
        final initialTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final initialBudgetSpent = initialTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => QuickLogSheet.show(context),
                      child: const Text('Open Quick Log'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Quick Log'));
        await tester.pumpAndSettle();

        // Clearing amount shows validation error and disables save
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();
        expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);
        expect(find.text('Enter valid amount'), findsOneWidget);

        // Tap +20 and +40 -> ৳60
        await tester.tap(find.text('+20'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+40'));
        await tester.pumpAndSettle();
        expect(find.text('Save ৳60'), findsOneWidget);

        // Select 'Tong tea' note chip and save
        await tester.ensureVisible(find.text('Tong tea'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tong tea'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save ৳60'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save ৳60'));
        await tester.pumpAndSettle();

        // Sheet popped and UNDO toast visible
        expect(find.text('Save ৳60'), findsNothing);
        expect(find.text('UNDO'), findsOneWidget);

        final afterWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final afterCash = afterWallets
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa;
        expect(afterCash, initialCash - Money.fromTaka(60));

        // Loan MUST NOT count toward budget
        final afterTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final afterBudgetSpent = afterTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(afterBudgetSpent, initialBudgetSpent);

        // Tap UNDO -> restores Hand Cash & removes loan
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();

        final undoneWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final undoneCash = undoneWallets
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa;
        expect(undoneCash, initialCash);
      },
    );

    testWidgets(
      'logs personal expense (countsTowardBudget == true) with non-undo AppToast',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final initialTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final initialBudgetSpent = initialTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => QuickLogSheet.show(
                        context,
                        initialMode: QuickLogMode.expense,
                      ),
                      child: const Text('Open Expense'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Expense'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Save ৳50'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save ৳50'));
        await tester.pumpAndSettle();

        expect(find.text('Logged ৳50 personal expense'), findsOneWidget);
        expect(find.text('UNDO'), findsNothing);

        final afterTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final afterBudgetSpent = afterTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(afterBudgetSpent, initialBudgetSpent + Money.fromTaka(50));
      },
    );
  });

  group('CounterpartyResolutionCard', () {
    testWidgets(
      'renders apricot prompt and applies walletApplied with AppToast',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final entries =
            await store.watchAllLoanEntries(HostelSeedData.demoUser.uid).first;
        final contacts =
            await store.watchContacts(HostelSeedData.demoUser.uid).first;
        final pending = LedgerCalculator.computeDebtSummary(
          viewerUid: HostelSeedData.demoUser.uid,
          contacts: contacts,
          allEntries: entries,
        ).pendingResolutionEntries.first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CounterpartyResolutionCard(
                    entry: pending,
                    currentUid: HostelSeedData.demoUser.uid,
                    clearFloatingNav: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Synced from Tanvir: ৳50'), findsOneWidget);
        await tester.tap(find.text('+ ৳50 to Hand Cash'));
        await tester.pumpAndSettle();

        expect(find.text('Applied ৳50 to Hand Cash'), findsOneWidget);
      },
    );
  });

  group('AppShellScreen Floating Obsidian Pill Nav', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'switches all 4 tabs, expands active white pill, shows Khata badge, and has zero overflow at 360x800 (${themeMode.name})',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;

          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                  themeModeProvider.overrideWith(
                    () => _FixedThemeModeNotifier(themeMode),
                  ),
                ],
                child: const HisabMateApp(),
              ),
            );
            await tester.pumpAndSettle();

            // No FloatingActionButton in AppShellScreen
            expect(find.byType(FloatingActionButton), findsNothing);

            // All 5 icon-only nav keys present; zero visible label strings inside nav pills
            const navLabels = <String, String>{
              'nav_home': 'Home',
              'nav_khata': 'Khata',
              'nav_wallets': 'Wallets',
              'nav_budget': 'Budget',
              'nav_profile': 'Profile',
            };
            for (final entry in navLabels.entries) {
              final navItem = find.byKey(ValueKey(entry.key));
              expect(navItem, findsOneWidget);
              expect(
                find.descendant(of: navItem, matching: find.text(entry.value)),
                findsNothing,
              );
            }

            // Pending resolution badge visible on Khata
            expect(find.byType(Badge), findsOneWidget);

            // Switch to Khata
            await tester.tap(find.byKey(const ValueKey('nav_khata')));
            await tester.pumpAndSettle();
            expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

            // Switch to Wallets
            await tester.tap(find.byTooltip('Wallets'));
            await tester.pumpAndSettle();
            expect(find.text('Wallets (Cash / bKash / Nagad)'), findsOneWidget);

            // Switch to Budget
            await tester.tap(find.byKey(const ValueKey('nav_budget')));
            await tester.pumpAndSettle();
            expect(find.text('Monthly Budget & Spending'), findsOneWidget);

            // Switch to Profile
            await tester.tap(find.byKey(const ValueKey('nav_profile')));
            await tester.pumpAndSettle();
            expect(find.text('Profile & Settings'), findsOneWidget);

            // Switch back to Home
            await tester.tap(find.byTooltip('Home'));
            await tester.pumpAndSettle();
            expect(find.text('HisabMate'), findsOneWidget);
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

    testWidgets(
      'QuickLogSheet.show opens on root navigator above AppShellScreen floating nav bar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const HisabMateApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Invoke QuickLogSheet.show using a BuildContext inside the shell branch
        final branchContext = tester.element(find.byType(ListView).first);
        final sheetFuture = QuickLogSheet.show(branchContext);
        await tester.pumpAndSettle();

        // Sheet should sit on root navigator above the bottom nav bar
        final saveBtn = find.text('Save ৳50');
        expect(saveBtn, findsOneWidget);
        expect(
          tester.getBottomRight(find.byType(QuickLogSheet)).dy,
          greaterThan(
            tester.getTopLeft(find.byKey(const ValueKey('nav_home'))).dy,
          ),
        );
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        await sheetFuture;

        expect(find.byType(QuickLogSheet), findsNothing);
        expect(find.text('UNDO'), findsOneWidget);
      },
    );
  });
}

class _FixedThemeModeNotifier extends ThemeModeNotifier {
  _FixedThemeModeNotifier(this._mode);

  final ThemeMode _mode;

  @override
  ThemeMode build() => _mode;
}
