import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/e2e_test_harness.dart';

void main() {
  setUp(() {
    initE2eTestEnvironment();
  });

  group('Tier 4: End-to-End Hostel Student Real-World Scenarios', () {
    // =========================================================================
    // Scenario 1 — New Hostel Student Onboarding to First Day Ledger
    // =========================================================================
    testWidgets(
      'Scenario 1: New Hostel Student Onboarding -> 4-step Setup Wizard -> Multi-tab Verification -> Cold Restart',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/auth');

        // 1) Sign up in live mode -> automatically routed to /setup.
        await registerLiveUserViaAuthUi(
          tester,
          displayName: 'Mahmud (Room 208)',
          email: 'mahmud208@hostel.edu.bd',
          password: 'password123',
          phone: '01755443322',
          bkash: '01755443322',
        );
        expect(currentLocation(tester), '/setup');

        // 2) Step 1 (Profile & Code) -> Step 2 (Wallets & Opening Balances).
        await scrollAndTap(tester, findWizardNextButton().last);
        final walletFields = find.byType(TextFormField);
        expect(walletFields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(walletFields.at(0), '800'); // Hand Cash
        await tester.enterText(walletFields.at(1), '2200'); // bKash
        await tester.enterText(walletFields.at(2), '400'); // Nagad
        await tester.pumpAndSettle();

        // 3) Step 2 -> Step 3 (Monthly Budget, Cycle Day & Nightly Reminder).
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        expect(budgetFields, findsWidgets);
        await tester.enterText(budgetFields.first, '6500');
        await tester.pumpAndSettle();

        // 4) Step 3 -> Step 4 (Summary & Start Tracking).
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        // 5) Verify Dashboard, Wallets, Budget & Profile reflect setup data.
        final container = readAppContainer(tester);
        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 340000);
        expect(find.text('৳3,400'), findsWidgets);

        await tapNavTab(tester, kNavWalletsKey);
        expect(readWalletBalancePaisa(container, 'wallet_cash'), 80000);
        expect(readWalletBalancePaisa(container, 'wallet_bkash'), 220000);
        expect(readWalletBalancePaisa(container, 'wallet_nagad'), 40000);

        await tapNavTab(tester, kNavBudgetKey);
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          650000,
        );

        await tapNavTab(tester, kNavProfileKey);
        expect(find.text('Mahmud (Room 208)'), findsWidgets);

        // 6) Simulate cold restart -> must land on /dashboard without re-showing /setup.
        await unmountAndRemountHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/dashboard');
      },
    );

    // =========================================================================
    // Scenario 2 — The "10 Small Loans = ৳500" Hostel Roommate Journey
    // =========================================================================
    testWidgets(
      'Scenario 2: The "10 Small Loans = ৳500" Roommate Journey -> Exact Pabo, Zero Budget Inflation & WhatsApp Receipt',
      (WidgetTester tester) async {
        final copied = installClipboardCapture();
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');
        final spentBefore = readCycleSpentPaisa(container);

        // 1) Link fresh unlinked hostel roommate Nayeem (Room 305) via code HM305A.
        await tapNavTab(tester, kNavKhataKey);
        await tester.tap(find.byTooltip('Add Offline or Synced Friend'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Hostel Code (e.g. HM305A) or Phone',
          ),
          'HM305A',
        );
        await tester.tap(find.text('Save Contact'));
        await tester.pumpAndSettle();
        expect(
          find.text('Linked Nayeem (Room 305) (Synced)'),
          findsOneWidget,
        );

        final nayeem = readContacts(container).firstWhere(
          (c) => c.shortCode == 'HM305A',
        );

        // 2) Open Nayeem's Contact Ledger and log 10 small loans totaling exactly ৳500:
        //    5 cash loans (40+50+60+50+40 = ৳240) + 5 bKash loans (50+60+50+50+50 = ৳260) = ৳500.
        await navigateToRoute(tester, '/lending/contact/${nayeem.id}');
        expect(find.text('All Settled Up'), findsOneWidget);

        const cashAmounts = <int>[40, 50, 60, 50, 40];
        const bkashAmounts = <int>[50, 60, 50, 50, 50];

        for (final taka in cashAmounts) {
          await tester.tap(find.byTooltip('Quick Log'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextField, 'Amount (৳ Tk)'),
            '$taka',
          );
          await tester.enterText(
            find.widgetWithText(
              TextField,
              'Short Note (e.g., Tong tea, Rickshaw)',
            ),
            'Tong cha & rickshaw',
          );
          await tester.pumpAndSettle();
          await scrollAndTap(
            tester,
            find.text('Save ৳$taka'),
            scrollable: verticalScrollables().last,
          );
        }

        for (final taka in bkashAmounts) {
          await tester.tap(find.byTooltip('Quick Log'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextField, 'Amount (৳ Tk)'),
            '$taka',
          );
          final walletDropdown = find.widgetWithText(
            DropdownButtonFormField<String>,
            'Wallet',
          );
          await scrollAndTap(
            tester,
            walletDropdown,
            scrollable: verticalScrollables().last,
          );
          await tester.tap(find.textContaining('bKash').last);
          await tester.pumpAndSettle();
          await scrollAndTap(
            tester,
            find.text('Save ৳$taka'),
            scrollable: verticalScrollables().last,
          );
        }

        // 3) Verify exact integer paisa accumulation: 10 small loans = ৳500 Pabo, ZERO budget inflation.
        expect(find.text('Nayeem (Room 305) owes you (Pabo)'), findsOneWidget);
        expect(find.text('৳500'), findsWidgets);
        expect(find.text('10 entries'), findsOneWidget);
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore - 24000,
        );
        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashBefore - 26000,
        );
        expect(readCycleSpentPaisa(container), spentBefore);

        // 4) Generate WhatsApp itemized receipt & copy cleanly.
        await tester.tap(
          find.byTooltip('WhatsApp / Messenger Receipt Preview'),
        );
        await tester.pumpAndSettle();
        expect(find.text('WhatsApp / Messenger Receipt'), findsOneWidget);
        await tester.tap(find.text('Copy Text'));
        await tester.pumpAndSettle();

        expect(copied, isNotEmpty);
        expect(copied.last, contains('HisabMate Ledger Summary'));
        expect(copied.last, contains('Net Receivable (Pabo): ৳500'));
        expect(copied.last, contains('bKash: 01711223344'));
      },
    );

    // =========================================================================
    // Scenario 3 — Cross-Wallet Partial Settle-Up, bKash Cash-Out Fee & Counterparty Resolution
    // =========================================================================
    testWidgets(
      'Scenario 3: Cross-Wallet Partial Settle-Up + bKash 1.85% Cash-Out + Tanvir expenseLogged -> Exact Paisa Reconciliation',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashStart = readWalletBalancePaisa(container, 'wallet_cash');
        final bkashStart = readWalletBalancePaisa(container, 'wallet_bkash');
        final nagadStart = readWalletBalancePaisa(container, 'wallet_nagad');
        final paboStart = readDebtSummary(container).totalPaboPaisa;
        final deboStart = readDebtSummary(container).totalDeboPaisa;
        final spentStart = readCycleSpentPaisa(container);

        // Step A: Receive ৳200 partial repayment from Rakib into Hand Cash (countsTowardBudget: false).
        await navigateToRoute(tester, '/lending/contact/c_rakib');
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Settlement Amount (BDT ৳)'),
          '200',
        );
        await tester.pumpAndSettle();
        await scrollAndTap(
          tester,
          find.text('Confirm Partial Repayment'),
          scrollable: verticalScrollables().last,
        );
        expect(find.text('৳300'), findsWidgets);

        // Step B: Execute ৳1,000 bKash -> Hand Cash Cash-Out with 1.85% fee (৳18.50 = 1850 paisa).
        await navigateToRoute(tester, '/wallets');
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );
        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_confirm_pill')),
        );

        // Step C: Resolve Tanvir's pending ৳50 Tong tea loan via expenseLogged (countsTowardBudget: true, wallets untouched).
        await tapNavTab(tester, kNavHomeKey);
        final pendingCard = find.byKey(
          const ValueKey<String>('dashboard_pending_seed_tanvir_pending'),
        );
        await scrollUntilFound(tester, pendingCard);
        await scrollAndTap(
          tester,
          find.descendant(
            of: pendingCard,
            matching: find.text('Log Expense'),
          ),
        );

        // Step D: Exact integer paisa reconciliation across EVERY wallet, debt total & budget!
        // Hand Cash: +20000 (Rakib repayment) + 100000 (Cash-Out principal) = +120000
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashStart + 120000,
        );
        // bKash: -100000 (Cash-Out principal) - 1850 (1.85% fee) = -101850
        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashStart - 101850,
        );
        // Nagad: untouched
        expect(readWalletBalancePaisa(container, 'wallet_nagad'), nagadStart);
        // Pabo: -20000 (Rakib paid back ৳200); Debo: unchanged (Tanvir debt kept, resolved)
        expect(readDebtSummary(container).totalPaboPaisa, paboStart - 20000);
        expect(readDebtSummary(container).totalDeboPaisa, deboStart);
        expect(readDebtSummary(container).pendingResolutionEntries, isEmpty);
        // Budget Spent: ONLY +1850 (Cash-Out fee) + 5000 (Tanvir Tong expense) = +6850!
        expect(readCycleSpentPaisa(container), spentStart + 6850);
      },
    );

    // =========================================================================
    // Scenario 4 — Monthly Hostel Budget Management Across Categories & Cycle Reset
    // =========================================================================
    testWidgets(
      'Scenario 4: Monthly Budget Plan Edit, Multi-Category Expenses, Overspend Badge & Loan Exclusion',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final spentStart = readCycleSpentPaisa(container);

        // 1) Open Budget tab and edit monthly cap to ৳5,000 + Tong sub-limit to ৳250.
        await tapNavTab(tester, kNavBudgetKey);
        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('budget_total_limit_field')),
          '5000',
        );
        final tongLimit = find.byKey(
          const ValueKey<String>('cat_limit_tong_snacks'),
        );
        await scrollUntilFound(
          tester,
          tongLimit,
          scrollable: verticalScrollables().last,
        );
        await tester.enterText(tongLimit, '250');
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('save_budget_plan_btn')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          500000,
        );

        // 2) Log expenses across Meal (৳120), Tong (৳100 -> exceeds ৳250 cap), and Rickshaw (৳60).
        const categorySpends = <({String id, String taka})>[
          (id: 'meal_dining', taka: '120'),
          (id: 'tong_snacks', taka: '100'),
          (id: 'transport', taka: '60'),
        ];

        for (final item in categorySpends) {
          final card = find.byKey(ValueKey<String>('category_card_${item.id}'));
          await scrollAndTap(tester, card);
          await scrollAndTap(tester, find.text('+ Log'));

          await tester.enterText(
            find.widgetWithText(TextField, 'Amount (৳ Tk)'),
            item.taka,
          );
          await tester.pumpAndSettle();
          await scrollAndTap(
            tester,
            find.text('Save ৳${item.taka}'),
            scrollable: verticalScrollables().last,
          );
        }

        // Total new expenses = 12000 + 10000 + 6000 = 28000 paisa (৳280).
        expect(readCycleSpentPaisa(container), spentStart + 28000);

        // 3) Inspect Safe Today gauge, 7-day bars, and Tong overspend badge.
        await scrollUntilFound(tester, find.text('Safe Today'));
        final status = container.read(budgetStatusProvider)!;
        expect(
          find.text(Money.format(status.safeToSpendTodayPaisa)),
          findsWidgets,
        );

        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('weekly_bar_6')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('weekly_bar_6')));
        await tester.pumpAndSettle();

        final tongCard = find.byKey(
          const ValueKey<String>('category_card_tong_snacks'),
        );
        await scrollUntilFound(tester, tongCard);
        expect(
          find.descendant(
            of: tongCard,
            matching: find.textContaining('Over by'),
          ),
          findsOneWidget,
        );

        // 4) Lend ৳100 to a roommate via Dashboard -> Budget Cycle Spent must NOT change!
        final spentAfterExpenses = readCycleSpentPaisa(container);
        await tapNavTab(tester, kNavHomeKey);
        await scrollUntilFound(tester, find.text('2-Tap Instant Lend'));
        await tester.tap(find.text('৳100').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tap · +৳100').first);
        await tester.pumpAndSettle();

        expect(readCycleSpentPaisa(container), spentAfterExpenses);
      },
    );

    // =========================================================================
    // Scenario 5 — Unified Profile Hub Customization, Re-Run Setup Wizard & Persistence
    // =========================================================================
    testWidgets(
      'Scenario 5: Unified Profile Hub Customization (Theme, Default Wallet, Profile, Reminder) & Re-Run Setup Wizard',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        // 1) Open 5th Profile tab.
        await tapNavTab(tester, kNavProfileKey);
        expect(currentLocation(tester), '/profile');

        // 2) Switch Theme Mode to Dark via Profile SegmentedButton.
        final themeSelector = find.byType(SegmentedButton<ThemeMode>);
        await scrollUntilFound(tester, themeSelector);
        await tester.tap(
          find.descendant(of: themeSelector, matching: find.text('Dark')),
        );
        await tester.pumpAndSettle();
        expect(container.read(themeModeProvider), ThemeMode.dark);

        // 3) Edit Display Name & bKash receipt number.
        await scrollAndTap(
          tester,
          find.text('Edit Profile & Payment Numbers'),
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Display Name'),
          'Iftekhar (Hall-2)',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt bKash Number'),
          '01788990011',
        );
        await scrollAndTap(
          tester,
          find.text('Save Profile'),
          scrollable: verticalScrollables().last,
        );
        expect(readCurrentUser(container)!.displayName, 'Iftekhar (Hall-2)');

        // 4) Toggle Nightly Reminder off.
        final reminderTile = find.widgetWithText(
          SwitchListTile,
          'Nightly Anti-Forgetting Reminder',
        );
        await scrollAndTap(tester, reminderTile);
        expect(readCurrentUser(container)!.nightlyReminderEnabled, isFalse);

        // 5) Launch Re-run Setup Wizard (/setup?rerun=true) and revise balances & budget.
        await scrollAndTap(
          tester,
          find.textContaining('Update Wallet & Budget Setup'),
        );
        expect(currentLocation(tester), contains('/setup'));

        await scrollAndTap(tester, findWizardNextButton().last);
        final walletFields = find.byType(TextFormField);
        if (walletFields.evaluate().length >= 3) {
          await tester.enterText(walletFields.at(0), '1100');
          await tester.enterText(walletFields.at(1), '2400');
          await tester.enterText(walletFields.at(2), '500');
          await tester.pumpAndSettle();
        }
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        if (budgetFields.evaluate().isNotEmpty) {
          await tester.enterText(budgetFields.first, '7200');
          await tester.pumpAndSettle();
        }
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 400000);
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          720000,
        );
      },
    );

    // =========================================================================
    // Scenario 6 — Ultra-Narrow (320x640) Dark-Mode Multi-Tab & Auth/Demo Stress Tour
    // =========================================================================
    testWidgets(
      'Scenario 6: 320x640 Dark-Mode Multi-Tab, QuickLog, Offline Contact Dispute/Delete & Auth/Demo Stress Tour',
      (WidgetTester tester) async {
        await runWithViewportAndErrorCapture(
          tester,
          viewport: kNarrowViewport,
          body: (capturedErrors) async {
            final store = InMemoryHostelStore();
            await store.signOut();

            final container = await pumpHisabMateApp(
              tester,
              store: store,
              env: kLiveEnv,
              viewport: kNarrowViewport,
            );
            container
                .read(themeModeProvider.notifier)
                .setThemeMode(ThemeMode.dark);
            await tester.pumpAndSettle();

            // 1) Live unauthenticated redirect -> enter Demo Mode -> verify DEMO badge.
            expect(currentLocation(tester), '/auth');
            await scrollAndTap(
              tester,
              find.text('Try Instant Hostel Demo Mode'),
            );
            expect(currentLocation(tester), '/dashboard');
            expect(find.text('DEMO'), findsOneWidget);

            // 2) Traverse all 5 bottom navigation tabs on 320x640 Dark Mode.
            for (final navKey in const <ValueKey<String>>[
              kNavKhataKey,
              kNavWalletsKey,
              kNavBudgetKey,
              kNavProfileKey,
              kNavHomeKey,
            ]) {
              await tapNavTab(tester, navKey);
            }

            // 3) Open and dismiss QuickLogSheet cleanly on 320x640.
            await tester.tap(
              find.byKey(const ValueKey<String>('hero_quick_log_btn')),
            );
            await tester.pumpAndSettle();
            await tester.tapAt(const Offset(10, 10));
            await tester.pumpAndSettle();

            // 4) Add offline contact ("Canteen Mama"), log ৳40 loan, dispute & soft-delete.
            await tapNavTab(tester, kNavKhataKey);
            await tester.tap(find.byTooltip('Add Offline or Synced Friend'));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(
                TextField,
                'Name (for offline contact like Tong Mama)',
              ),
              'Canteen Mama',
            );
            await tester.tap(find.text('Save Contact'));
            await tester.pumpAndSettle();

            final canteen = readContacts(container).firstWhere(
              (c) => c.displayName == 'Canteen Mama',
            );
            await navigateToRoute(tester, '/lending/contact/${canteen.id}');
            await tester.tap(find.byTooltip('Quick Log'));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(TextField, 'Amount (৳ Tk)'),
              '40',
            );
            await tester.pumpAndSettle();
            await scrollAndTap(
              tester,
              find.text('Save ৳40'),
              scrollable: verticalScrollables().last,
            );

            await scrollAndTap(tester, find.byTooltip('Entry actions').first);
            await tester.tap(find.text('Flag Mistake / Dispute'));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(
                TextField,
                'Reason (e.g. Wrong amount, already paid)',
              ),
              'Wrong tea count',
            );
            await tester.tap(find.text('Flag Dispute'));
            await tester.pumpAndSettle();

            await scrollAndTap(tester, find.byTooltip('Entry actions').first);
            await tester.tap(find.text('Delete Entry'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Delete'));
            await tester.pumpAndSettle();
            expect(find.text('All Settled Up'), findsOneWidget);

            // 5) Sign Out from Profile tab back to /auth with zero layout errors.
            await navigateToRoute(tester, '/profile');
            await scrollAndTap(tester, find.text('Sign Out'));
            if (find.byType(AlertDialog).evaluate().isNotEmpty) {
              await tester.tap(
                find.descendant(
                  of: find.byType(AlertDialog),
                  matching: find.text('Sign Out'),
                ),
              );
              await tester.pumpAndSettle();
            }
            expect(currentLocation(tester), '/auth');
          },
        );
      },
    );
  });
}
