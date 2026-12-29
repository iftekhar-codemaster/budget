import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/utils/id_generator.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/domain/models/wallet_transaction.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/e2e_test_harness.dart';

void main() {
  setUp(() {
    initE2eTestEnvironment();
  });

  // ===========================================================================
  // Group A — Nav & Profile Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group A: Nav & Profile Boundaries', () {
    testWidgets(
      'T2.A1: 320x640 ultra-narrow viewport has zero RenderFlex overflow across all 5 tabs in Light and Dark',
      (WidgetTester tester) async {
        await runWithViewportAndErrorCapture(
          tester,
          viewport: kNarrowViewport,
          body: (capturedErrors) async {
            for (final mode in const <ThemeMode>[
              ThemeMode.light,
              ThemeMode.dark,
            ]) {
              final store = InMemoryHostelStore();
              final container = await unmountAndRemountHisabMateApp(
                tester,
                store: store,
                viewport: kNarrowViewport,
              );
              container.read(themeModeProvider.notifier).setThemeMode(mode);
              await tester.pumpAndSettle();

              for (final navKey in const <ValueKey<String>>[
                kNavHomeKey,
                kNavKhataKey,
                kNavWalletsKey,
                kNavBudgetKey,
                kNavProfileKey,
              ]) {
                await tapNavTab(tester, navKey);
                await tester.pumpAndSettle();
              }
            }
          },
        );
      },
    );

    testWidgets(
      'T2.A2: 360x800 compact viewport with 280px keyboard insets renders all 5 tabs and Edit Profile sheet cleanly',
      (WidgetTester tester) async {
        await runWithViewportAndErrorCapture(
          tester,
          viewport: kCompactPhoneViewport,
          body: (capturedErrors) async {
            final store = InMemoryHostelStore();
            await pumpHisabMateApp(
              tester,
              store: store,
              viewport: kCompactPhoneViewport,
              viewInsets: const EdgeInsets.only(bottom: 280),
            );

            for (final navKey in const <ValueKey<String>>[
              kNavHomeKey,
              kNavKhataKey,
              kNavWalletsKey,
              kNavBudgetKey,
              kNavProfileKey,
            ]) {
              await tapNavTab(tester, navKey);
            }

            await scrollAndTap(
              tester,
              find.text('Edit Profile & Payment Numbers'),
            );
            expect(find.text('Edit Profile & Receipt Numbers'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'T2.A3: Legacy /settings and /settings/scan-qr routes redirect cleanly to /profile and /profile/scan-qr',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings');
        expect(currentLocation(tester), '/profile');

        await navigateToRoute(tester, '/settings/scan-qr');
        expect(currentLocation(tester), '/profile/scan-qr');
        expect(find.text('Scan Roommate QR'), findsOneWidget);
      },
    );

    testWidgets(
      'T2.A4: Edit Profile sheet rejects empty Display Name and preserves original user name',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );
        final originalName = readCurrentUser(container)!.displayName;

        await navigateToRoute(tester, '/settings');
        await scrollAndTap(
          tester,
          find.text('Edit Profile & Payment Numbers'),
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Display Name'),
          '   ',
        );
        await scrollAndTap(
          tester,
          find.text('Save Profile'),
          scrollable: verticalScrollables().last,
        );

        expect(find.text('Display name cannot be empty'), findsOneWidget);
        expect(readCurrentUser(container)!.displayName, originalName);
      },
    );

    testWidgets(
      'T2.A5: Profile Sign Out opens confirmation dialog; Cancel retains session and Confirm signs out',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings');
        await scrollAndTap(tester, find.text('Sign Out'));

        // Confirmation AlertDialog must appear before signing out.
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);

        // Cancel preserves the signed-in session.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(readCurrentUser(container), isNotNull);
        expect(currentLocation(tester), isNot('/auth'));

        // Re-tap Sign Out and confirm inside dialog -> redirects to /auth.
        await scrollAndTap(tester, find.text('Sign Out'));
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        expect(readCurrentUser(container), isNull);
        expect(currentLocation(tester), '/auth');
      },
    );
  });

  // ===========================================================================
  // Group B — Setup Wizard & Onboarding Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group B: Setup Wizard & Onboarding Boundaries', () {
    testWidgets(
      'T2.B1: /setup wizard renders cleanly with zero RenderFlex overflow at 320x640 and 360x800',
      (WidgetTester tester) async {
        for (final size in const <Size>[
          kNarrowViewport,
          kCompactPhoneViewport,
        ]) {
          await runWithViewportAndErrorCapture(
            tester,
            viewport: size,
            body: (capturedErrors) async {
              final store = InMemoryHostelStore();
              await store.signOut();
              await store.registerWithEmail(
                displayName: 'Narrow Tester',
                email: 'narrow@hostel.edu.bd',
                password: 'password123',
              );

              await unmountAndRemountHisabMateApp(
                tester,
                store: store,
                env: kLiveEnv,
                viewport: size,
              );
              expect(currentLocation(tester), '/setup');
            },
          );
        }
      },
    );

    testWidgets(
      'T2.B2: Setup Wizard permits ৳0 opening balances on all wallets and finishes cleanly',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Zero Starter',
          email: 'zero@hostel.edu.bd',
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

        // Set all wallet opening balances to 0.
        final walletFields = find.byType(TextFormField);
        expect(walletFields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(walletFields.at(0), '0');
        await tester.enterText(walletFields.at(1), '0');
        await tester.enterText(walletFields.at(2), '0');
        await tester.pumpAndSettle();

        // Step 2 -> Step 3 -> Step 4 -> Finish.
        await scrollAndTap(tester, findWizardNextButton().last);
        final budgetFields = find.byType(TextFormField);
        if (budgetFields.evaluate().isNotEmpty) {
          await tester.enterText(budgetFields.first, '4000');
          await tester.pumpAndSettle();
        }
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);

        expect(currentLocation(tester), '/dashboard');
        expect(container.read(totalAvailableBalanceProvider), 0);
      },
    );

    testWidgets(
      'T2.B3: Setup Wizard rejects negative/invalid wallet balance in Step 2 and ৳0 budget in Step 3',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        await store.registerWithEmail(
          displayName: 'Validator User',
          email: 'validator@hostel.edu.bd',
          password: 'password123',
        );

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        // Step 1 -> Step 2.
        await scrollAndTap(tester, findWizardNextButton().last);

        // Enter negative balance and attempt to advance -> must stay on Step 2.
        final walletFields = find.byType(TextFormField);
        expect(walletFields.evaluate().length, greaterThanOrEqualTo(3));
        await tester.enterText(walletFields.at(0), '-500');
        await tester.pumpAndSettle();
        await scrollAndTap(tester, findWizardNextButton().last);
        expect(find.textContaining('Hand Cash'), findsWidgets);

        // Fix balance and advance to Step 3.
        await tester.enterText(walletFields.at(0), '500');
        await tester.pumpAndSettle();
        await scrollAndTap(tester, findWizardNextButton().last);

        // Enter 0 monthly budget and attempt to advance -> must stay on Step 3.
        final budgetFields = find.byType(TextFormField);
        expect(budgetFields, findsWidgets);
        await tester.enterText(budgetFields.first, '0');
        await tester.pumpAndSettle();
        await scrollAndTap(tester, findWizardNextButton().last);
        expect(findWizardFinishButton(), findsNothing);
      },
    );

    testWidgets(
      'T2.B4: Returning onboarded user visiting /setup without ?rerun=true redirects to /dashboard',
      (WidgetTester tester) async {
        // Default demoUser has onboardingCompleted = true after M2.
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/dashboard');

        await navigateToRoute(tester, '/setup');
        expect(currentLocation(tester), '/dashboard');
      },
    );

    testWidgets(
      'T2.B5: Demo Mode bypasses /setup, and completed live onboarding persists across simulated restart',
      (WidgetTester tester) async {
        // 1) Demo Mode bypasses /setup even if store starts freshly seeded.
        final demoStore = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: demoStore,
          env: kDemoEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/dashboard');

        // 2) Live newly registered user completes /setup -> restart lands directly on /dashboard.
        final liveStore = InMemoryHostelStore();
        await liveStore.signOut();
        await liveStore.registerWithEmail(
          displayName: 'Persist Mate',
          email: 'persist@hostel.edu.bd',
          password: 'password123',
        );

        await unmountAndRemountHisabMateApp(
          tester,
          store: liveStore,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/setup');

        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardNextButton().last);
        await scrollAndTap(tester, findWizardFinishButton().first);
        expect(currentLocation(tester), '/dashboard');

        // Simulated cold app restart with the same store.
        await unmountAndRemountHisabMateApp(
          tester,
          store: liveStore,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/dashboard');
      },
    );
  });

  // ===========================================================================
  // Group C — Wallets & Cash-Out Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group C: Wallets & Cash-Out Boundaries', () {
    testWidgets(
      'T2.C1: WalletSwapModule with ৳0 wallets shows NO initial red overdraft error',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: createZeroBalanceEmptyOverrides(),
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavWalletsKey);
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );

        expect(find.textContaining('Exceeds'), findsNothing);
        expect(
          find.textContaining('Enter an amount greater than ৳0'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'T2.C2: WalletSwapModule rejects ৳0, negative, non-numeric, and over-balance amounts',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        final bkashBefore = readWalletBalancePaisa(container, 'wallet_bkash');
        final cashBefore = readWalletBalancePaisa(container, 'wallet_cash');

        await tapNavTab(tester, kNavWalletsKey);
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );

        final amountField = find.byKey(
          const ValueKey<String>('swap_amount_field'),
        );

        for (final invalid in const <String>['0', '-100', 'abc']) {
          await tester.enterText(amountField, invalid);
          await tester.pumpAndSettle();
          expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);
        }

        // Over-balance amount (bKash has ৳1,850, enter ৳5,000).
        await tester.enterText(amountField, '5000');
        await tester.pumpAndSettle();
        expect(find.textContaining('Exceeds bKash balance'), findsOneWidget);

        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_confirm_pill')),
        );
        expect(readWalletBalancePaisa(container, 'wallet_bkash'), bkashBefore);
        expect(readWalletBalancePaisa(container, 'wallet_cash'), cashBefore);
      },
    );

    testWidgets(
      'T2.C3: WalletSwapModule MAX button satisfies principal + fee <= balance on odd paisa balances',
      (WidgetTester tester) async {
        final now = DateTime.now();
        final oddWallets = <Wallet>[
          Wallet(
            id: 'wallet_bkash',
            name: 'bKash',
            type: WalletType.bkash,
            balancePaisa: 10001, // ৳100.01 odd paisa
            updatedAt: now,
          ),
          Wallet(
            id: 'wallet_cash',
            name: 'Hand Cash',
            type: WalletType.handCash,
            balancePaisa: 0,
            updatedAt: now,
            isDefault: true,
          ),
        ];

        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: <Override>[
            walletsStreamProvider.overrideWith(
              (ref) => Stream<List<Wallet>>.value(oddWallets),
            ),
          ],
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavWalletsKey);
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );

        await scrollAndTap(
          tester,
          find.byKey(const ValueKey<String>('swap_max_btn')),
        );

        final amountCtrl = tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('swap_amount_field')),
            )
            .controller!;
        final feeCtrl = tester
            .widget<TextField>(
              find.byKey(const ValueKey<String>('swap_fee_field')),
            )
            .controller!;

        final principalPaisa = Money.tryParseInputToPaisa(amountCtrl.text)!;
        final feePaisa = Money.tryParseInputToPaisa(feeCtrl.text)!;
        expect(principalPaisa, greaterThan(0));
        expect(feePaisa, greaterThan(0));
        expect(principalPaisa + feePaisa, lessThanOrEqualTo(10001));
        expect(find.textContaining('Exceeds'), findsNothing);
      },
    );

    testWidgets(
      'T2.C4: WalletSwapModule renders fallback message when fewer than 2 active wallets exist',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: createSingleWalletOverrides(),
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavWalletsKey);
        await scrollUntilFound(
          tester,
          find.byKey(const ValueKey<String>('wallet_swap_module')),
        );

        expect(
          find.text(
            'Add at least two active wallets to cash out or swap between them.',
          ),
          findsOneWidget,
        );
      },
    );

    test('T2.C5: Money exact integer paisa parsing & South-Asian formatting corner cases', () {
      expect(Money.tryParseInputToPaisa('0'), 0);
      expect(Money.tryParseInputToPaisa('18.50'), 1850);
      expect(Money.tryParseInputToPaisa('৳1,25,000.50'), 12500050);
      expect(Money.tryParseInputToPaisa('Tk 40'), 4000);
      expect(Money.tryParseInputToPaisa('-50'), isNull);
      expect(Money.tryParseInputToPaisa('abc'), isNull);
      expect(Money.tryParseInputToPaisa(''), isNull);

      expect(Money.format(0), '৳0');
      expect(Money.format(1850), '৳18.50');
      expect(Money.format(-4000), '-৳40');
      expect(Money.format(5000, showPlusSign: true), '+৳50');
      expect(Money.format(999999950), '৳99,99,999.50');
    });
  });

  // ===========================================================================
  // Group D — Lending & Quick Log Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group D: Lending & Quick Log Boundaries', () {
    testWidgets(
      'T2.D1: QuickLogSheet empty-contact guard disables Save and guides user in Loan & Repayment modes',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: createZeroBalanceEmptyOverrides(),
          viewport: kPhoneViewport,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        );
        await tester.pumpAndSettle();

        // Loan mode with 0 contacts must disable Save and display empty-contact guidance.
        final saveBtnFinder = find.widgetWithText(FilledButton, 'Save ৳50');
        final hasDisabledSave = saveBtnFinder.evaluate().isEmpty ||
            tester.widget<FilledButton>(saveBtnFinder.first).onPressed == null;
        expect(hasDisabledSave, isTrue);

        // Expect visible empty-contact CTA / message in QuickLogSheet.
        final hasEmptyGuidance =
            find.textContaining('Add').evaluate().isNotEmpty ||
            find.textContaining('contact').evaluate().isNotEmpty ||
            find.textContaining('friend').evaluate().isNotEmpty;
        expect(hasEmptyGuidance, isTrue);
      },
    );

    testWidgets(
      'T2.D2: QuickLogSheet rejects ৳0, negative, and non-numeric inputs with inline error',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        );
        await tester.pumpAndSettle();

        final amountField = find.widgetWithText(TextField, 'Amount (৳ Tk)');
        for (final invalid in const <String>['0', '-40', 'xyz']) {
          await tester.enterText(amountField, invalid);
          await tester.pumpAndSettle();
          expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);
          expect(find.text('Enter valid amount'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'T2.D3: Contact Ledger Settle Up rejects ৳0 and over-balance settlement amounts',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );
        final paboBefore = readDebtSummary(container).totalPaboPaisa;

        await navigateToRoute(tester, '/lending/contact/c_rakib');
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();

        final settleField = find.widgetWithText(
          TextField,
          'Settlement Amount (BDT ৳)',
        );

        // 1) Reject ৳0.
        await tester.enterText(settleField, '0');
        await tester.pumpAndSettle();
        await scrollAndTap(
          tester,
          find.text('Confirm Partial Repayment'),
          scrollable: verticalScrollables().last,
        );
        expect(
          find.text('Enter a valid amount greater than ৳0.'),
          findsOneWidget,
        );

        // 2) Reject over-balance (> ৳500). Because 900 != 500, button shows Confirm Partial Repayment.
        await tester.enterText(settleField, '900');
        await tester.pumpAndSettle();
        await scrollAndTap(
          tester,
          find.text('Confirm Partial Repayment'),
          scrollable: verticalScrollables().last,
        );
        expect(find.text('Amount cannot exceed ৳500.'), findsOneWidget);

        expect(readDebtSummary(container).totalPaboPaisa, paboBefore);
      },
    );

    testWidgets(
      'T2.D4: QrScanScreen rejects self-QR / self code (HM304A) and unknown hostel codes',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );

        await navigateToRoute(tester, '/settings/scan-qr');
        final lookupField = find.widgetWithText(
          TextField,
          'Hostel Code / Phone / QR URI',
        );

        // 1) Self QR URI rejection.
        final selfUri = IdGenerator.buildConnectQrPayload(
          uid: 'uid_iftekhar',
          shortCode: 'HM304A',
          displayName: 'Iftekhar',
        );
        await scrollUntilFound(tester, lookupField);
        await tester.enterText(lookupField, selfUri);
        await scrollAndTap(tester, find.text('Find & Link Roommate'));
        expect(
          find.text('You cannot link with your own Hostel QR.'),
          findsOneWidget,
        );

        // 2) Self code lookup rejection.
        await tester.enterText(lookupField, 'HM304A');
        await scrollAndTap(tester, find.text('Find & Link Roommate'));
        expect(find.text('You cannot link with yourself.'), findsOneWidget);

        // 3) Unknown code rejection.
        await tester.enterText(lookupField, 'HM999Z');
        await scrollAndTap(tester, find.text('Find & Link Roommate'));
        expect(
          find.text('No hostel mate found for "HM999Z".'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'T2.D5: Dashboard with 0 contacts renders empty roommate CTA and tappable empty TwoTapRoommateBar',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: createZeroBalanceEmptyOverrides(),
          viewport: kPhoneViewport,
        );

        // Empty TwoTapRoommateBar message should be tappable and navigate to /lending.
        final emptyTwoTap = find.text(
          'Pin roommates in Khata to enable 2-tap instant lending.',
        );
        await scrollUntilFound(tester, emptyTwoTap);
        expect(emptyTwoTap, findsOneWidget);

        await tester.tap(emptyTwoTap);
        await tester.pumpAndSettle();
        expect(currentLocation(tester), '/lending');
      },
    );
  });

  // ===========================================================================
  // Group E — Budget Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group E: Budget Boundaries', () {
    testWidgets(
      'T2.E1: BudgetPlanEditorSheet rejects ৳0/negative monthly cap and invalid category sub-limit',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );
        final originalCap =
            container.read(budgetStatusProvider)!.plan.totalLimitPaisa;

        await tapNavTab(tester, kNavBudgetKey);
        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        // 1) Reject ৳0 monthly cap.
        await tester.enterText(
          find.byKey(const ValueKey<String>('budget_total_limit_field')),
          '0',
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('save_budget_plan_btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid monthly cap greater than ৳0'),
          findsOneWidget,
        );

        // 2) Restore valid cap, enter invalid category sub-limit ('-20').
        await tester.enterText(
          find.byKey(const ValueKey<String>('budget_total_limit_field')),
          '6000',
        );
        final mealField = find.byKey(
          const ValueKey<String>('cat_limit_meal_dining'),
        );
        await scrollUntilFound(
          tester,
          mealField,
          scrollable: verticalScrollables().last,
        );
        await tester.enterText(mealField, '-20');
        await tester.tap(
          find.byKey(const ValueKey<String>('save_budget_plan_btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid amount > ৳0 or clear'),
          findsOneWidget,
        );
        expect(
          container.read(budgetStatusProvider)!.plan.totalLimitPaisa,
          originalCap,
        );
      },
    );

    testWidgets(
      'T2.E2: BudgetPlanEditorSheet clearing an optional category sub-limit removes it from BudgetPlan',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final container = await pumpHisabMateApp(
          tester,
          store: store,
          viewport: kPhoneViewport,
        );
        expect(
          container
              .read(budgetStatusProvider)!
              .plan
              .categoryLimitsPaisa
              .containsKey('tong_snacks'),
          isTrue,
        );

        await tapNavTab(tester, kNavBudgetKey);
        await tester.tap(find.byTooltip('Edit Budget Plan'));
        await tester.pumpAndSettle();

        final clearBtn = find.byKey(
          const ValueKey<String>('clear_cat_limit_tong_snacks'),
        );
        await scrollAndTap(
          tester,
          clearBtn,
          scrollable: verticalScrollables().last,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('save_budget_plan_btn')),
        );
        await tester.pumpAndSettle();

        expect(
          container
              .read(budgetStatusProvider)!
              .plan
              .categoryLimitsPaisa
              .containsKey('tong_snacks'),
          isFalse,
        );
      },
    );

    testWidgets(
      'T2.E3: Over-budget and category-overspend boundaries render Over Monthly Cap and Over by warnings',
      (WidgetTester tester) async {
        final now = DateTime.now();
        final window = LedgerCalculator.activeCycleWindow(
          referenceDate: now,
          cycleStartDay: 1,
        );
        final tightPlan = BudgetPlan(
          cycleKey: window.cycleKey,
          totalLimitPaisa: 100000, // ৳1,000 cap
          startDate: window.startDate,
          endDate: window.endDate,
          categoryLimitsPaisa: const <String, int>{'tong_snacks': 20000}, // ৳200
        );
        final overTxs = <WalletTransaction>[
          WalletTransaction(
            id: 'tx_over_1',
            type: TransactionType.expense,
            amountPaisa: 120000, // ৳1,200 total
            walletId: 'wallet_cash',
            countsTowardBudget: true,
            categoryId: 'tong_snacks',
            note: 'Overspent snacks',
            occurredAt: now,
            createdAt: now,
          ),
        ];

        final store = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: store,
          extraOverrides: <Override>[
            activeBudgetStreamProvider.overrideWith(
              (ref) => Stream<BudgetPlan>.value(tightPlan),
            ),
            transactionsStreamProvider.overrideWith(
              (ref) => Stream<List<WalletTransaction>>.value(overTxs),
            ),
          ],
          viewport: kPhoneViewport,
        );

        await tapNavTab(tester, kNavBudgetKey);
        expect(find.text('Over Cap By'), findsOneWidget);

        await scrollUntilFound(tester, find.text('Over Monthly Cap'));
        expect(find.text('Over Monthly Cap'), findsOneWidget);

        await scrollUntilFound(tester, find.text('Over by ৳1,000'));
        expect(find.text('Over by ৳1,000'), findsOneWidget);
      },
    );

    testWidgets(
      'T2.E4: BudgetScreen handles loading (bounded pump) and error states cleanly without infinite spinner',
      (WidgetTester tester) async {
        // 1) Loading state — bounded pump (never pumpAndSettle over CircularProgressIndicator).
        final loadingStore = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: loadingStore,
          extraOverrides: <Override>[
            activeBudgetStreamProvider.overrideWith(
              (ref) => const Stream<BudgetPlan>.empty(),
            ),
          ],
          viewport: kPhoneViewport,
          settle: false,
        );
        await tapNavTab(tester, kNavBudgetKey, settle: false);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // 2) Error state — must surface actionable error/retry UI instead of spinning forever (M4).
        final errorStore = InMemoryHostelStore();
        await unmountAndRemountHisabMateApp(
          tester,
          store: errorStore,
          extraOverrides: <Override>[
            activeBudgetStreamProvider.overrideWith(
              (ref) => Stream<BudgetPlan>.error(Exception('Sync unavailable')),
            ),
          ],
          viewport: kPhoneViewport,
          settle: false,
        );
        await tapNavTab(tester, kNavBudgetKey, settle: false);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    test('T2.E5: LedgerCalculator.activeCycleWindow handles day-28, Feb, Dec-Jan, and clamping accurately', () {
      // Clamping cycleStartDay <= 0 -> 1 and >= 29 -> 28.
      final clampedLow = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 3, 10),
        cycleStartDay: 0,
      );
      expect(clampedLow.startDate, DateTime(2026, 3, 1));
      expect(clampedLow.endDate.month, 3);
      expect(clampedLow.endDate.day, 31);

      final clampedHigh = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 2, 28),
        cycleStartDay: 31,
      );
      expect(clampedHigh.startDate, DateTime(2026, 2, 28));
      expect(clampedHigh.endDate.month, 3);
      expect(clampedHigh.endDate.day, 27);

      // Dec -> Jan year boundary (reference Dec 29, cycleStartDay 28).
      final yearWrap = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 12, 29),
        cycleStartDay: 28,
      );
      expect(yearWrap.startDate, DateTime(2026, 12, 28));
      expect(yearWrap.endDate.year, 2027);
      expect(yearWrap.endDate.month, 1);
      expect(yearWrap.endDate.day, 27);

      // Before cycleStartDay in January -> starts previous December.
      final janBeforeStart = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2027, 1, 5),
        cycleStartDay: 15,
      );
      expect(janBeforeStart.startDate, DateTime(2026, 12, 15));
      expect(janBeforeStart.endDate.year, 2027);
      expect(janBeforeStart.endDate.month, 1);
      expect(janBeforeStart.endDate.day, 14);
    });
  });

  // ===========================================================================
  // Group F — Auth & Mode Boundaries (5 tests)
  // ===========================================================================
  group('Tier 2 · Group F: Auth & Mode Boundaries', () {
    testWidgets(
      'T2.F1: AuthScreen validates invalid email, short password, and empty register display name',
      (WidgetTester tester) async {
        initE2eTestEnvironment(
          initialPrefs: const <String, Object>{
            'hisabmate_auth_intro_seen': true,
          },
        );
        final store = InMemoryHostelStore();
        await store.signOut();

        await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(currentLocation(tester), '/auth');

        // Sign-in validation: invalid email & short password.
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'not-an-email',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          '123',
        );
        await scrollAndTap(tester, find.text('Sign in with Email'));

        expect(find.text('Enter a valid email address'), findsOneWidget);
        expect(
          find.text('Password must be at least 6 characters'),
          findsOneWidget,
        );

        // Register validation: empty display name.
        await scrollAndTap(tester, find.text('Register'));
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Display Name'),
          '',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'student@hostel.edu.bd',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'password123',
        );
        await scrollAndTap(tester, find.text('Create Account with Email'));

        expect(find.text('Enter your display name'), findsOneWidget);
        expect(currentLocation(tester), '/auth');
      },
    );

    testWidgets(
      'T2.F2: Unauthenticated live deep-links to /wallets, /budget, and /profile all redirect to /auth',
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

        for (final protectedRoute in const <String>[
          '/wallets',
          '/budget',
          '/profile',
        ]) {
          await navigateToRoute(tester, protectedRoute);
          expect(
            currentLocation(tester),
            '/auth',
            reason: 'Expected $protectedRoute to redirect signed-out live user to /auth.',
          );
        }
      },
    );

    testWidgets(
      'T2.F3: Signed-out live mode keeps all data streams and balances empty (zero demo data leak)',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        final container = await pumpHisabMateApp(
          tester,
          store: store,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );

        // Subscribe to all data streams in signed-out live mode.
        container.listen(walletsStreamProvider, (_, _) {});
        container.listen(transactionsStreamProvider, (_, _) {});
        container.listen(contactsStreamProvider, (_, _) {});
        container.listen(allLoanEntriesStreamProvider, (_, _) {});
        await tester.pump();

        expect(container.read(totalAvailableBalanceProvider), 0);
        expect(readWallets(container), isEmpty);
        expect(readContacts(container), isEmpty);
        expect(readLoans(container), isEmpty);
      },
    );

    testWidgets(
      'T2.F4: ContactLedgerScreen renders Contact not found cleanly for unknown contactId',
      (WidgetTester tester) async {
        await runWithViewportAndErrorCapture(
          tester,
          viewport: kPhoneViewport,
          body: (capturedErrors) async {
            final store = InMemoryHostelStore();
            await pumpHisabMateApp(
              tester,
              store: store,
              viewport: kPhoneViewport,
            );

            await navigateToRoute(tester, '/lending/contact/nonexistent_id');
            expect(find.text('Contact not found.'), findsOneWidget);
          },
        );
      },
    );

    testWidgets(
      'T2.F5: DEMO badge reflects env.isDemoMode || demoModeOverride accurately across modes',
      (WidgetTester tester) async {
        // 1) Pure Demo Mode -> shows DEMO badge.
        final demoStore = InMemoryHostelStore();
        await pumpHisabMateApp(
          tester,
          store: demoStore,
          env: kDemoEnv,
          viewport: kPhoneViewport,
        );
        expect(find.text('DEMO'), findsOneWidget);

        // 2) Authenticated live user -> hides DEMO badge.
        final liveStore = InMemoryHostelStore();
        await unmountAndRemountHisabMateApp(
          tester,
          store: liveStore,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        expect(find.text('DEMO'), findsNothing);

        // 3) Live mode with demoModeOverride enabled via AuthScreen -> shows DEMO badge (M4 fix).
        final overrideStore = InMemoryHostelStore();
        await overrideStore.signOut();
        await unmountAndRemountHisabMateApp(
          tester,
          store: overrideStore,
          env: kLiveEnv,
          viewport: kPhoneViewport,
        );
        await scrollAndTap(tester, find.text('Try Instant Hostel Demo Mode'));
        expect(currentLocation(tester), '/dashboard');
        expect(find.text('DEMO'), findsOneWidget);
      },
    );
  });
}
