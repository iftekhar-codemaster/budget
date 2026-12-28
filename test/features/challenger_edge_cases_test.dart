import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/loan_entry.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/auth/presentation/auth_screen.dart';
import 'package:hisab_mate/features/auth/presentation/profile_settings_screen.dart';
import 'package:hisab_mate/features/auth/presentation/qr_scan_screen.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/dashboard_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/lending/presentation/lending_screen.dart';
import 'package:hisab_mate/features/lending/presentation/widgets/counterparty_resolution_card.dart';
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

        // Scroll TwoTapRoommateBar into view and tap Rakib (৳50 from Hand Cash).
        await tester.scrollUntilVisible(
          find.byType(TwoTapRoommateBar),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final rakibChip = find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('Rakib'),
        );
        await tester.ensureVisible(rakibChip);
        await tester.pumpAndSettle();
        await tester.tap(rakibChip);
        await tester.pumpAndSettle();

        // Scroll back up to NetWorthHeroCard and verify coupled values before UNDO
        await tester.scrollUntilVisible(
          find.text('Total balance'),
          -250,
          scrollable: find.byType(Scrollable).first,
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

        final dismissBtn = find.text('Debt Only (Keep Wallets Untouched)');
        await tester.ensureVisible(dismissBtn);
        await tester.pumpAndSettle();
        await tester.tap(dismissBtn);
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
        expect(find.text('Profile & Settings'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        if (find.byType(AlertDialog).evaluate().isNotEmpty) {
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Sign Out'),
            ),
          );
          await tester.pumpAndSettle();
        }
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
        await tester.scrollUntilVisible(
          find.text('Pabo ৳500'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Pabo ৳500'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pabo ৳500'));
        await tester.pumpAndSettle();
        expect(find.text('Rakib'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Khata'));
        await tester.pumpAndSettle();
        expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

        await tester.tap(find.byTooltip('Wallets'));
        await tester.pumpAndSettle();
        expect(find.text('Wallets (Cash / bKash / Nagad)'), findsOneWidget);

        await tester.tap(find.byTooltip('Budget'));
        await tester.pumpAndSettle();
        expect(find.text('Monthly Budget & Spending'), findsOneWidget);

        await tester.tap(find.byTooltip('Home'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Profile, QR & Nightly Reminder'));
        await tester.pumpAndSettle();
        expect(find.text('Profile & Settings'), findsOneWidget);

        await tester.tap(find.text('Scan Roommate QR'));
        await tester.pumpAndSettle();
        expect(find.text('Scan Roommate QR'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Home'));
        await tester.pumpAndSettle();
        expect(find.text('HisabMate'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('5. ReminderService concurrency & race-condition probes', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');

    testWidgets(
      'deduplicates concurrent ensureInitialized calls and honors generation guards on sign-out and toggle-off',
      (WidgetTester tester) async {
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        var initCompleter = Completer<bool>();
        final methodCalls = <String>[];

        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (MethodCall call) async {
            methodCalls.add(call.method);
            switch (call.method) {
              case 'initialize':
                return initCompleter.future;
              case 'requestNotificationsPermission':
                return true;
              case 'cancel':
              case 'zonedSchedule':
                return null;
              default:
                return null;
            }
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
        });

        // 5A: Concurrent syncWithUser calls before ensureInitialized completes
        final service1 = ReminderService();
        final f1 = service1.syncWithUser(HostelSeedData.demoUser);
        final f2 = service1.syncWithUser(
          HostelSeedData.demoUser.copyWith(nightlyReminderHour: 23),
        );
        expect(
          methodCalls.where((m) => m == 'initialize').length,
          1,
          reason: 'Concurrent ensureInitialized must coalesce via _initInFlight',
        );

        initCompleter.complete(true);
        await Future.wait([f1, f2]);
        expect(
          methodCalls.where((m) => m == 'zonedSchedule').length,
          1,
          reason: 'Stale first sync must abort when superseded by 23:00 sync',
        );
        expect(service1.lastSyncedHour, 23);

        // 5B: Sign-out while syncWithUser is awaiting ensureInitialized
        methodCalls.clear();
        initCompleter = Completer<bool>();
        final service2 = ReminderService();
        final pendingLoginSync = service2.syncWithUser(HostelSeedData.demoUser);
        service2.clearSyncedSession();
        await service2.cancelNightlyReminder();
        initCompleter.complete(true);
        await pendingLoginSync;

        expect(
          methodCalls.where((m) => m == 'zonedSchedule'),
          isEmpty,
          reason: 'Sign-out during init must prevent stale zonedSchedule',
        );
        expect(service2.lastSyncedUid, isNull);
        expect(service2.lastSyncedEnabled, isFalse);

        // 5C: Toggle reminder OFF while syncWithUser(ON) is awaiting init
        methodCalls.clear();
        initCompleter = Completer<bool>();
        final service3 = ReminderService();
        final pendingEnable = service3.syncWithUser(HostelSeedData.demoUser);
        await service3.syncWithUser(
          HostelSeedData.demoUser.copyWith(nightlyReminderEnabled: false),
        );
        initCompleter.complete(true);
        await pendingEnable;

        expect(
          methodCalls.where((m) => m == 'zonedSchedule'),
          isEmpty,
          reason: 'Toggling OFF during init must prevent stale zonedSchedule',
        );
        expect(service3.lastSyncedEnabled, isFalse);

        // 5D: Switching users (uid A -> uid B) with identical schedule re-syncs
        methodCalls.clear();
        final service4 = ReminderService();
        const userA = AppUser(
          uid: 'uid_alpha',
          displayName: 'Alpha',
          shortCode: 'HM111A',
          nightlyReminderEnabled: true,
          nightlyReminderHour: 22,
          nightlyReminderMinute: 0,
        );
        const userB = AppUser(
          uid: 'uid_beta',
          displayName: 'Beta',
          shortCode: 'HM222B',
          nightlyReminderEnabled: true,
          nightlyReminderHour: 22,
          nightlyReminderMinute: 0,
        );
        await service4.syncWithUser(userA);
        await service4.syncWithUser(userB);
        expect(service4.syncInvocationCount, 2);
        expect(service4.lastSyncedUid, 'uid_beta');
        expect(methodCalls.where((m) => m == 'zonedSchedule').length, 2);
      },
    );
  });

  group('6. Quick Log modal functional & 320x640 keyboard-inset probes', () {
    testWidgets(
      'Quick Log logs Loan, Personal Expense, and Repayment with accurate Smart Wallet Coupling',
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

        // 1. Log 1-on-1 Loan via Quick Log (default ৳50 + '+20' bump -> ৳70, note chip 'Tong tea')
        await tester.tap(find.text('Quick Log'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+20'));
        await tester.pumpAndSettle();
        expect(find.text('Save ৳70'), findsOneWidget);

        await tester.ensureVisible(find.text('Tong tea'));
        await tester.tap(find.text('Tong tea'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Save ৳70'));
        await tester.tap(find.text('Save ৳70'));
        await tester.pumpAndSettle();

        final afterLoanWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final afterLoanCash = afterLoanWallets
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa;
        expect(afterLoanCash, initialCash - 7000);

        final afterLoanTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final afterLoanBudgetSpent = afterLoanTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(
          afterLoanBudgetSpent,
          initialBudgetSpent,
          reason: 'Loan logged via Quick Log must NOT increase budget spent',
        );

        // 2. Log My Expense via Quick Log (৳40 -> increases budget spent by 4000)
        await tester.tap(find.text('Quick Log'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My Expense'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '40');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save ৳40'));
        await tester.tap(find.text('Save ৳40'));
        await tester.pumpAndSettle();

        final afterExpTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final afterExpBudgetSpent = afterExpTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(afterExpBudgetSpent, initialBudgetSpent + 4000);

        // 3. Log Repayment ('Friend Paid Me' ৳100 -> cash increases, budget unchanged)
        await tester.tap(find.text('Quick Log'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Repayment'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Friend Paid Me'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '100');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save ৳100'));
        await tester.tap(find.text('Save ৳100'));
        await tester.pumpAndSettle();

        final finalWallets =
            await store.watchWallets(HostelSeedData.demoUser.uid).first;
        final finalCash = finalWallets
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa;
        expect(finalCash, initialCash - 7000 - 4000 + 10000);

        final finalTxs =
            await store.watchTransactions(HostelSeedData.demoUser.uid).first;
        final finalBudgetSpent = finalTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(finalBudgetSpent, afterExpBudgetSpent);
      },
    );

    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'Quick Log renders with zero overflow at ultra-narrow 320x640 + keyboard viewInsets (${themeMode.name})',
        (WidgetTester tester) async {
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
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 640),
                    viewInsets: EdgeInsets.only(bottom: 260),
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

            await tester.tap(find.text('Quick Log'));
            await tester.pumpAndSettle();
            for (final modeLabel in ['My Expense', 'Repayment', '1-on-1 Loan']) {
              await tester.tap(find.text(modeLabel));
              await tester.pumpAndSettle();
            }
          } finally {
            FlutterError.onError = prevOnError;
          }

          expect(
            errors,
            isEmpty,
            reason:
                'Quick Log 320x640 (${themeMode.name}) errors: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        },
      );
    }
  });

  group('7. Extreme strings, large BDT amounts (৳99,99,999.50) & narrow-screen probes', () {
    Future<InMemoryHostelStore> buildExtremeStore() async {
      final now = DateTime(2026, 12, 15, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      await store.updateProfile(
        HostelSeedData.demoUser.copyWith(
          displayName: 'Md. Shafiqul Islam Chowdhury (Room 402)',
        ),
      );
      await store.createCustomWallet(
        uid: HostelSeedData.demoUser.uid,
        name: 'Dutch-Bangla Rocket Student Savings',
        accountNumber: '0179988776655',
        initialBalancePaisa: 999999950,
      );
      final longContact = await store.addOfflineContact(
        uid: HostelSeedData.demoUser.uid,
        displayName: 'Md. Shafiqul Islam Chowdhury (Room 402)',
        phone: '01711223344',
        roleTag: 'Senior Roommate North Block',
        isPinned: true,
      );
      await store.recordLoan(
        currentUid: HostelSeedData.demoUser.uid,
        contact: longContact,
        currentUserIsLender: true,
        amountPaisa: 999999950,
        walletId: 'wallet_bkash',
        note: 'Full semester mess + hostel emergency advance payment',
      );
      await store.logExpense(
        uid: HostelSeedData.demoUser.uid,
        walletId: 'wallet_bkash',
        amountPaisa: 999999950,
        categoryId: 'tong_snacks',
        note: 'Massive hostel feast & semester catering bill',
      );
      await store.saveBudgetPlan(
        uid: HostelSeedData.demoUser.uid,
        plan: BudgetPlan(
          cycleKey: '2026-12-01',
          totalLimitPaisa: 500000,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 31, 23, 59, 59),
          categoryLimitsPaisa: const {'tong_snacks': 50000},
        ),
      );
      return store;
    }

    testWidgets(
      'CounterpartyResolutionCard at 405px (just above compact threshold) with long wallet name & ৳99,99,999.50',
      (WidgetTester tester) async {
        final store = await buildExtremeStore();
        final entry = LoanEntry(
          id: 'extreme_pending',
          contactId: 'c_tanvir',
          connectionId: 'conn_1',
          participantIds: const ['uid_tanvir_302', 'uid_demo_iftekhar'],
          lenderId: 'uid_tanvir_302',
          borrowerId: 'uid_demo_iftekhar',
          createdByUid: 'uid_tanvir_302',
          entryType: LoanEntryType.loan,
          amountPaisa: 999999950,
          note: 'Huge hostel electricity & wifi split',
          counterpartyUid: 'uid_demo_iftekhar',
          counterpartyResolution: CounterpartyResolution.pending,
          isSharedSynced: true,
          occurredAt: DateTime(2026, 12, 15, 12),
          createdAt: DateTime(2026, 12, 15, 12),
          updatedAt: DateTime(2026, 12, 15, 12),
        );

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 405,
                      child: CounterpartyResolutionCard(
                        entry: entry,
                        currentUid: HostelSeedData.demoUser.uid,
                        contact: ContactPerson(
                          id: 'c_long',
                          displayName: 'Md. Shafiqul Islam Chowdhury (Room 402)',
                          createdAt: DateTime(2026, 12, 15, 12),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Select the long custom wallet in the dropdown
          await tester.tap(find.byType(DropdownButtonFormField<String>).first);
          await tester.pumpAndSettle();
          await tester
              .tap(find.textContaining('Dutch-Bangla Rocket Student Savings').last);
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason:
              'CounterpartyResolutionCard 405px errors: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
        );
      },
    );

    testWidgets(
      'All main screens handle extreme strings & ৳99,99,999.50 at 320x640 (Light & Dark) and 600x900 (2-col Budget/Wallets)',
      (WidgetTester tester) async {
        final store = await buildExtremeStore();
        final contacts =
            await store.watchContacts(HostelSeedData.demoUser.uid).first;
        final longContact = contacts.last;

        final failures = <String>[];
        for (final size in [
          const Size(320, 640),
          const Size(360, 800),
          const Size(600, 900),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final screens = <String, Widget>{
            'DashboardScreen': const DashboardScreen(),
            'LendingScreen': const LendingScreen(),
            'ContactLedgerScreen': ContactLedgerScreen(contactId: longContact.id),
            'WalletsScreen': const WalletsScreen(),
            'BudgetScreen': const BudgetScreen(),
            'AuthScreen': const AuthScreen(),
            'ProfileSettingsScreen': const ProfileSettingsScreen(),
            'QrScanScreen': const QrScanScreen(),
          };

          for (final entry in screens.entries) {
            for (final theme in [AppTheme.light, AppTheme.dark]) {
              final errors = <FlutterErrorDetails>[];
              final prevOnError = FlutterError.onError;
              FlutterError.onError = errors.add;
              try {
                await tester.pumpWidget(
                  ProviderScope(
                    overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                    child: MaterialApp(
                      key: ValueKey('${entry.key}_${theme.brightness.name}_${size.width}'),
                      theme: theme,
                      home: entry.value,
                    ),
                  ),
                );
                await tester.pumpAndSettle();
              } finally {
                FlutterError.onError = prevOnError;
              }
              if (errors.isNotEmpty) {
                failures.add(
                  '${entry.key} (${theme.brightness.name}) at ${size.width}x${size.height}: ${errors.map((e) => e.toString()).join(" | ")}',
                );
              }
            }
          }
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        expect(failures, isEmpty, reason: failures.join('\n---\n'));
      },
    );

    testWidgets(
      'Bottom sheets (SettleUp, ReceiptPreview, CreateCustomWallet, WalletExpense, WalletIncome, EditProfile) handle 320x640 & 360x800 + keyboard insets',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final store = await buildExtremeStore();
        final contacts =
            await store.watchContacts(HostelSeedData.demoUser.uid).first;
        final longContact = contacts.last;

        final sheetFailures = <String>[];
        Future<void> openSheetAndVerify(
          Size size,
          String label,
          Widget screen,
          Finder trigger,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: MaterialApp(
                  key: ValueKey('${label}_${size.width}'),
                  theme: AppTheme.light,
                  builder: (context, child) {
                    final mq = MediaQuery.of(context);
                    return MediaQuery(
                      data: mq.copyWith(
                        viewInsets: const EdgeInsets.only(bottom: 240),
                      ),
                      child: child ?? const SizedBox.shrink(),
                    );
                  },
                  home: screen,
                ),
              ),
            );
            await tester.pumpAndSettle();
            var scrolls = 0;
            while (trigger.evaluate().isEmpty &&
                scrolls < 10 &&
                find.byType(Scrollable).evaluate().isNotEmpty) {
              await tester.drag(
                find.byType(Scrollable).first,
                const Offset(0, -150),
              );
              await tester.pumpAndSettle();
              scrolls++;
            }
            await tester.ensureVisible(trigger.first);
            await tester.pumpAndSettle();
            await tester.tap(trigger.first);
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = prevOnError;
          }
          if (errors.isNotEmpty) {
            sheetFailures.add(
              '$label sheet ${size.width}x${size.height} + keyboard errors: ${errors.map((e) => e.toString()).join(" | ")}',
            );
          }
        }

        for (final size in [const Size(320, 640), const Size(360, 800)]) {
          await openSheetAndVerify(
            size,
            'SettleUp',
            ContactLedgerScreen(contactId: longContact.id),
            find.text('Settle Up'),
          );
          await openSheetAndVerify(
            size,
            'ReceiptPreview',
            ContactLedgerScreen(contactId: longContact.id),
            find.byTooltip('WhatsApp / Messenger Receipt Preview'),
          );
          await openSheetAndVerify(
            size,
            'CreateCustomWallet',
            const WalletsScreen(),
            find.byTooltip('Create Custom Wallet'),
          );
          await openSheetAndVerify(
            size,
            'WalletExpense',
            const WalletsScreen(),
            find.text('+ Expense'),
          );
          await openSheetAndVerify(
            size,
            'WalletIncome',
            const WalletsScreen(),
            find.text('+ Allowance'),
          );
          await openSheetAndVerify(
            size,
            'EditProfile',
            const ProfileSettingsScreen(),
            find.text('Edit Profile & Payment Numbers'),
          );
        }
        expect(sheetFailures, isEmpty, reason: sheetFailures.join('\n---\n'));
      },
    );
  });
}
