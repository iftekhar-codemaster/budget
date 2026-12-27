import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/features/wallets/presentation/widgets/wallet_brand_card.dart';

void main() {
  testWidgets('HisabMateApp renders Hostel Demo overview, scrolls to Rakib ৳500, and navigates across tabs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: HisabMateApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Top Hero displays HisabMate, Available Money (640 + 1850 + 420 = ৳2,910), and Pabo ৳500!
    expect(find.text('HisabMate'), findsOneWidget);
    expect(find.text('৳2,910'), findsOneWidget);
    expect(find.text('Pabo (To Receive)'), findsOneWidget);
    expect(find.text('৳500'), findsOneWidget);

    // Scroll ListView down to reveal Active Roommate Balances -> Rakib's Pabo ৳500
    await tester.scrollUntilVisible(
      find.text('Pabo ৳500'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Pabo ৳500'), findsOneWidget);

    // Navigate to 1-on-1 Khata tab (inactive floating-pill tabs use Tooltip / ValueKey)
    await tester.tap(find.byTooltip('Khata'));
    await tester.pumpAndSettle();
    expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

    // Navigate to Wallets tab (scope brand card labels to WalletBrandCard)
    await tester.tap(find.byTooltip('Wallets'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(WalletBrandCard),
        matching: find.text('bKash'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WalletBrandCard),
        matching: find.text('Hand Cash'),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('wallet_swap_module')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('wallet_swap_module')), findsOneWidget);

    // Navigate to Budget tab
    await tester.tap(find.byTooltip('Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Budget & Spending'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Category Spending Mix'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Category Spending Mix'), findsOneWidget);
  });

  testWidgets(
    'End-to-end 4-tab navigation (Home -> Khata -> Wallets -> Budget) and bottom-sheet flows',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: HisabMateApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Home: open Quick Log bottom sheet from notched hero button and dismiss
      await tester.tap(find.text('Quick Log'));
      await tester.pumpAndSettle();
      expect(find.text('Amount (৳ Tk)'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Amount (৳ Tk)'), findsNothing);

      // 2. Khata: navigate via tooltip, open Quick Log via AppBar action and dismiss
      await tester.tap(find.byTooltip('Khata'));
      await tester.pumpAndSettle();
      expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);
      await tester.tap(find.byTooltip('Quick Log'));
      await tester.pumpAndSettle();
      expect(find.text('Amount (৳ Tk)'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Amount (৳ Tk)'), findsNothing);

      // 3. Wallets: navigate via tooltip, open WalletTransferSheet and dismiss
      await tester.tap(find.byTooltip('Wallets'));
      await tester.pumpAndSettle();
      expect(find.text('Wallets (Cash / bKash / Nagad)'), findsOneWidget);
      await tester.tap(find.byTooltip('Cash-Out / Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Cash-Out & Wallet Transfer'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Cash-Out & Wallet Transfer'), findsNothing);

      // 4. Budget: navigate via tooltip, open BudgetPlanEditorSheet and dismiss
      await tester.tap(find.byTooltip('Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Monthly Budget & Spending'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit Budget Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Budget & Cycle'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Edit Budget & Cycle'), findsNothing);

      // 5. Return Home via tooltip
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Total balance'), findsOneWidget);
    },
  );
}
