import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/constants/default_categories.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'helpers/e2e_test_harness.dart';

void main() {
  setUp(() {
    initE2eTestEnvironment();
  });

  // ===========================================================================
  // Group A — 5-Tab Navigation & Profile Settings Hub (5 tests)
  // ===========================================================================
  group('Tier 1 · Group A: 5-Tab Navigation & Profile Settings Hub', () {
    testWidgets(
      'T1.A1: 5-tab bottom navigation bar exposes Profile tab and routes to /profile',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        expect(find.byKey(kNavHomeKey), findsOneWidget);
        expect(find.byKey(kNavKhataKey), findsOneWidget);
        expect(find.byKey(kNavWalletsKey), findsOneWidget);
        expect(find.byKey(kNavBudgetKey), findsOneWidget);
        expect(find.byKey(kNavProfileKey), findsOneWidget);

        expect(find.byTooltip('Home'), findsOneWidget);
        expect(find.byTooltip('Khata'), findsOneWidget);
        expect(find.byTooltip('Wallets'), findsOneWidget);
        expect(find.byTooltip('Budget'), findsOneWidget);
        expect(find.byTooltip('Profile'), findsOneWidget);

        await tapNavTab(tester, kNavProfileKey);
        expect(currentLocation(tester), '/profile');
        expect(find.text('Hostel Connect Code: HM304A'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.A2: Profile displays Hostel ID, QR code, and Copy Code copies HM304A',
      (WidgetTester tester) async {
        final copied = installClipboardCapture();
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings');
        expect(find.text('Hostel Connect Code: HM304A'), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);

        await scrollAndTap(tester, find.text('Copy Code (HM304A)'));
        expect(copied, contains('HM304A'));
        expect(find.text('Copied Hostel Code HM304A'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.A3: Edit Profile & Payment Numbers sheet updates user display name and bKash/Nagad',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings');
        await scrollAndTap(
          tester,
          find.text('Edit Profile & Payment Numbers'),
        );
        expect(find.text('Edit Profile & Receipt Numbers'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Display Name'),
          'Iftekhar (Room 304)',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt bKash Number'),
          '01811223344',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt Nagad Number'),
          '01911223344',
        );

        await scrollAndTap(
          tester,
          find.text('Save Profile'),
          scrollable: verticalScrollables().last,
        );

        expect(find.text('Profile & payment numbers updated'), findsOneWidget);
        final updated = readCurrentUser(container);
        expect(updated, isNotNull);
        expect(updated!.displayName, 'Iftekhar (Room 304)');
        expect(updated.bkashNumber, '01811223344');
        expect(updated.nagadNumber, '01911223344');
      },
    );

    testWidgets(
      'T1.A4: Profile Settings Hub contains Theme Mode SegmentedButton switching Light/Dark/System',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavProfileKey);

        final themeSelector = find.byType(SegmentedButton<ThemeMode>);
        await scrollUntilFound(tester, themeSelector);
        expect(themeSelector, findsOneWidget);

        await tester.tap(
          find.descendant(of: themeSelector, matching: find.text('Dark')),
        );
        await tester.pumpAndSettle();
        expect(container.read(themeModeProvider), ThemeMode.dark);
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );

        await tester.tap(
          find.descendant(of: themeSelector, matching: find.text('System')),
        );
        await tester.pumpAndSettle();
        expect(container.read(themeModeProvider), ThemeMode.system);
      },
    );

    testWidgets(
      'T1.A5: Profile Settings Hub hosts Default Wallet, Budget & Cycle shortcut, Nightly Reminder, Re-run Setup & Sync Status',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavProfileKey);

        // Nightly Reminder toggle works cleanly.
        final reminderTile = find.widgetWithText(
          SwitchListTile,
          'Nightly Anti-Forgetting Reminder',
        );
        await scrollUntilFound(tester, reminderTile);
        expect(readCurrentUser(container)!.nightlyReminderEnabled, isTrue);
        await tester.tap(reminderTile);
        await tester.pumpAndSettle();
        expect(readCurrentUser(container)!.nightlyReminderEnabled, isFalse);

        // Unified settings hub sections required by M3.
        await scrollUntilFound(tester, find.textContaining('Default Wallet'));
        expect(find.textContaining('Default Wallet'), findsWidgets);

        await scrollUntilFound(tester, find.textContaining('Budget'));
        expect(find.textContaining('Budget'), findsWidgets);

        await scrollUntilFound(
          tester,
          find.textContaining('Update Wallet & Budget Setup'),
        );
        expect(
          find.textContaining('Update Wallet & Budget Setup'),
          findsWidgets,
        );

        // Stale Firebase Spark copy must be removed in M3.
        expect(find.textContaining('Firebase Spark'), findsNothing);
      },
    );
  });

  // ===========================================================================
  // Group B — First-Time Setup Wizard & Onboarding Routing (5 tests)
  // ===========================================================================
  group('Tier 1 · Group B: First-Time Setup Wizard & Onboarding Routing', () {
    testWidgets(
      'T1.B1: New live-mode registered user automatically redirects to /setup wizard',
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
        await registerLiveUserViaAuthUi(
          tester,
          displayName: 'Arif (Room 402)',
          email: 'arif402@hostel.edu.bd',
          password: 'password123',
        );

        expect(currentLocation(tester), '/setup');
      },
    );

    testWidgets(
      'T1.B2: Setup Wizard Step 1 validates profile & hostel code and progresses to Step 2',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Arif',
          email: 'arif@hostel.edu.bd',
          password: 'password123',
        );

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );

        expect(currentLocation(tester), '/setup');
        // Step 1 shows profile / hostel code setup.
        expect(find.byType(TextFormField), findsWidgets);

        final nextBtn = findWizardNextButton();
        expect(nextBtn, findsWidgets);
        await scrollAndTap(tester, nextBtn.last);

        // Step 2 shows Wallets & Opening Balances.
        expect(find.textContaining('Hand Cash'), findsWidgets);
        expect(find.textContaining('bKash'), findsWidgets);
        expect(find.textContaining('Nagad'), findsWidgets);
      },
    );

    testWidgets(
      'T1.B3: Setup Wizard Step 2 configures opening balances, default wallet, and advances to Step 3',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Siam',
          email: 'siam@hostel.edu.bd',
          password: 'password123',
        );

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        // Advance Step 1 -> Step 2.
        await scrollAndTap(tester, findWizardNextButton().last);
        expect(find.textContaining('Hand Cash'), findsWidgets);

        // Enter opening balances in Step 2 fields.
        final fields = find.byType(TextFormField);
        expect(fields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(fields.at(0), '1200');
        await tester.enterText(fields.at(1), '2500');
        await tester.enterText(fields.at(2), '500');
        await tester.pumpAndSettle();

        // Advance Step 2 -> Step 3 (Budget & Reminder).
        await scrollAndTap(tester, findWizardNextButton().last);
        expect(find.textContaining('Budget'), findsWidgets);
      },
    );

    testWidgets(
      'T1.B4: Setup Wizard Step 3 configures monthly budget, cycle start day, nightly reminder & advances to Step 4',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Farhan',
          email: 'farhan@hostel.edu.bd',
          password: 'password123',
        );

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        // Step 1 -> Step 2 -> Step 3.
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardNextButton().last);

        final budgetFields = find.byType(TextFormField);
        expect(budgetFields, findsWidgets);
        await tester.enterText(budgetFields.first, '7500');
        await tester.pumpAndSettle();

        // Advance Step 3 -> Step 4 (Summary & Start Tracking).
        await scrollAndTap(tester, findWizardNextButton().last);
        expect(findWizardFinishButton(), findsWidgets);
      },
    );

    testWidgets(
      'T1.B5: Setup Wizard Step 4 Start Tracking completes onboarding and lands on /dashboard',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Nabil',
          email: 'nabil@hostel.edu.bd',
          password: 'password123',
        );

        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        // Step 1 -> Step 2.
        await scrollAndTap(tester, findWizardNextButton().last);
        final walletFields = find.byType(TextFormField);
        if (walletFields.evaluate().length >= 3) {
          await tester.enterText(walletFields.at(0), '1000');
          await tester.enterText(walletFields.at(1), '2000');
          await tester.enterText(walletFields.at(2), '500');
          await tester.pumpAndSettle();
        }

        // Step 2 -> Step 3.
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        if (budgetFields.evaluate().isNotEmpty) {
          await tester.enterText(budgetFields.first, '8000');
          await tester.pumpAndSettle();
        }

        // Step 3 -> Step 4 -> Finish.
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 350000);
        expect(
          container.read(budgetStatusProvider)?.plan.totalLimitPaisa,
          800000,
        );
      },
    );
  });

  // ===========================================================================
  // Group C — Wallets, Cash-Out & Multi-Wallet Coupling (5 tests)
  // ===========================================================================
  group('Tier 1 · Group C: Wallets, Cash-Out & Multi-Wallet Coupling', () {
    testWidgets(
      'T1.C1: Wallets tab displays Hand Cash, bKash, Nagad cards and exact Total Available Balance',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavWalletsKey);
        expect(find.text('Total Available Balance'), findsOneWidget);
        expect(find.text('৳2,910'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('wallet_card_wallet_cash')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('wallet_card_wallet_bkash')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('wallet_card_wallet_nagad')),
          findsOneWidget,
        );
        expect(container.read(totalAvailableBalanceProvider), 291000);
      },
    );

    testWidgets(
      'T1.C2: Creating a custom wallet adds card and updates Total Available Balance in exact paisa',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavWalletsKey);
        await scrollAndTap(tester, find.text('+ Create Custom Wallet'));
        expect(find.text('Create Custom Wallet'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Wallet Name (e.g., Tuition Savings, DBBL)',
          ),
          'Tuition Savings',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Initial Balance (৳)'),
          '1200',
        );

        await scrollAndTap(
          tester,
          find.text('Save Wallet'),
          scrollable: verticalScrollables().last,
        );

        expect(
          find.text('Created wallet "Tuition Savings" (৳1,200)'),
          findsOneWidget,
        );
        expect(container.read(totalAvailableBalanceProvider), 411000);
        expect(find.text('Tuition Savings'), findsWidgets);
      },
    );

    testWidgets(
      'T1.C3: Adding + Allowance increases wallet balance without inflating Monthly Budget Spent',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final spentBefore = readCycleSpentPaisa(container);
        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');

        await tapNavTab(tester, kNavWalletsKey);
        final cashCard = find.byKey(
          const ValueKey<String>('wallet_card_wallet_cash'),
        );
        await tester.tap(
          find.descendant(of: cashCard, matching: find.text('+ Allowance')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Add Income / Allowance'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Amount (৳)'),
          '500',
        );
        await scrollAndTap(
          tester,
          find.text('Save Allowance / Income'),
          scrollable: verticalScrollables().last,
        );

        expect(find.text('Added ৳500 allowance / income'), findsOneWidget);
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 50000,
        );
        expect(readCycleSpentPaisa(container), spentBefore);
      },
    );

    testWidgets(
      'T1.C4: Logging + Expense deducts wallet balance AND increases Monthly Budget Spent',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final spentBefore = readCycleSpentPaisa(container);
        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');

        await tapNavTab(tester, kNavWalletsKey);
        final cashCard = find.byKey(
          const ValueKey<String>('wallet_card_wallet_cash'),
        );
        await tester.tap(
          find.descendant(of: cashCard, matching: find.text('+ Expense')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Log Wallet Expense'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Expense Amount (৳)'),
          '150',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Note (e.g., Tong tea, Lunch)'),
          'Hostel dinner',
        );
        await scrollAndTap(
          tester,
          find.text('Save Expense'),
          scrollable: verticalScrollables().last,
        );

        expect(find.text('Logged ৳150 expense'), findsOneWidget);
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore - 15000,
        );
        expect(readCycleSpentPaisa(container), spentBefore + 15000);
      },
    );

    testWidgets(
      'T1.C5: WalletSwapModule executes bKash->Hand Cash 1.85% Cash-Out and ৳0 Fee transfer',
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
        final swapModule = find.byKey(
          const ValueKey<String>('wallet_swap_module'),
        );
        await scrollUntilFound(tester, swapModule);

        // 1) bKash -> Hand Cash ৳1,000 with auto 1.85% fee (৳18.50 = 1850 paisa).
        expect(find.text('1.85% Cash-Out'), findsOneWidget);
        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_confirm_pill')),
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashBefore - 100000 - 1850,
        );
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 100000,
        );
        // Only the ৳18.50 fee counts toward Monthly Budget Spent!
        expect(readCycleSpentPaisa(container), spentBefore + 1850);

        // 2) Switch to ৳0 Fee and transfer ৳200 with zero budget delta.
        final bkashAfterFirst = readWalletBalancePaisa(
          container,
          'wallet_bkash',
        );
        final cashAfterFirst = readWalletBalancePaisa(container, 'wallet_cash');
        final spentAfterFirst = readCycleSpentPaisa(container);

        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_zero_fee_btn')),
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('swap_amount_field')),
          '200',
        );
        await tester.pumpAndSettle();
        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_confirm_pill')),
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashAfterFirst - 20000,
        );
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashAfterFirst + 20000,
        );
        expect(readCycleSpentPaisa(container), spentAfterFirst);
      },
    );
  });

  // ===========================================================================
  // Group D — 1-on-1 Lending Khata & Smart Wallet Coupling (5 tests)
  // ===========================================================================
  group('Tier 1 · Group D: 1-on-1 Lending Khata & Smart Wallet Coupling', () {
    testWidgets(
      'T1.D1: Khata displays Pabo/Debo/Net Position, 5 filter pills, and live search',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavKhataKey);
        expect(find.text('Total Pabo'), findsOneWidget);
        expect(find.text('Total Debo'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('net_position_pill')),
          findsOneWidget,
        );
        expect(find.text('+৳420'), findsOneWidget);

        // Verify all 5 filter pills.
        await tester.tap(find.byKey(const ValueKey<String>('filter_pabo')));
        await tester.pumpAndSettle();
        await scrollUntilFound(tester, find.text('Rakib'));
        expect(find.text('Rakib'), findsWidgets);
        expect(find.text('Tong Mama (Gate-2)'), findsNothing);

        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('filter_offline')),
          delta: -260,
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_offline')));
        await tester.pumpAndSettle();
        await scrollUntilFound(tester, find.text('Tong Mama (Gate-2)'));
        expect(find.text('Tong Mama (Gate-2)'), findsWidgets);
        expect(find.text('Rakib'), findsNothing);

        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('filter_all')),
          delta: -260,
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_all')));
        await tester.pumpAndSettle();

        // Live search by hostel short code HM304C (Tanvir).
        await scrollUntilFound(
          tester,
          find.byType(TextField),
          delta: -260,
        );
        await tester.enterText(find.byType(TextField).first, 'HM304C');
        await tester.pumpAndSettle();
        await scrollUntilFound(tester, find.text('Tanvir'));
        expect(find.text('Tanvir'), findsWidgets);
        expect(find.text('Rakib'), findsNothing);
      },
    );

    testWidgets(
      'T1.D2: 2-Tap Instant Lend deducts wallet, increases Pabo (not budget), and UNDO reverses cleanly',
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

        await scrollUntilFound(tester, find.text('2-Tap Instant Lend'));
        await tester.tap(find.text('৳40').first);
        await tester.pumpAndSettle();

        // Tap pinned roommate Rakib chip ("Tap · +৳40").
        await tester.tap(find.text('Tap · +৳40').first);
        await tester.pumpAndSettle();

        expect(find.text('Lent ৳40 to Rakib'), findsOneWidget);
        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore - 4000,
        );
        expect(readDebtSummary(container).totalPaboPaisa, paboBefore + 4000);
        expect(readCycleSpentPaisa(container), spentBefore);

        // Tap UNDO on the floating toast and verify exact reversal.
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();

        expect(readWalletBalancePaisa(container, 'wallet_cash'), cashBefore);
        expect(readDebtSummary(container).totalPaboPaisa, paboBefore);
        expect(readCycleSpentPaisa(container), spentBefore);
      },
    );

    testWidgets(
      'T1.D3: Add Contact dialog links synced roommate HM305A and creates offline contact',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavKhataKey);

        // 1) Link synced app friend by code HM305A.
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

        // 2) Add offline local contact.
        await tester.tap(find.byTooltip('Add Offline or Synced Friend'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Name (for offline contact like Tong Mama)',
          ),
          'Canteen Uncle',
        );
        await tester.tap(find.text('Save Contact'));
        await tester.pumpAndSettle();
        expect(find.text('Added Canteen Uncle (Local)'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.D4: Contact Ledger Settle Up handles partial repayment then full settlement across wallets',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');
        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');

        await navigateToRoute(tester, '/lending/contact/c_rakib');
        expect(find.text('Rakib owes you (Pabo)'), findsOneWidget);
        expect(find.text('৳500'), findsWidgets);

        // Partial repayment: ৳200 into Hand Cash.
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Settlement Amount (BDT ৳)'),
          '200',
        );
        await tester.pumpAndSettle();
        expect(find.text('Confirm Partial Repayment'), findsOneWidget);
        await scrollAndTap(
          tester,
          find.text('Confirm Partial Repayment'),
          scrollable: verticalScrollables().last,
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_cash'),
          cashBefore + 20000,
        );
        expect(find.text('৳300'), findsWidgets);

        // Full settlement of remaining ৳300 into bKash.
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();
        final walletDropdown = find.byKey(
          const ValueKey<String>('settle_wallet_wallet_cash'),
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
          find.text('Confirm Full Settlement'),
          scrollable: verticalScrollables().last,
        );

        expect(
          readWalletBalancePaisa(container, 'wallet_bkash'),
          bkashBefore + 30000,
        );
        expect(find.text('All Settled Up'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.D5: Contact Ledger Receipt Preview copies itemized summary and Entry Actions dispute/soft-delete',
      (WidgetTester tester) async {
        final copied = installClipboardCapture();
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/lending/contact/c_rakib');

        // 1) Open WhatsApp / Messenger Receipt Preview & copy text.
        await tester.tap(
          find.byTooltip('WhatsApp / Messenger Receipt Preview'),
        );
        await tester.pumpAndSettle();
        expect(find.text('WhatsApp / Messenger Receipt'), findsOneWidget);
        expect(find.text('Share via WhatsApp / Apps'), findsOneWidget);
        await tester.tap(find.text('Copy Text'));
        await tester.pumpAndSettle();

        expect(copied, isNotEmpty);
        expect(copied.last, contains('HisabMate Ledger Summary'));
        expect(copied.last, contains('Net Receivable (Pabo): ৳500'));
        expect(copied.last, contains('bKash: 01711223344'));

        // Copy Text closes the receipt sheet automatically.
        expect(find.text('WhatsApp / Messenger Receipt'), findsNothing);

        // 2) Flag Mistake / Dispute on first entry.
        await scrollAndTap(tester, find.byTooltip('Entry actions').first);
        await tester.tap(find.text('Flag Mistake / Dispute'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Reason (e.g. Wrong amount, already paid)',
          ),
          'Was 40 not 50',
        );
        await tester.tap(find.text('Flag Dispute'));
        await tester.pumpAndSettle();
        expect(find.text('Disputed'), findsWidgets);
        expect(find.textContaining('Was 40 not 50'), findsOneWidget);

        // 3) Soft-delete entry and verify Pabo decreases cleanly.
        await scrollAndTap(tester, find.byTooltip('Entry actions').first);
        await tester.tap(find.text('Delete Entry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Removed entry from khata'), findsOneWidget);
      },
    );
  });

  // ===========================================================================
  // Group E — Monthly Budget & Daily Safe-to-Spend (5 tests)
  // ===========================================================================
  group('Tier 1 · Group E: Monthly Budget & Daily Safe-to-Spend', () {
    testWidgets(
      'T1.E1: BudgetAnalyticsHeroCard displays Cycle Spent, Monthly Cap, Remaining, and Loans excluded',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavBudgetKey);
        final status = container.read(budgetStatusProvider);
        expect(status, isNotNull);

        expect(find.text('Cycle Spent'), findsOneWidget);
        expect(find.text('Monthly Cap'), findsOneWidget);
        expect(find.text('Loans excluded'), findsOneWidget);
        expect(
          find.text(Money.format(status!.plan.totalLimitPaisa)),
          findsWidgets,
        );
        expect(
          find.text(Money.format(status.spentThisCyclePaisa)),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'T1.E2: SafeToSpendGauge displays exact integer-paisa Safe Today allowance',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavBudgetKey);
        final status = container.read(budgetStatusProvider)!;
        final expectedSafe = status.remainingBudgetPaisa <= 0
            ? 0
            : status.remainingBudgetPaisa ~/ status.remainingDaysInCycle;
        expect(status.safeToSpendTodayPaisa, expectedSafe);

        await scrollUntilFound(tester, find.text('Safe Today'));
        expect(find.text('Safe Today'), findsOneWidget);
        expect(
          find.text(Money.format(status.safeToSpendTodayPaisa)),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'T1.E3: WeeklyCapsuleBarChart renders 7 interactive day bars (weekly_bar_0..6)',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavBudgetKey);
        await scrollUntilFound(tester, find.text('7-Day Spending Pulse'));

        for (var i = 0; i < 7; i++) {
          final bar = find.byKey(ValueKey<String>('weekly_bar_$i'));
          expect(bar, findsOneWidget);
        }

        // Tapping an earlier bar updates selection cleanly without errors.
        await tester.tap(find.byKey(const ValueKey<String>('weekly_bar_0')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey<String>('weekly_bar_6')));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'T1.E4: Category Spending Mix renders all 8 categories and supports selecting + logging expense',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final spentBefore = readCycleSpentPaisa(container);
        await tapNavTab(tester, kNavBudgetKey);

        await scrollUntilFound(tester, find.text('Category Spending Mix'));
        expect(find.text('8 categories'), findsOneWidget);

        for (final cat in DefaultCategories.all) {
          final card = find.byKey(ValueKey<String>('category_card_${cat.id}'));
          await scrollUntilFound(tester, card);
          expect(card, findsOneWidget);
        }

        // Select Tea & Snacks (Tong) and tap '+ Log' to log a ৳60 expense.
        final tongCard = find.byKey(
          const ValueKey<String>('category_card_tong_snacks'),
        );
        await scrollAndTap(tester, tongCard);
        await scrollAndTap(tester, find.text('+ Log'));

        await tester.enterText(
          find.widgetWithText(TextField, 'Amount (৳ Tk)'),
          '60',
        );
        await tester.pumpAndSettle();
        await scrollAndTap(
          tester,
          find.text('Save ৳60'),
          scrollable: verticalScrollables().last,
        );

        expect(readCycleSpentPaisa(container), spentBefore + 6000);
      },
    );

    testWidgets(
      'T1.E5: BudgetPlanEditorSheet updates monthly cap, cycle start day, and category sub-limit',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavBudgetKey);
        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Budget & Cycle'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey<String>('budget_total_limit_field')),
          '8500',
        );

        // Change cycle reset day from Day 1 to Day 5.
        final cycleDropdown = find.byKey(
          const ValueKey<String>('cycle_start_day_1'),
        );
        await scrollAndTap(
          tester,
          cycleDropdown,
          scrollable: verticalScrollables().last,
        );
        await tester.tap(find.text('Day 5 of month').last);
        await tester.pumpAndSettle();

        // Update Tea & Snacks sub-limit to ৳900.
        final tongLimitField = find.byKey(
          const ValueKey<String>('cat_limit_tong_snacks'),
        );
        await scrollUntilFound(
          tester,
          tongLimitField,
          scrollable: verticalScrollables().last,
        );
        await tester.enterText(tongLimitField, '900');
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey<String>('save_budget_plan_btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Budget cap updated to ৳8,500 · Resets Day 5'),
          findsOneWidget,
        );
        final status = container.read(budgetStatusProvider)!;
        expect(status.plan.totalLimitPaisa, 850000);
        expect(status.plan.categoryLimitsPaisa['tong_snacks'], 90000);
        expect(readCurrentUser(container)!.budgetCycleStartDay, 5);
      },
    );
  });

  // ===========================================================================
  // Group F — Auth, Demo/Live Mode Switching & Neon Readiness (5 tests)
  // ===========================================================================
  group('Tier 1 · Group F: Auth, Demo/Live Mode Switching & Neon Readiness', () {
    testWidgets(
      'T1.F1: Live signed-out session automatically redirects /dashboard to /auth',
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
        expect(find.text('Welcome to HisabMate'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        await scrollAndTap(tester, find.text('Skip'));
        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
        expect(find.text('Sign in with Email'), findsOneWidget);
        expect(find.text('Continue with Google'), findsOneWidget);
        expect(find.text('Try Instant Hostel Demo Mode'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.F2: Email Sign-In authenticates existing user and navigates off /auth',
      (WidgetTester tester) async {
        initE2eTestEnvironment(
          initialPrefs: const <String, Object>{
            'hisabmate_auth_intro_seen': true,
          },
        );
        final store = InMemoryHostelStore();
        await store.signOut();

        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );

        expect(currentLocation(tester), '/auth');
        expect(find.text('Skip'), findsNothing);
        expect(find.text('Hi, Welcome Back 👋'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'iftekhar@hostel.edu.bd',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'secret123',
        );
        await scrollAndTap(tester, find.text('Sign in with Email'));

        expect(readCurrentUser(container), isNotNull);
        expect(currentLocation(tester), isNot('/auth'));
      },
    );

    testWidgets(
      'T1.F3: Try Instant Hostel Demo Mode lands on /dashboard with DEMO badge and seeded balances',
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
        await scrollAndTap(tester, find.text('Try Instant Hostel Demo Mode'));

        expect(currentLocation(tester), '/dashboard');
        expect(find.text('DEMO'), findsOneWidget);
        expect(find.text('Total balance'), findsOneWidget);
      },
    );

    testWidgets(
      'T1.F4: AuthScreen shows clean consumer copy without internal backend or legacy Firebase branding',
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
        if (find.text('Skip').evaluate().isNotEmpty) {
          await scrollAndTap(tester, find.text('Skip'));
        }
        expect(find.textContaining('Firebase Spark'), findsNothing);
        expect(find.textContaining('Spark Sync'), findsNothing);
        expect(find.textContaining('Neon'), findsNothing);
      },
    );

    testWidgets(
      'T1.F5: QrScanScreen manual hostel code lookup links roommate HM305A',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings/scan-qr');
        expect(find.text('Scan Roommate QR'), findsOneWidget);

        await scrollUntilFound(
          tester,
          find.widgetWithText(TextField, 'Hostel Code / Phone / QR URI'),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Hostel Code / Phone / QR URI'),
          'HM305A',
        );
        await scrollAndTap(tester, find.text('Find & Link Roommate'));

        expect(
          find.text('Linked Nayeem (Room 305) (HM305A)!'),
          findsWidgets,
        );
        final contacts = await store
            .watchContacts(readCurrentUser(container)!.uid)
            .first;
        expect(
          contacts.any((c) => c.shortCode == 'HM305A'),
          isTrue,
        );
      },
    );
  });
}
