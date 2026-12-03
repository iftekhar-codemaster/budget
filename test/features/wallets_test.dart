import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';

void main() {
  Widget buildTestApp(InMemoryHostelStore store) {
    return ProviderScope(
      overrides: [
        inMemoryStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const WalletsScreen(),
      ),
    );
  }

  testWidgets(
    'Creating a custom wallet updates wallets list and total available balance',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      // Collision guard: bare wallet titles appear exactly once on initial render.
      expect(find.text('bKash'), findsOneWidget);
      expect(find.text('Hand Cash'), findsOneWidget);
      expect(find.text('Nagad'), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);

      // Scroll to + Create Custom Wallet button and tap it.
      final createBtn = find.text('+ Create Custom Wallet');
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.ensureVisible(createBtn);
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

      // Scroll back to top to see total balance & cards.
      expect(find.text('Create Custom Wallet'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Total Available Balance'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('৳4,910'), findsOneWidget);

      // Scroll down slightly if needed to verify custom wallet card renders.
      await tester.scrollUntilVisible(
        find.text('Tuition Savings'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Tuition Savings'), findsOneWidget);
      expect(find.text('৳2,000'), findsOneWidget);
    },
  );

  testWidgets(
    'bKash -> Hand Cash transfer auto-suggests 1.85% fee, previews live math, updates balances, and logs budget fee',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      // Open Cash-Out / Transfer sheet from AppBar action.
      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();

      expect(find.text('Cash-Out & Wallet Transfer'), findsOneWidget);

      // Default From is bKash, To is Hand Cash, Amount is 1000 -> auto-suggested fee 18.50.
      expect(find.text('Deduct from bKash: ৳1,018.50'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳1,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳18.50'), findsOneWidget);

      // Update amount to 2000 -> 1.85% = 37 -> verify reactive recalculation.
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer / Cash-Out Amount (৳)'),
        '2000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Deduct from bKash: ৳2,037'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳2,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳37'), findsOneWidget);

      // Set back to 1000 and confirm transfer.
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

      // Verify updated wallet balances:
      // bKash: 1850 - 1018.50 = ৳831.50
      // Hand Cash: 640 + 1000 = ৳1,640
      expect(find.text('৳831.50'), findsOneWidget);
      expect(find.text('৳1,640'), findsOneWidget);

      // Verify repository transactions recorded transfer (non-budget) and transferFee (counts toward budget).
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
    'Nagad -> Hand Cash suggests 1.25% fee and ৳0 fee toggle clears fee',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();

      // Switch From Wallet to Nagad.
      await tester.tap(find.byKey(const ValueKey('from_wallet_bkash')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nagad (৳420)').last);
      await tester.pumpAndSettle();

      expect(find.text('Deduct from Nagad: ৳1,012.50'), findsOneWidget);
      expect(find.text('Add to Hand Cash: +৳1,000'), findsOneWidget);
      expect(find.text('Logged in Budget (Fees): ৳12.50'), findsOneWidget);

      // Toggle ৳0 Fee chip.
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

      // Scroll down to Recent Wallet Activity section.
      await tester.scrollUntilVisible(
        find.text('Recent Wallet Activity'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();

      // Seeded transactions are visible.
      expect(find.text('Hostel dining coupon & lunch'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Monthly allowance from home'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly allowance from home'), findsOneWidget);

      // Filter by Income.
      final incomeChip = find.widgetWithText(FilterChip, 'Income');
      await tester.ensureVisible(incomeChip);
      await tester.pumpAndSettle();
      await tester.tap(incomeChip);
      await tester.pumpAndSettle();

      expect(find.text('Monthly allowance from home'), findsOneWidget);
      expect(find.text('Hostel dining coupon & lunch'), findsNothing);

      // Filter by Cash Tx while Income is active -> empty state.
      final cashChip = find.widgetWithText(FilterChip, 'Cash Tx');
      await tester.ensureVisible(cashChip);
      await tester.pumpAndSettle();
      await tester.tap(cashChip);
      await tester.pumpAndSettle();

      expect(find.text('No matching wallet transactions'), findsOneWidget);

      // Switch to Expenses for Cash Tx -> dining coupon shows.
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
    'WalletBrandCard + Allowance action pre-selects wallet and updates balance',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(
        seedClock: DateTime(2026, 12, 15, 14, 0),
      );

      await tester.pumpWidget(buildTestApp(store));
      await tester.pumpAndSettle();

      // Tap '+ Allowance' on the first card (Hand Cash: ৳640).
      await tester.tap(find.text('+ Allowance').first);
      await tester.pumpAndSettle();

      expect(find.text('Add Income / Allowance'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount (৳)'),
        '360',
      );
      await tester.tap(find.text('Save Allowance / Income'));
      await tester.pumpAndSettle();

      // Hand Cash increases from ৳640 to ৳1,000, total from ৳2,910 to ৳3,270.
      expect(find.text('৳1,000'), findsOneWidget);
      expect(find.text('৳3,270'), findsOneWidget);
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

      // Entering valid fee clears error and re-enables Confirm Transfer.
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
}
