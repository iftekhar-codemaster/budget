import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';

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
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Pabo ৳500'), findsOneWidget);

    // Navigate to 1-on-1 Khata tab (shows pending Counterparty Resolution & Rakib)
    await tester.tap(find.text('Khata'));
    await tester.pumpAndSettle();
    expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

    // Navigate to Wallets tab
    await tester.tap(find.text('Wallets'));
    await tester.pumpAndSettle();
    expect(find.text('bKash'), findsOneWidget);
    expect(find.text('Hand Cash'), findsOneWidget);

    // Navigate to Budget tab
    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Budget & Spending'), findsOneWidget);
  });
}
