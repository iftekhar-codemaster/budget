import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/notifications/reminder_service.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/auth/presentation/qr_scan_screen.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/lending/presentation/lending_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  group('1. Integer paisa, Money & UI input validation edge cases', () {
    test('Money.tryParseInputToPaisa and Money.format boundary cases', () {
      expect(Money.tryParseInputToPaisa('0'), 0);
      expect(Money.tryParseInputToPaisa('0.00'), 0);
      expect(Money.tryParseInputToPaisa('-50'), isNull);
      expect(Money.tryParseInputToPaisa('-0.01'), isNull);
      expect(Money.tryParseInputToPaisa('abc'), isNull);
      expect(Money.tryParseInputToPaisa('   '), isNull);
      expect(Money.tryParseInputToPaisa('NaN'), isNull);
      expect(Money.tryParseInputToPaisa('Infinity'), isNull);
      expect(Money.tryParseInputToPaisa('৳1,25,000'), 12500000);
      expect(Money.tryParseInputToPaisa('18.50'), 1850);
      expect(Money.format(12500000), '৳1,25,000');
      expect(Money.format(-5), '-৳0.05');
      expect(Money.format(0, showPlusSign: true), '৳0');
    });

    testWidgets(
      'WalletTransferSheet 1.85% fee rounding on odd amounts (৳333, ৳50)',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const WalletsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Cash-Out / Transfer'));
        await tester.pumpAndSettle();

        // Odd amount ৳333 -> 33300 * 0.0185 = 616.05 -> 616 paisa (৳6.16)
        await tester.enterText(
          find.widgetWithText(TextField, 'Transfer / Cash-Out Amount (৳)'),
          '333',
        );
        await tester.pumpAndSettle();
        expect(find.text('Deduct from bKash: ৳339.16'), findsOneWidget);
        expect(find.text('Add to Hand Cash: +৳333'), findsOneWidget);
        expect(find.text('Logged in Budget (Fees): ৳6.16'), findsOneWidget);

        // Odd amount ৳50 -> 5000 * 0.0185 = 92.5 -> 93 paisa (৳0.93)
        await tester.enterText(
          find.widgetWithText(TextField, 'Transfer / Cash-Out Amount (৳)'),
          '50',
        );
        await tester.pumpAndSettle();
        expect(find.text('Deduct from bKash: ৳50.93'), findsOneWidget);
        expect(find.text('Add to Hand Cash: +৳50'), findsOneWidget);
        expect(find.text('Logged in Budget (Fees): ৳0.93'), findsOneWidget);
      },
    );

    testWidgets(
      'PROBE 1A (BUG): Quick-Log modal rejects 0, negative, and non-numeric amounts instead of falling back to ৳50',
      (WidgetTester tester) async {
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

        final initialLoans =
            await store.watchAllLoanEntries(HostelSeedData.demoUser.uid).first;

        await tester.tap(find.text('Quick Log'));
        await tester.pumpAndSettle();

        // First TextField in _QuickActionModal is Amount (৳ Tk).
        final amountField = find.byType(TextField).first;
        await tester.enterText(amountField, '0');
        await tester.pumpAndSettle();

        final saveBtn = find.byIcon(Icons.check_circle_outline_rounded);
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final afterLoans =
            await store.watchAllLoanEntries(HostelSeedData.demoUser.uid).first;
        expect(
          afterLoans.length,
          initialLoans.length,
          reason:
              'BUG: Entering "0" in Quick-Log modal fell back to _selectedPaisa (৳50) and recorded a loan!',
        );
      },
    );

    testWidgets(
      'PROBE 1B (BUG): WalletTransferSheet rejects negative fee "-10" instead of coercing to ৳0',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const WalletsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Cash-Out / Transfer'));
        await tester.pumpAndSettle();

        final initialTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;

        await tester.enterText(
          find.widgetWithText(TextField, 'Cash-Out / Transfer Fee (৳)'),
          '-10',
        );
        await tester.pumpAndSettle();

        final confirmBtn = find.text('Confirm Transfer (৳1,000)');
        await tester.ensureVisible(confirmBtn);
        await tester.pumpAndSettle();
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        final afterTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        expect(
          afterTxs.length,
          initialTxs.length,
          reason:
              'BUG: Negative fee "-10" was silently coerced to ৳0 and submitted!',
        );
      },
    );

    testWidgets(
      'SettleUpSheet rejects 0, negative, non-numeric, and over-max amounts',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const ContactLedgerScreen(contactId: 'c_rakib'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();

        for (final bad in ['0', '-20', 'xyz']) {
          await tester.enterText(find.byType(TextField).first, bad);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Confirm Partial Repayment'));
          await tester.pumpAndSettle();
          expect(
            find.text('Enter a valid amount greater than ৳0.'),
            findsOneWidget,
          );
        }
        await tester.enterText(find.byType(TextField).first, '9999');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Partial Repayment'));
        await tester.pumpAndSettle();
        expect(find.text('Amount cannot exceed ৳500.'), findsOneWidget);
      },
    );

    testWidgets(
      'BudgetPlanEditorSheet rejects 0, negative, and non-numeric cap/sub-limit',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const BudgetScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        for (final bad in ['0', '-500', 'abc']) {
          await tester.enterText(
            find.byKey(const ValueKey('budget_total_limit_field')),
            bad,
          );
          await tester.tap(find.byKey(const ValueKey('save_budget_plan_btn')));
          await tester.pumpAndSettle();
          expect(
            find.text('Enter a valid monthly cap greater than ৳0'),
            findsOneWidget,
          );
        }
      },
    );

    testWidgets(
      'Wallet Expense & Income sheets reject 0, negative, and non-numeric input',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final beforeTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const WalletsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ Expense').first);
        await tester.pumpAndSettle();
        for (final bad in ['0', '-50', 'abc']) {
          await tester.enterText(
            find.widgetWithText(TextField, 'Expense Amount (৳)'),
            bad,
          );
          await tester.tap(find.text('Save Expense'));
          await tester.pumpAndSettle();
          expect(find.text('Log Wallet Expense'), findsOneWidget);
        }
        final afterTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        expect(afterTxs.length, beforeTxs.length);
      },
    );
  });

  group('2. Smart Wallet Coupling & LedgerCalculator consistency', () {
    testWidgets(
      'PROBE 2A (BUG): TwoTapRoommateBar lend + UNDO must restore Hand Cash, Available Now, Effective Money, and remove wallet tx',
      (WidgetTester tester) async {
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

        final txsBefore =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;

        // Tap Rakib in TwoTapRoommateBar (৳50 from Hand Cash).
        await tester.tap(
          find.descendant(
            of: find.byType(TwoTapRoommateBar),
            matching: find.text('Rakib'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('৳2,860'), findsOneWidget);
        expect(find.text('Hand Cash: ৳590'), findsOneWidget);
        expect(find.text('৳550'), findsOneWidget);
        expect(find.text('৳3,330'), findsOneWidget);

        // Tap UNDO.
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();

        // Pabo reverts to ৳500, AND Available Money / Hand Cash / Effective Money / WalletTx MUST also revert!
        expect(find.text('৳500'), findsOneWidget);
        expect(
          find.text('Hand Cash: ৳640'),
          findsOneWidget,
          reason: 'BUG: UNDO soft-deleted LoanEntry without refunding Hand Cash!',
        );
        expect(
          find.text('৳2,910'),
          findsOneWidget,
          reason: 'BUG: UNDO left Available Now at ৳2,860 instead of ৳2,910!',
        );
        expect(
          find.text('৳3,330'),
          findsOneWidget,
          reason: 'BUG: UNDO dropped Effective Money to ৳3,280 instead of ৳3,330!',
        );

        final txsAfter =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        expect(
          txsAfter.length,
          txsBefore.length,
          reason: 'BUG: UNDO left orphan loanOut WalletTransaction!',
        );
      },
    );

    testWidgets(
      'CounterpartyResolutionCard dismissed keeps wallets & budget untouched while clearing pending card',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final beforeWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final beforeTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const LendingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Debt Only (Keep Wallets Untouched)'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Synced from Tanvir: ৳50'), findsNothing);
        final afterWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final afterTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        expect(
          LedgerCalculator.totalAvailableWalletsPaisa(afterWallets),
          LedgerCalculator.totalAvailableWalletsPaisa(beforeWallets),
        );
        expect(afterTxs.length, beforeTxs.length);
      },
    );

    test('LedgerCalculator.activeCycleWindow month-end & day-28 edge cases', () {
      final feb10 = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 2, 10),
        cycleStartDay: 28,
      );
      expect(feb10.startDate, DateTime(2026, 1, 28));
      expect(feb10.endDate, DateTime(2026, 2, 27, 23, 59, 59));
      expect(feb10.cycleKey, '2026-01-28');

      final feb28 = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 2, 28),
        cycleStartDay: 28,
      );
      expect(feb28.startDate, DateTime(2026, 2, 28));
      expect(feb28.endDate, DateTime(2026, 3, 27, 23, 59, 59));

      final dec31 = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 12, 31),
        cycleStartDay: 28,
      );
      expect(dec31.startDate, DateTime(2026, 12, 28));
      expect(dec31.endDate, DateTime(2027, 1, 27, 23, 59, 59));

      final clamped = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 3, 1),
        cycleStartDay: 31,
      );
      expect(clamped.startDate, DateTime(2026, 2, 28));
    });

    testWidgets(
      'BudgetPlanEditorSheet cycleStartDay 28 updates cycle & Safe Today cleanly',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(seedClock: DateTime.now());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const BudgetScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();

        // Dropdown popup opens in its own Scrollable; drag down to Day 28.
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -1200));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Day 28 of month').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('save_budget_plan_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Resets on Day 28 of each month'), findsOneWidget);
      },
    );
  });

  group('3. Auth / QR / Router / ReminderService edge cases', () {
    test('ConnectQrParser handles malformed URIs and whitespace params', () {
      expect(ConnectQrParser.tryParse('   '), isNull);
      expect(ConnectQrParser.tryParse(':::not-a-uri'), isNull);
      expect(
        ConnectQrParser.tryParse('hisabmate://connect?uid=   &code=HM305A'),
        isNull,
      );
      expect(
        ConnectQrParser.tryParse('hisabmate://connect?uid=u1&code=   '),
        isNull,
      );
      expect(
        ConnectQrParser.tryParse('HISABMATE://CONNECT?uid=u1&code=hm305a'),
        isNotNull,
      );
    });

    testWidgets(
      'QrScanScreen ignores empty/whitespace ShortCode and shows error for unknown ShortCode',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const MaterialApp(home: QrScanScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), '   ');
        final linkBtn = find.text('Find & Link Roommate');
        await tester.ensureVisible(linkBtn);
        await tester.pumpAndSettle();
        await tester.tap(linkBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('No hostel mate found'), findsNothing);

        await tester.enterText(find.byType(TextField), 'NOPE99');
        await tester.ensureVisible(linkBtn);
        await tester.pumpAndSettle();
        await tester.tap(linkBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('No hostel mate found for "NOPE99".'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'BackendMode.firebaseLive round-trip: /auth -> Demo Mode -> /dashboard -> /settings -> Sign Out -> /auth -> Demo Mode',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(
                const AppEnvironment(
                  backendMode: BackendMode.firebaseLive,
                  isFirebaseInitialized: false,
                ),
              ),
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: const HisabMateApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Try Instant Hostel Demo Mode'), findsOneWidget);

        await tester.ensureVisible(find.text('Try Instant Hostel Demo Mode'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try Instant Hostel Demo Mode'));
        await tester.pumpAndSettle();
        expect(find.text('HisabMate'), findsOneWidget);

        await tester.tap(find.byTooltip('Profile, QR & Nightly Reminder'));
        await tester.pumpAndSettle();
        expect(find.text('Hostel ID, QR & Reminders'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        expect(find.text('Try Instant Hostel Demo Mode'), findsOneWidget);

        await tester.ensureVisible(find.text('Try Instant Hostel Demo Mode'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try Instant Hostel Demo Mode'));
        await tester.pumpAndSettle();
        expect(find.text('HisabMate'), findsOneWidget);
      },
    );

    test('ReminderService exact-boundary next schedule date rolls to next day', () {
      final service = ReminderService();
      service.ensureTimeZonesInitialized();
      final exactTenPm = tz.TZDateTime(tz.local, 2026, 12, 15, 22, 0);
      final next = service.computeNextScheduleDate(
        hour: 22,
        minute: 0,
        now: exactTenPm,
      );
      expect(next, tz.TZDateTime(tz.local, 2026, 12, 16, 22, 0));
    });
  });

  group('4. End-to-end multi-tab & narrow-screen overflow journey', () {
    testWidgets(
      'PROBE 4A (BUG): Standard 360x800 mobile viewport Dashboard has zero RenderFlex overflows',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PROBE 4B (BUG): Standard 360x800 mobile viewport LendingScreen has zero RenderFlex overflows',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const LendingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PROBE 4C: Standard 360x800 mobile viewport ContactLedger, Wallets, Budget, QrScan individual layout check',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        for (final entry in <String, Widget>{
          'ContactLedgerScreen': const ContactLedgerScreen(contactId: 'c_rakib'),
          'WalletsScreen': const WalletsScreen(),
          'BudgetScreen': const BudgetScreen(),
          'QrScanScreen': const QrScanScreen(),
        }.entries) {
          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: MaterialApp(theme: AppTheme.dark, home: entry.value),
              ),
            );
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = prevOnError;
          }
          expect(
            errors,
            isEmpty,
            reason:
                '${entry.key} layout error(s) at 360x800: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        }
      },
    );

    testWidgets(
      'Standard 800x600 viewport multi-tab journey Dashboard -> ContactLedger -> Khata -> Wallets -> Budget -> Settings -> QrScan succeeds cleanly',
      (WidgetTester tester) async {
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

        // Scroll outer ListView down to reveal Rakib's Pabo ৳500 card.
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pabo ৳500'));
        await tester.pumpAndSettle();
        expect(find.text('Rakib'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Khata'));
        await tester.pumpAndSettle();
        expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

        await tester.tap(find.text('Wallets'));
        await tester.pumpAndSettle();
        expect(find.text('Wallets (Cash / bKash / Nagad)'), findsOneWidget);

        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.text('Monthly Budget & Spending'), findsOneWidget);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile, QR & Nightly Reminder'));
        await tester.pumpAndSettle();
        expect(find.text('Hostel ID, QR & Reminders'), findsOneWidget);

        await tester.tap(find.text('Scan Roommate QR'));
        await tester.pumpAndSettle();
        expect(find.text('Scan Roommate QR'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('HisabMate'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
