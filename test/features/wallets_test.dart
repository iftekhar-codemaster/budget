import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/widgets/wallet_brand_card.dart';

void main() {
  Widget buildTestApp(
    InMemoryHostelStore store, {
    ThemeMode themeMode = ThemeMode.dark,
    List<Wallet>? overrideWallets,
  }) {
    return ProviderScope(
      overrides: [
        inMemoryStoreProvider.overrideWithValue(store),
        if (overrideWallets != null)
          walletsStreamProvider.overrideWith(
            (ref) => Stream.value(overrideWallets),
          ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        home: const WalletsScreen(),
      ),
    );
  }

  Finder cardTextFinder(String text) {
    return find.descendant(
      of: find.byType(WalletBrandCard),
      matching: find.text(text),
    );
  }

  testWidgets(
    'WalletsScreen scopes wallet card labels cleanly, exposes compact Quick Log icon without visible text, and creates custom wallet',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store, themeMode: ThemeMode.light));
      await tester.pumpAndSettle();

      // Wallet cards render with explicit ValueKeys and scoped labels.
      expect(find.byKey(const ValueKey('wallet_card_wallet_cash')), findsOneWidget);
      expect(find.byKey(const ValueKey('wallet_card_wallet_bkash')), findsOneWidget);
      expect(find.byKey(const ValueKey('wallet_card_wallet_nagad')), findsOneWidget);
      expect(cardTextFinder('Hand Cash'), findsOneWidget);
      expect(cardTextFinder('bKash'), findsOneWidget);
      expect(cardTextFinder('Nagad'), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);

      // Compact Quick-Log icon button has tooltip without visible 'Quick Log' text.
      expect(find.byTooltip('Quick Log'), findsOneWidget);
      expect(find.text('Quick Log'), findsNothing);

      // Scroll to + Create Custom Wallet button and tap it.
      final createBtn = find.text('+ Create Custom Wallet');
      await tester.scrollUntilVisible(
        createBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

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
        '2000',
      );

      final saveWalletBtn = find.text('Save Wallet');
      await tester.ensureVisible(saveWalletBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveWalletBtn);
      await tester.pumpAndSettle();

      expect(find.text('Create Custom Wallet'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Total Available Balance'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('৳4,910'), findsOneWidget);

      await tester.scrollUntilVisible(
        cardTextFinder('Tuition Savings'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(cardTextFinder('Tuition Savings'), findsOneWidget);
      expect(cardTextFinder('৳2,000'), findsOneWidget);
    },
  );

  testWidgets(
    'WalletsScreen Quick Log AppBar icon opens QuickLogSheet',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Quick Log'));
      await tester.pumpAndSettle();

      expect(find.text('Amount (৳ Tk)'), findsOneWidget);
      expect(find.text('1-on-1 Loan'), findsOneWidget);
    },
  );

  testWidgets(
    'WalletSwapModule computes exact MAX principal with 1.85%/1.25% fee, swaps direction, toggles fee-split, validates zero/overdraft, and confirms via tap & slide',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store, themeMode: ThemeMode.light));
      await tester.pumpAndSettle();

      final swapModule = find.byKey(const ValueKey('wallet_swap_module'));
      await tester.scrollUntilVisible(
        swapModule,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(swapModule, findsOneWidget);

      // Default: From bKash (৳1,850), To Hand Cash (৳640), Amount 1000 -> 1.85% = 18.50.
      expect(find.text('1.85% Cash-Out'), findsOneWidget);
      expect(find.text('+৳1,000'), findsOneWidget);
      expect(find.text('৳1,018.50'), findsOneWidget);

      // Tap MAX pill -> exact integer paisa principal (185000 * 10000 ~/ 10185 = 181639 => 1816.39 + 33.60 = 1849.99).
      await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_amount_field'))).controller?.text,
        '1816.39',
      );
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_fee_field'))).controller?.text,
        '33.60',
      );
      expect(find.text('৳1,849.99'), findsOneWidget);

      // Toggle ৳0 Fee -> MAX fills full ৳1,850 with ৳0 fee.
      await tester.tap(find.byKey(const ValueKey('swap_zero_fee_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_amount_field'))).controller?.text,
        '1850',
      );
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_fee_field'))).controller?.text,
        '0',
      );

      // Re-enable Track fee in budget and switch From to Nagad (৳420) -> 1.25% rate.
      await tester.tap(find.byKey(const ValueKey('swap_track_fee_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_from_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_from_option_wallet_nagad')));
      await tester.pumpAndSettle();

      expect(find.text('1.25% Cash-Out'), findsOneWidget);
      // Current amount 1850 exceeds Nagad balance ৳420 -> inline overdraft error blocks confirm.
      expect(find.text('Exceeds Nagad balance (৳420)'), findsOneWidget);

      // Tap MAX on Nagad (42000 paisa -> 41481 principal + 519 fee = 42000).
      await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Exceeds Nagad balance (৳420)'), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_amount_field'))).controller?.text,
        '414.81',
      );
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('swap_fee_field'))).controller?.text,
        '5.19',
      );

      // Zero amount validation blocks submit.
      await tester.enterText(
        find.byKey(const ValueKey('swap_amount_field')),
        '0',
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);

      // Switch back to bKash -> Hand Cash and test center swap toggle button.
      await tester.tap(find.byKey(const ValueKey('swap_from_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_from_option_wallet_bkash')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('swap_toggle_btn')));
      await tester.pumpAndSettle();
      // Now From = Hand Cash, To = bKash (no Cash-Out fee).
      expect(find.text('1.85% Cash-Out'), findsNothing);

      // Swap back to bKash -> Hand Cash, enter 1000, and confirm via horizontal slide.
      await tester.tap(find.byKey(const ValueKey('swap_toggle_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('swap_amount_field')),
        '1000',
      );
      await tester.pumpAndSettle();

      final confirmPill = find.byKey(const ValueKey('swap_confirm_pill'));
      await tester.ensureVisible(confirmPill);
      await tester.pumpAndSettle();
      await tester.drag(confirmPill, const Offset(260, 0));
      await tester.pumpAndSettle();

      // Verify toast + updated balances (scroll up so lazily built WalletBrandCards are visible).
      expect(find.text('Transferred ৳1,000 (bKash -> Hand Cash)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wallet_card_wallet_bkash')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(cardTextFinder('৳831.50'), findsOneWidget);
      expect(cardTextFinder('৳1,640'), findsOneWidget);

      // Now scroll back to WalletSwapModule and tap-to-confirm a ৳100 transfer from Hand Cash -> Nagad with ৳0 fee.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('swap_from_selector')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_from_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_from_option_wallet_cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_to_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('swap_to_option_wallet_nagad')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('swap_amount_field')),
        '100',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(confirmPill);
      await tester.pumpAndSettle();
      await tester.tap(confirmPill);
      await tester.pumpAndSettle();

      expect(find.text('Transferred ৳100 (Hand Cash -> Nagad)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wallet_card_wallet_cash')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(cardTextFinder('৳1,540'), findsOneWidget);
      expect(cardTextFinder('৳520'), findsOneWidget);

      final txs = await store.watchTransactions('uid_iftekhar').first;
      final cashOutTransfer = txs.where(
        (t) =>
            t.type == TransactionType.transfer &&
            t.walletId == 'wallet_bkash' &&
            t.toWalletId == 'wallet_cash' &&
            t.amountPaisa == 100000,
      );
      expect(cashOutTransfer.length, 1);
      expect(cashOutTransfer.first.countsTowardBudget, isFalse);

      final cashOutFee = txs.where(
        (t) =>
            t.type == TransactionType.transferFee &&
            t.walletId == 'wallet_bkash' &&
            t.amountPaisa == 1850 &&
            t.note == 'bKash Cash-Out (fee)',
      );
      expect(cashOutFee.length, 1);
      expect(cashOutFee.first.countsTowardBudget, isTrue);

      final zeroFeeTransfers = txs.where(
        (t) =>
            t.type == TransactionType.transfer &&
            t.walletId == 'wallet_cash' &&
            t.toWalletId == 'wallet_nagad' &&
            t.amountPaisa == 10000,
      );
      expect(zeroFeeTransfers.length, 1);
      expect(zeroFeeTransfers.first.countsTowardBudget, isFalse);
    },
  );

  testWidgets(
    'WalletSwapModule shows graceful disabled hint when active wallets < 2',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );
      final singleWallet = <Wallet>[
        Wallet(
          id: 'wallet_cash',
          name: 'Hand Cash',
          type: WalletType.handCash,
          balancePaisa: 64000,
          updatedAt: DateTime(2026, 12, 15),
          isDefault: true,
        ),
      ];

      await tester.pumpWidget(
        buildTestApp(store, overrideWallets: singleWallet),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('wallet_swap_module')), findsOneWidget);
      expect(
        find.text(
          'Add at least two active wallets to cash out or swap between them.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('swap_confirm_pill')), findsNothing);
    },
  );

  testWidgets(
    'bKash -> Hand Cash WalletTransferSheet auto-suggests 1.85% fee, previews live math, updates balances, and logs budget fee',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();

      expect(find.text('Cash-Out & Wallet Transfer'), findsOneWidget);

      expect(find.text('Deduct from bKash: ৳1,018.50'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳1,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳18.50'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer / Cash-Out Amount (৳)'),
        '2000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Deduct from bKash: ৳2,037'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳2,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳37'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer / Cash-Out Amount (৳)'),
        '1000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Deduct from bKash: ৳1,018.50'), findsOneWidget);

      final confirmBtn = find.text('Confirm Transfer (৳1,000)');
      await tester.ensureVisible(confirmBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(cardTextFinder('৳831.50'), findsOneWidget);
      expect(cardTextFinder('৳1,640'), findsOneWidget);

      final txs = await store.watchTransactions('uid_iftekhar').first;
      final newTransfers = txs.where(
        (t) =>
            t.type == TransactionType.transfer &&
            t.walletId == 'wallet_bkash' &&
            t.toWalletId == 'wallet_cash' &&
            t.amountPaisa == 100000,
      );
      expect(newTransfers.length, 1);
      expect(newTransfers.first.countsTowardBudget, isFalse);

      final newFees = txs.where(
        (t) =>
            t.type == TransactionType.transferFee &&
            t.walletId == 'wallet_bkash' &&
            t.amountPaisa == 1850 &&
            t.note == 'bKash Cash-Out (fee)',
      );
      expect(newFees.length, 1);
      expect(newFees.first.countsTowardBudget, isTrue);
    },
  );

  testWidgets(
    'Nagad -> Hand Cash WalletTransferSheet suggests 1.25% fee and ৳0 fee toggle clears fee',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('from_wallet_bkash')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nagad (৳420)').last);
      await tester.pumpAndSettle();

      expect(find.text('Deduct from Nagad: ৳1,012.50'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳1,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳12.50'), findsOneWidget);

      final zeroFeeChip = find.text('৳0 Fee (Free / Send Money)');
      await tester.ensureVisible(zeroFeeChip);
      await tester.pumpAndSettle();
      await tester.tap(zeroFeeChip);
      await tester.pumpAndSettle();

      expect(find.text('Deduct from Nagad: ৳1,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳0'), findsOneWidget);
    },
  );

  testWidgets(
    'Ledger filters by wallet and transaction group cleanly',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Recent Wallet Activity'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(find.text('Hostel dining coupon & lunch'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Monthly allowance from home'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly allowance from home'), findsOneWidget);

      final incomeChip = find.widgetWithText(FilterChip, 'Income');
      await tester.ensureVisible(incomeChip);
      await tester.pumpAndSettle();
      await tester.tap(incomeChip);
      await tester.pumpAndSettle();

      expect(find.text('Monthly allowance from home'), findsOneWidget);
      expect(find.text('Hostel dining coupon & lunch'), findsNothing);

      final cashChip = find.widgetWithText(FilterChip, 'Cash Tx');
      await tester.ensureVisible(cashChip);
      await tester.pumpAndSettle();
      await tester.tap(cashChip);
      await tester.pumpAndSettle();

      expect(find.text('No matching wallet transactions'), findsOneWidget);

      final expensesChip = find.widgetWithText(FilterChip, 'Expenses');
      await tester.ensureVisible(expensesChip);
      await tester.pumpAndSettle();
      await tester.tap(expensesChip);
      await tester.pumpAndSettle();

      expect(find.text('Hostel dining coupon & lunch'), findsOneWidget);
      expect(find.text('Monthly allowance from home'), findsNothing);
    },
  );

  testWidgets(
    'WalletBrandCard + Allowance and + Expense enforce Smart Wallet Coupling',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      // Tap '+ Allowance' on Hand Cash card (৳640).
      await tester.tap(find.text('+ Allowance').first);
      await tester.pumpAndSettle();

      expect(find.text('Add Income / Allowance'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount (৳)'),
        '360',
      );
      await tester.tap(find.text('Save Allowance / Income'));
      await tester.pumpAndSettle();

      expect(cardTextFinder('৳1,000'), findsOneWidget);
      expect(find.text('৳3,270'), findsOneWidget);

      // Tap '+ Expense' on Hand Cash card (৳1,000 -> ৳900).
      await tester.tap(find.text('+ Expense').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Expense Amount (৳)'),
        '100',
      );
      await tester.tap(find.text('Save Expense'));
      await tester.pumpAndSettle();

      expect(cardTextFinder('৳900'), findsOneWidget);
      expect(find.text('৳3,170'), findsOneWidget);

      final txs = await store.watchTransactions('uid_iftekhar').first;
      final addedIncome = txs.where(
        (t) => t.type == TransactionType.income && t.amountPaisa == 36000,
      );
      expect(addedIncome.length, 1);
      expect(addedIncome.first.countsTowardBudget, isFalse);

      final addedExpense = txs.where(
        (t) => t.type == TransactionType.expense && t.amountPaisa == 10000,
      );
      expect(addedExpense.length, 1);
      expect(addedExpense.first.countsTowardBudget, isTrue);
    },
  );

  testWidgets(
    'WalletTransferSheet blocks negative or non-numeric fee input and shows inline error',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();

      final feeField = find.widgetWithText(
        TextField,
        'Cash-Out / Transfer Fee (৳)',
      );
      final confirmText = find.text('Confirm Transfer (৳1,000)');

      for (final invalidFee in ['-10', 'abc']) {
        await tester.enterText(feeField, invalidFee);
        await tester.pumpAndSettle();

        expect(find.text('Enter a valid non-negative fee'), findsOneWidget);
        final confirmBtn = tester.widget<ButtonStyleButton>(
          find.ancestor(
            of: confirmText,
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          ),
        );
        expect(confirmBtn.onPressed, isNull);

        await tester.ensureVisible(confirmText);
        await tester.pumpAndSettle();
        await tester.tap(confirmText);
        await tester.pumpAndSettle();
        expect(find.text('Cash-Out & Wallet Transfer'), findsOneWidget);
      }

      await tester.enterText(feeField, '15');
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid non-negative fee'), findsNothing);
      final validConfirmBtn = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: confirmText,
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(validConfirmBtn.onPressed, isNotNull);
    },
  );

  for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'WalletsScreen renders with zero RenderFlex overflow at 360x800 in ${themeMode.name} mode',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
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
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(buildTestApp(store, themeMode: themeMode));
          await tester.pumpAndSettle();

          final scrollable = find.byType(Scrollable).first;
          await tester.drag(scrollable, const Offset(0, -450));
          await tester.pumpAndSettle();
          await tester.drag(scrollable, const Offset(0, -450));
          await tester.pumpAndSettle();
          await tester.drag(scrollable, const Offset(0, 900));
          await tester.pumpAndSettle();

          expect(
            capturedErrors,
            isEmpty,
            reason: capturedErrors.map((e) => e.exceptionAsString()).join('\n'),
          );
        } finally {
          FlutterError.onError = previousOnError;
        }
      },
    );
  }
}
