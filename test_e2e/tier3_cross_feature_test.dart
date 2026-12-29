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

  group('Tier 3: Pairwise Cross-Feature Interactions & Invariants', () {
    testWidgets(
      'T3.01: Setup Wizard completion propagates across Dashboard, Wallets, Budget, and Profile',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Tasnim',
          email: 'tasnim@hostel.edu.bd',
          password: 'password123',
        );

        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        // Step 1 -> Step 2 (Wallets & Opening Balances).
        await scrollAndTap(tester, findWizardNextButton().last);
        final walletFields = find.byType(TextFormField);
        expect(walletFields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(walletFields.at(0), '1500');
        await tester.enterText(walletFields.at(1), '3000');
        await tester.enterText(walletFields.at(2), '500');
        await tester.pumpAndSettle();

        // Step 2 -> Step 3 (Monthly Budget).
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        expect(budgetFields, findsWidgets);
        await tester.enterText(budgetFields.first, '7000');
        await tester.pumpAndSettle();

        // Step 3 -> Step 4 -> Complete Setup.
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        // Verify Dashboard reflects combined ৳5,000 balance.
        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 500000);
        expect(find.text('৳5,000'), findsWidgets);

        // Verify Wallets tab reflects exact opening balances.
        await tapNavTab(tester, kNavWalletsKey);
        expect(readWalletBalancePaisa(container, 'wallet_cash'), 150000);
        expect(readWalletBalancePaisa(container, 'wallet_bkash'), 300000);
        expect(readWalletBalancePaisa(container, 'wallet_nagad'), 50000);

        // Verify Budget tab reflects ৳7,000 Monthly Cap.
        await tapNavTab(tester, kNavBudgetKey);
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          700000,
        );
        expect(find.text('৳7,000'), findsWidgets);

        // Verify Profile tab reflects user display name.
        await tapNavTab(tester, kNavProfileKey);
        expect(find.text('Tasnim'), findsWidgets);
      },
    );

    testWidgets(
      'T3.02: Profile Theme Mode SegmentedButton persists across simulated cold restart via SharedPreferences',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavProfileKey);
        final selector = find.byType(SegmentedButton<ThemeMode>);
        await scrollUntilFound(tester, selector);
        expect(selector, findsOneWidget);

        await tester.tap(
          find.descendant(of: selector, matching: find.text('Dark')),
        );
        await tester.pumpAndSettle();

        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );

        // Simulated cold restart without resetting SharedPreferences!
        final restartedContainer = await unmountAndRemountHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );
        expect(restartedContainer.read(themeModeProvider), ThemeMode.dark);
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );
      },
    );

    testWidgets(
      'T3.03: Profile Default Wallet change pre-selects that wallet in QuickLogSheet',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavProfileKey);
        await scrollUntilFound(tester, find.textContaining('Default Wallet'));

        // Select bKash as default wallet inside Profile Settings Hub.
        final bkashOption = find.textContaining('bKash');
        expect(bkashOption, findsWidgets);
        await scrollAndTap(tester, bkashOption.first);
        // If Default Wallet uses a dropdown/sheet, tap bKash option in overlay too.
        if (readCurrentUser(container)!.defaultWalletId != 'wallet_bkash') {
          final overlayBkash = find.textContaining('bKash').last;
          await tester.tap(overlayBkash);
          await tester.pumpAndSettle();
        }
        expect(readCurrentUser(container)!.defaultWalletId, 'wallet_bkash');

        // Return to Dashboard and open QuickLogSheet -> bKash must be pre-selected.
        await tapNavTab(tester, kNavHomeKey);
        await tester.tap(
          find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('bKash (৳1,850)'), findsWidgets);
      },
    );

    testWidgets(
      'T3.04: Lending via QuickLogSheet & TwoTapRoommateBar deducts wallets WITHOUT inflating Budget Cycle Spent',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');
        final paboBefore = readDebtSummary(container).totalPaboPaisa;
        final spentBefore = readCycleSpentPaisa(container);

        // 1) Lend ৳50 from bKash via QuickLogSheet.
        await tester.tap(
          find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        );
        await tester.pumpAndSettle();

        await tester.drag(verticalScrollables().last, const Offset(0, -180));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hand Cash (৳640)').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('bKash (৳1,850)').last);
        await tester.pumpAndSettle();

        await tester.drag(verticalScrollables().last, const Offset(0, -200));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save ৳50'));
        await tester.pumpAndSettle();

        // 2) Lend ৳40 from Hand Cash via 2-Tap Instant Lend bar.
        //    Scroll bar into the upper half of the viewport well above any UNDO toast.
        await tester.drag(verticalScrollables().first, const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('৳40').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tap · +৳40').first);
        await tester.pumpAndSettle();

        // Verify Wallets & Khata updated while Budget Cycle Spent stayed unchanged.
        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashBefore - 5000,
        );
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore - 4000,
        );
        expect(readDebtSummary(container).totalPaboPaisa, paboBefore + 9000);
        expect(readCycleSpentPaisa(container), spentBefore);

        // Cross-check BudgetScreen UI directly.
        await tapNavTab(tester, kNavBudgetKey);
        expect(find.text(Money.format(spentBefore)), findsWidgets);
      },
    );

    testWidgets(
      'T3.05: Borrowing (I Borrowed / Debo) via QuickLogSheet credits wallet WITHOUT inflating Budget Cycle Spent',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final paboBefore = readDebtSummary(container).totalPaboPaisa;
        final spentBefore = readCycleSpentPaisa(container);

        await tester.tap(
          find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Amount (৳ Tk)'),
          '100',
        );
        await tester.pumpAndSettle();

        await scrollAndTap(
          tester,
          find.text('I Borrowed (Debo)'),
          scrollable: verticalScrollables().last,
        );
        await scrollAndTap(
          tester,
          find.text('Save ৳100'),
          scrollable: verticalScrollables().last,
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 10000,
        );
        // Rakib's net Pabo drops from ৳500 to ৳400 (auto-netting!).
        expect(readDebtSummary(container).totalPaboPaisa, paboBefore - 10000);
        expect(readCycleSpentPaisa(container), spentBefore);
      },
    );

    testWidgets(
      'T3.06: bKash Cash-Out with 1.85% fee debits amount+fee, credits amount, and adds ONLY fee to Budget Spent',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');
        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final spentBefore = readCycleSpentPaisa(container);

        await tapNavTab(tester, kNavWalletsKey);
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );

        // Default swap is bKash -> Hand Cash, ৳1,000, 1.85% fee (৳18.50).
        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_confirm_pill')),
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashBefore - 101850,
        );
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 100000,
        );
        expect(readCycleSpentPaisa(container), spentBefore + 1850);

        // Verify BudgetScreen displays updated Cycle Spent (+৳18.50 only).
        await tapNavTab(tester, kNavBudgetKey);
        expect(find.text(Money.format(spentBefore + 1850)), findsWidgets);
      },
    );

    testWidgets(
      'T3.07: Counterparty Resolution #1 (walletApplied) adjusts wallet, clears pending badge, and leaves Budget unchanged',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final spentBefore = readCycleSpentPaisa(container);
        expect(readDebtSummary(container).pendingResolutionEntries.length, 1);

        final pendingCard = find.byKey(
          const ValueKey<String>('dashboard_pending_seed_tanvir_pending'),
        );
        await scrollUntilFound(tester, pendingCard);

        final applyBtn = find.descendant(
          of: pendingCard,
          matching: find.textContaining('+ ৳50 to'),
        );
        await scrollAndTap(tester, applyBtn);

        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 5000,
        );
        expect(readDebtSummary(container).pendingResolutionEntries, isEmpty);
        expect(readCycleSpentPaisa(container), spentBefore);
      },
    );

    testWidgets(
      'T3.08: Counterparty Resolution #2 (expenseLogged) increments Budget Spent by loan amount and leaves all wallets untouched',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final totalBefore = container.read(totalAvailableBalanceProvider);
        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');
        final nagadBefore = readWalletBalancePaisa(container, 'wallet_nagad');
        final spentBefore = readCycleSpentPaisa(container);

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

        expect(readCycleSpentPaisa(container), spentBefore + 5000);
        expect(readDebtSummary(container).pendingResolutionEntries, isEmpty);
        expect(container.read(totalAvailableBalanceProvider), totalBefore);
        expect(readWalletBalancePaisa(container, 'wallet_cash'), cashBefore);
        expect(readWalletBalancePaisa(container, 'wallet_bkash'), bkashBefore);
        expect(readWalletBalancePaisa(container, 'wallet_nagad'), nagadBefore);
      },
    );

    testWidgets(
      'T3.09: Counterparty Resolution #3 (dismissed) keeps debt balance while leaving wallets and Budget untouched',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final totalBefore = container.read(totalAvailableBalanceProvider);
        final deboBefore = readDebtSummary(container).totalDeboPaisa;
        final spentBefore = readCycleSpentPaisa(container);

        final pendingCard = find.byKey(
          const ValueKey<String>('dashboard_pending_seed_tanvir_pending'),
        );
        await scrollUntilFound(tester, pendingCard);

        await scrollAndTap(
          tester,
          find.descendant(
            of: pendingCard,
            matching: find.text('Debt Only (Keep Wallets Untouched)'),
          ),
        );

        expect(readDebtSummary(container).pendingResolutionEntries, isEmpty);
        expect(readDebtSummary(container).totalDeboPaisa, deboBefore);
        expect(container.read(totalAvailableBalanceProvider), totalBefore);
        expect(readCycleSpentPaisa(container), spentBefore);
      },
    );

    testWidgets(
      'T3.10: Profile Re-run Setup Wizard (/setup?rerun=true) updates Wallets & Budget immediately',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavProfileKey);
        await scrollAndTap(tester, find.textContaining('Setup Wizard'));
        expect(currentLocation(tester), contains('/setup'));

        // Step 1 -> Step 2 (update Cash to ৳2,000, bKash to ৳2,000, Nagad to ৳1,000).
        await scrollAndTap(tester, findWizardNextButton().last);
        final walletFields = find.byType(TextFormField);
        expect(walletFields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(walletFields.at(0), '2000');
        await tester.enterText(walletFields.at(1), '2000');
        await tester.enterText(walletFields.at(2), '1000');
        await tester.pumpAndSettle();

        // Step 2 -> Step 3 (update Monthly Budget to ৳9,000).
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        expect(budgetFields, findsWidgets);
        await tester.enterText(budgetFields.first, '9000');
        await tester.pumpAndSettle();

        // Step 3 -> Step 4 -> Finish.
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 500000);
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          900000,
        );
      },
    );

    testWidgets(
      'T3.11: Demo Mode <-> Live Auth round-trip (Auth -> Demo -> Profile -> Sign Out -> Auth)',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/auth');

        await scrollAndTap(tester, find.text('Try Instant Hostel Demo Mode'));
        expect(currentLocation(tester), '/dashboard');
        expect(container.read(demoModeOverrideProvider), isTrue);

        await tapNavTab(tester, kNavProfileKey);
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
        expect(container.read(demoModeOverrideProvider), isFalse);
      },
    );

    testWidgets(
      'T3.12: Profile Edit Receipt bKash Number immediately reflects in Contact Ledger Receipt Preview',
      (WidgetTester tester) async {
        final copied = installClipboardCapture();
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings');
        await scrollAndTap(
          tester,
          find.text('Edit Profile & Payment Numbers'),
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt bKash Number'),
          '01855667788',
        );
        await scrollAndTap(
          tester,
          find.text('Save Profile'),
          scrollable: verticalScrollables().last,
        );

        await navigateToRoute(tester, '/lending/contact/c_rakib');
        await tester.tap(
          find.byTooltip('WhatsApp / Messenger Receipt Preview'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy Text'));
        await tester.pumpAndSettle();

        expect(copied, isNotEmpty);
        expect(copied.last, contains('bKash: 01855667788'));
      },
    );
  });
}
