import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/widgets/counterparty_resolution_card.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/features/dashboard/presentation/dashboard_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/net_worth_hero_card.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Stacked balance deck shows apricot peek, indigo hero, notched Quick Log, and 2-tap UNDO + Smart Wallet Coupling',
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

      // Stacked balance deck: apricot peek + indigo hero + notched Quick Log button
      expect(find.byType(NetWorthHeroCard), findsOneWidget);
      expect(find.text('Effective Net '), findsOneWidget);
      expect(find.text('৳3,330'), findsOneWidget);
      expect(find.textContaining('Safe today:'), findsOneWidget);
      expect(find.text('Total balance'), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
      expect(find.text('bKash: ৳1,850'), findsOneWidget);
      expect(find.text('Nagad: ৳420'), findsOneWidget);
      expect(find.text('Pabo (To Receive)'), findsOneWidget);
      expect(find.text('৳500'), findsOneWidget);
      expect(find.text('Debo (To Pay)'), findsOneWidget);
      expect(find.text('৳80'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('hero_quick_log_btn')),
        findsOneWidget,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      );
      final initialSpentPaisa =
          container.read(budgetStatusProvider)!.spentThisCyclePaisa;

      // Scroll to TwoTapRoommateBar and tap Rakib (default ৳50 from Hand Cash)
      await tester.scrollUntilVisible(
        find.byType(TwoTapRoommateBar),
        200,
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

      // AppToast appears with UNDO
      expect(find.text('Lent ৳50 to Rakib'), findsOneWidget);
      expect(find.text('UNDO'), findsOneWidget);

      // Smart Wallet Coupling: loan MUST NOT increase monthlySpentPaisa
      expect(
        container.read(budgetStatusProvider)!.spentThisCyclePaisa,
        initialSpentPaisa,
      );

      // Scroll down to verify Rakib's balance card shows Pabo ৳550
      await tester.scrollUntilVisible(
        find.text('Pabo ৳550'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Pabo ৳550'), findsOneWidget);

      // Tap UNDO on AppToast -> Rakib's Pabo reverts to ৳500
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Pabo ৳500'), findsOneWidget);

      // Scroll back to top and verify Hero balances reverted completely
      await tester.scrollUntilVisible(
        find.text('Total balance'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('৳500'), findsOneWidget);
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
      expect(find.text('৳2,910'), findsOneWidget);
    },
  );

  testWidgets(
    'TwoTapRoommateBar displays 4 presets (৳20, ৳40, ৳50, ৳100) and bKash toggle deducts from bKash',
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

      await tester.scrollUntilVisible(
        find.byType(TwoTapRoommateBar),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TwoTapRoommateBar));
      await tester.pumpAndSettle();

      for (final preset in const ['৳20', '৳40', '৳50', '৳100']) {
        expect(
          find.descendant(
            of: find.byType(TwoTapRoommateBar),
            matching: find.text(preset),
          ),
          findsOneWidget,
        );
      }

      // Select ৳40 chip and bKash toggle in TwoTapRoommateBar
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

      // Tap Tanvir in TwoTapRoommateBar
      await tester.tap(
        find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('Tanvir'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lent ৳40 to Tanvir'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Total balance'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('bKash: ৳1,810'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen renders apricot CounterpartyResolutionCard and resolves 1-tap wallet/expense impact',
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

      // Apricot CounterpartyResolutionCard appears directly on Dashboard
      expect(find.byType(CounterpartyResolutionCard), findsOneWidget);
      expect(find.textContaining('Synced from Tanvir: ৳50'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Log Expense'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      );
      final initialSpentPaisa =
          container.read(budgetStatusProvider)!.spentThisCyclePaisa;

      // Tap Log Expense -> logs ৳50 personal expense, leaves wallets untouched, clears card
      await tester.tap(find.text('Log Expense'));
      await tester.pumpAndSettle();

      expect(find.byType(CounterpartyResolutionCard), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Total balance'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
      expect(
        container.read(budgetStatusProvider)!.spentThisCyclePaisa,
        initialSpentPaisa + 5000,
      );
    },
  );

  testWidgets(
    '4-column white action bar renders and navigates across Lend, Transfer, Scan QR, and Spending',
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

      final actionBar = find.byKey(const ValueKey<String>('dashboard_action_bar'));
      await tester.scrollUntilVisible(
        actionBar,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(actionBar, findsOneWidget);
      for (final label in const ['Lend', 'Transfer', 'Scan QR', 'Spending']) {
        expect(
          find.descendant(of: actionBar, matching: find.text(label)),
          findsOneWidget,
        );
      }

      // Tap Lend -> Khata
      await tester.ensureVisible(
        find.descendant(of: actionBar, matching: find.text('Lend')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: actionBar, matching: find.text('Lend')));
      await tester.pumpAndSettle();
      expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);

      // Back to Home -> Tap Transfer -> Wallets
      await tester.tap(find.byKey(const ValueKey<String>('nav_home')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: actionBar, matching: find.text('Transfer')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wallets (Cash / bKash / Nagad)'), findsOneWidget);

      // Back to Home -> Tap Spending -> Budget
      await tester.tap(find.byKey(const ValueKey<String>('nav_home')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: actionBar, matching: find.text('Spending')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Monthly Budget & Spending'), findsOneWidget);

      // Back to Home -> Tap Scan QR -> QrScanScreen
      await tester.tap(find.byKey(const ValueKey<String>('nav_home')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: actionBar, matching: find.text('Scan QR')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Scan Roommate QR'), findsOneWidget);
    },
  );

  testWidgets(
    'Notched Quick Log button opens QuickLogSheet and switches across 3 modes',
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

      // Open Quick-Log bottom sheet from notched hero button
      await tester.tap(find.byKey(const ValueKey<String>('hero_quick_log_btn')));
      await tester.pumpAndSettle();

      expect(find.text('1-on-1 Loan'), findsOneWidget);
      expect(find.text('My Expense'), findsOneWidget);
      expect(find.text('Repayment'), findsOneWidget);
      expect(find.text('I Lent (Pabo)'), findsOneWidget);

      // Tap "Tong tea" hostel note chip and verify TextField populates
      await tester.ensureVisible(find.text('Tong tea'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tong tea'));
      await tester.pumpAndSettle();
      final noteField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Tong tea'),
      );
      expect(noteField.controller?.text, 'Tong tea');

      // Switch to My Expense mode and save ৳50 expense
      await tester.ensureVisible(find.text('My Expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My Expense'));
      await tester.pumpAndSettle();
      expect(find.text('Category'), findsOneWidget);
      await tester.ensureVisible(find.text('Save ৳50'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save ৳50'));
      await tester.pumpAndSettle();

      expect(find.text('Hand Cash: ৳590'), findsOneWidget);

      // Re-open Quick-Log and switch to Repayment mode -> Friend Paid Me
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

      // Rakib was first contact -> his Pabo drops from ৳500 to ৳450
      expect(find.text('৳450'), findsOneWidget);
    },
  );

  testWidgets(
    'Quick-Log modal rejects 0, negative, non-numeric, and empty amounts without submitting',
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

        expect(find.text('1-on-1 Loan'), findsOneWidget);
      }

      // Close modal and verify Rakib's Pabo and Hand Cash were untouched
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('৳500'), findsOneWidget);
      expect(find.text('Hand Cash: ৳640'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardScreen renders with zero RenderFlex overflow at 360x800 in Light & Dark modes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<ThemeMode>(themeMode),
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: themeMode,
                home: const DashboardScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('HisabMate'), findsOneWidget);
          expect(find.text('৳2,910'), findsOneWidget);
          expect(find.text('Pabo (To Receive)'), findsOneWidget);
          expect(find.text('৳500'), findsOneWidget);

          // Scroll all the way down to Recent Activity & Weekly Spending
          await tester.scrollUntilVisible(
            find.text('Spending last 7 days'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Spending last 7 days'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason:
              'Overflow/layout errors in ${themeMode.name}: ${errors.map((e) => e.exceptionAsString()).join('\n')}',
        );
      }
    },
  );
}
