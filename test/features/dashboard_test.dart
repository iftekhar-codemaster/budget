import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/net_worth_hero_card.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart';

void main() {
  testWidgets(
    '2-tap roommate lending updates Rakib Pabo from ৳500 to ৳550 and UNDO reverts to ৳500',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Hero shows initial Available Now, per-wallet pills, Pabo, and Effective Money.
      expect(find.byType(NetWorthHeroCard), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
      expect(find.text('bKash: ৳1,850'), findsOneWidget);
      expect(find.text('Nagad: ৳420'), findsOneWidget);
      expect(find.text('৳500'), findsOneWidget);
      expect(find.text('৳3,330'), findsOneWidget);

      // Tap Rakib inside TwoTapRoommateBar (default ৳50 from Hand Cash).
      final rakibChip = find.descendant(
        of: find.byType(TwoTapRoommateBar),
        matching: find.text('Rakib'),
      );
      expect(rakibChip, findsOneWidget);
      await tester.tap(rakibChip);
      await tester.pumpAndSettle();

      // SnackBar appears with UNDO, Hero Pabo -> ৳550, Hand Cash -> ৳590.
      expect(find.text('Lent ৳50 to Rakib'), findsOneWidget);
      expect(find.text('UNDO'), findsOneWidget);
      expect(find.text('৳550'), findsOneWidget);
      expect(find.text('Hand Cash: ৳590'), findsOneWidget);
      expect(find.text('৳2,860'), findsOneWidget);

      // Scroll down to verify Rakib's balance card shows Pabo ৳550.
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Pabo ৳550'), findsOneWidget);

      // Tap UNDO on the SnackBar -> Rakib's Pabo reverts to ৳500.
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Pabo ৳500'), findsOneWidget);

      // Scroll back up to verify Hero Pabo reverted to ৳500.
      await tester.drag(find.byType(ListView).first, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('৳500'), findsOneWidget);
    },
  );

  testWidgets(
    '2-tap preset chip ৳40 and bKash wallet toggle deducts from bKash',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Select ৳40 chip and bKash toggle in TwoTapRoommateBar.
      await tester.tap(
        find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('৳40'),
        ),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('bKash'),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Tanvir in TwoTapRoommateBar.
      await tester.tap(
        find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('Tanvir'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lent ৳40 to Tanvir'), findsOneWidget);
      expect(find.text('bKash: ৳1,810'), findsOneWidget);
    },
  );

  testWidgets(
    'Quick-Log modal switches across 3 modes and fills hostel note chip',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Quick-Log bottom sheet.
      await tester.tap(find.text('Quick Log'));
      await tester.pumpAndSettle();

      expect(find.text('1-on-1 Loan'), findsOneWidget);
      expect(find.text('My Expense'), findsOneWidget);
      expect(find.text('Repayment'), findsOneWidget);
      expect(find.text('I Lent (Pabo)'), findsOneWidget);

      // Tap "Tong tea" hostel note chip and verify TextField populates.
      await tester.tap(find.text('Tong tea'));
      await tester.pumpAndSettle();
      final noteField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Tong tea'),
      );
      expect(noteField.controller?.text, 'Tong tea');

      // Switch to My Expense mode and save ৳50 expense.
      await tester.tap(find.text('My Expense'));
      await tester.pumpAndSettle();
      expect(find.text('Category'), findsOneWidget);
      await tester.ensureVisible(find.text('Save ৳50'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save ৳50'));
      await tester.pumpAndSettle();

      // Hand Cash decreased by ৳50 (640 -> 590) and Recent Activity shows Tong tea.
      expect(find.text('Hand Cash: ৳590'), findsOneWidget);

      // Re-open Quick-Log and switch to Repayment mode -> Friend Paid Me.
      await tester.tap(find.text('Quick Log'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repayment'));
      await tester.pumpAndSettle();
      expect(find.text('I Paid Back'), findsOneWidget);
      expect(find.text('Friend Paid Me'), findsOneWidget);

      await tester.tap(find.text('Friend Paid Me'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save ৳50'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save ৳50'));
      await tester.pumpAndSettle();

      // Rakib was first contact -> his Pabo drops from ৳500 to ৳450.
      expect(find.text('৳450'), findsOneWidget);
    },
  );

  testWidgets(
    'Quick-Log modal rejects 0, negative, non-numeric, and empty amounts without submitting',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Quick Log'));
      await tester.pumpAndSettle();

      final amountFieldFinder = find.widgetWithText(TextField, 'Amount (৳ Tk)');

      for (final invalidInput in const ['0', '-50', 'abc', '']) {
        await tester.enterText(amountFieldFinder, invalidInput);
        await tester.pumpAndSettle();

        expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);
        expect(find.text('Enter valid amount'), findsOneWidget);

        await tester.ensureVisible(find.text('Enter valid amount'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enter valid amount'));
        await tester.pumpAndSettle();

        // Modal remains open and balances remain unchanged.
        expect(find.text('1-on-1 Loan'), findsOneWidget);
      }

      // Close modal and verify Rakib's Pabo and Hand Cash were untouched.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('৳500'), findsOneWidget);
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen renders with zero RenderFlex overflow at 360x800',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HisabMate'), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);
      expect(find.text('Pabo (To Receive)'), findsOneWidget);
      expect(find.text('৳500'), findsOneWidget);
    },
  );
}
