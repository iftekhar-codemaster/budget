import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hisab_mate/core/theme/app_colors.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/lending/presentation/lending_screen.dart';

void main() {
  group('M3 Lending & 1-on-1 Khata', () {
    testWidgets(
      'LendingScreen shows Pabo/Debo stat cards, obsidian Net Position pill, pill filters, Synced/Local badges, Quick Log icon, search, and pin toggle',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const LendingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);
        expect(find.text('Total Pabo'), findsOneWidget);
        expect(find.text('Total Debo'), findsOneWidget);
        expect(find.text('Net Position'), findsOneWidget);
        expect(find.text('৳500'), findsWidgets);
        expect(find.text('৳80'), findsOneWidget);
        expect(find.text('+৳420'), findsOneWidget);

        // Obsidian Net Position pill uses #141519 background
        final netPill = tester.widget<Container>(
          find.byKey(const ValueKey<String>('net_position_pill')),
        );
        final netBox = netPill.decoration! as BoxDecoration;
        expect(netBox.color, AppColors.obsidian);

        // Compact Quick-Log icon button exists with tooltip and NO visible 'Quick Log' text
        expect(find.byTooltip('Quick Log'), findsOneWidget);
        expect(find.text('Quick Log'), findsNothing);

        // All 5 filter pills render
        for (final label in ['All', 'Pabo', 'Debo', 'Synced', 'Offline']) {
          expect(find.text(label), findsOneWidget);
        }

        // Synced & Local badges render in contact cards
        await tester.scrollUntilVisible(
          find.text('Rakib'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Synced'), findsWidgets);
        await tester.scrollUntilVisible(
          find.text('Tong Mama (Gate-2)'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Local'), findsWidgets);

        // Filter to Pabo -> shows Rakib, hides Tanvir
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('filter_pabo')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_pabo')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Rakib'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Rakib'), findsOneWidget);
        expect(find.text('Tanvir'), findsNothing);

        // Filter to Debo -> shows Tanvir, hides Rakib
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('filter_debo')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_debo')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Tanvir'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Tanvir'), findsOneWidget);
        expect(find.text('Rakib'), findsNothing);

        // Filter to Synced -> shows Rakib, hides Tong Mama
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('filter_synced')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_synced')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Rakib'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Rakib'), findsOneWidget);
        expect(find.text('Tong Mama (Gate-2)'), findsNothing);

        // Filter to Offline -> shows Tong Mama, hides Rakib
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('filter_offline')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_offline')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Tong Mama (Gate-2)'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Tong Mama (Gate-2)'), findsOneWidget);
        expect(find.text('Rakib'), findsNothing);

        // Scroll back up, filter to All, and search by Rakib's short code HM304B
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('filter_all')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('filter_all')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(TextField),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(find.byType(TextField), 'HM304B');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Rakib'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Rakib'), findsOneWidget);
        expect(find.text('Tong Mama (Gate-2)'), findsNothing);

        // Clear search and toggle pin on Rakib (first Unpin icon)
        await tester.ensureVisible(find.byTooltip('Clear search'));
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Rakib'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final unpinBtn = find.byTooltip('Unpin contact').first;
        await tester.tap(unpinBtn);
        await tester.pumpAndSettle();

        final contacts = await store
            .watchContacts(HostelSeedData.demoUser.uid)
            .first;
        final pinnedCount = contacts.where((c) => c.isPinned).length;
        // Seed starts with 5 pinned contacts (Rakib, Tanvir, Sakib, Mehedi, Tong Mama).
        expect(pinnedCount, 4);

        // Verify Quick Log icon button opens QuickLogSheet
        await tester.tap(find.byTooltip('Quick Log'));
        await tester.pumpAndSettle();
        expect(find.text('1-on-1 Loan'), findsOneWidget);
      },
    );

    testWidgets(
      'Partial repayment (৳500 -> ৳300) into chosen wallet updates khata & wallet without touching budget, and UNDO reverses it',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final initialTxs = await store
            .watchTransactions(HostelSeedData.demoUser.uid)
            .first;
        final initialBudgetSpent = initialTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ContactLedgerScreen(contactId: 'c_rakib'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rakib'), findsOneWidget);
        expect(find.text('৳500'), findsOneWidget);

        // Open Partial / Full Settle-Up sheet
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();

        // Enter partial repayment ৳200
        await tester.enterText(find.byType(TextField).first, '200');
        await tester.pumpAndSettle();

        // Select bKash wallet from dropdown
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('bKash (৳1,850)').last);
        await tester.pumpAndSettle();

        // Confirm partial repayment
        await tester.tap(find.text('Confirm Partial Repayment'));
        await tester.pumpAndSettle();

        // Net balance on Rakib drops from ৳500 to ৳300 and UNDO toast appears
        expect(find.text('৳300'), findsOneWidget);
        expect(find.text('Received ৳200 from Rakib'), findsOneWidget);
        expect(find.text('UNDO'), findsOneWidget);

        // bKash wallet increased by ৳200 (1850 -> 2050)
        final wallets = await store
            .watchWallets(HostelSeedData.demoUser.uid)
            .first;
        final bkash = wallets.firstWhere((w) => w.id == 'wallet_bkash');
        expect(bkash.balancePaisa, Money.fromTaka(2050));

        // Budget spent did NOT change (Smart Wallet Coupling Law)
        final afterTxs = await store
            .watchTransactions(HostelSeedData.demoUser.uid)
            .first;
        final afterBudgetSpent = afterTxs
            .where((t) => t.countsTowardBudget)
            .fold<int>(0, (sum, t) => sum + t.amountPaisa);
        expect(afterBudgetSpent, initialBudgetSpent);

        // Tap UNDO -> restores khata to ৳500 and bKash to ৳1,850
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();

        expect(find.text('৳500'), findsOneWidget);
        final revertedWallets = await store
            .watchWallets(HostelSeedData.demoUser.uid)
            .first;
        final revertedBkash = revertedWallets.firstWhere(
          (w) => w.id == 'wallet_bkash',
        );
        expect(revertedBkash.balancePaisa, Money.fromTaka(1850));

        final revertedTxs = await store
            .watchTransactions(HostelSeedData.demoUser.uid)
            .first;
        expect(revertedTxs.length, initialTxs.length);
      },
    );

    testWidgets(
      'Counterparty Resolution applies chosen wallet (bKash) on Tanvir pending ৳50 entry',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const LendingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Synced from Tanvir: ৳50'),
          findsOneWidget,
        );

        // Select bKash in the wallet dropdown on CounterpartyResolutionCard
        await tester.tap(find.textContaining('Hand Cash (৳640)').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('bKash (৳1,850)').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ ৳50 to bKash'));
        await tester.pumpAndSettle();

        // Pending prompt disappears
        expect(find.textContaining('Synced from Tanvir: ৳50'), findsNothing);

        // bKash increased by ৳50 (1850 -> 1900)
        final wallets = await store
            .watchWallets(HostelSeedData.demoUser.uid)
            .first;
        final bkash = wallets.firstWhere((w) => w.id == 'wallet_bkash');
        expect(bkash.balancePaisa, Money.fromTaka(1900));
      },
    );

    testWidgets(
      'Counterparty Resolution logs chosen expense category without changing wallets',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final beforeTotal = LedgerCalculator.totalAvailableWalletsPaisa(
          await store.watchWallets(HostelSeedData.demoUser.uid).first,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const LendingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pick 'Meal & Dining' in category dropdown
        await tester.tap(find.text('Tea & Snacks (Tong)').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Meal & Dining').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Log Expense'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Synced from Tanvir: ৳50'), findsNothing);

        final afterTotal = LedgerCalculator.totalAvailableWalletsPaisa(
          await store.watchWallets(HostelSeedData.demoUser.uid).first,
        );
        expect(afterTotal, beforeTotal);

        final txs = await store
            .watchTransactions(HostelSeedData.demoUser.uid)
            .first;
        final logged = txs.firstWhere(
          (t) => t.linkedLoanEntryId == 'seed_tanvir_pending',
        );
        expect(logged.type, TransactionType.expense);
        expect(logged.categoryId, 'meal_dining');
        expect(logged.countsTowardBudget, isTrue);
        expect(logged.amountPaisa, Money.fromTaka(50));
      },
    );

    testWidgets(
      'Flagging dispute displays Disputed badge & reason, and receipt preview modal renders with Copy Text toast',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ContactLedgerScreen(contactId: 'c_rakib'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open overflow menu on first entry and flag dispute
        await tester.tap(find.byTooltip('Entry actions').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Flag Mistake / Dispute'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'Wrong tea count');
        await tester.tap(find.text('Flag Dispute'));
        await tester.pumpAndSettle();

        expect(find.text('Disputed'), findsOneWidget);
        expect(find.text('Dispute reason: Wrong tea count'), findsOneWidget);

        // Open WhatsApp / Messenger Receipt Preview modal
        await tester.tap(
          find.byTooltip('WhatsApp / Messenger Receipt Preview'),
        );
        await tester.pumpAndSettle();

        expect(find.text('WhatsApp / Messenger Receipt'), findsOneWidget);
        expect(find.textContaining('HisabMate Ledger Summary'), findsOneWidget);
        expect(find.text('Copy Text'), findsOneWidget);
        expect(find.text('Share via WhatsApp / Apps'), findsOneWidget);

        // Copy Text closes sheet and shows AppToast
        await tester.tap(find.text('Copy Text'));
        await tester.pumpAndSettle();
        expect(find.text('Receipt copied to clipboard'), findsOneWidget);

        // Soft-delete the latest ৳50 entry
        await tester.tap(find.byTooltip('Entry actions').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete Entry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        // Rakib's net balance drops from ৳500 to ৳450
        expect(find.text('৳450'), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile 360x800 layout renders LendingScreen and ContactLedgerScreen in Light & Dark modes with zero RenderFlex overflows',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in [AppTheme.light, AppTheme.dark]) {
          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );

            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey<String>('lending_${theme.brightness.name}'),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(theme: theme, home: const LendingScreen()),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);
            expect(find.textContaining('Synced from Tanvir: ৳50'), findsOneWidget);

            final listView = tester.widget<ListView>(find.byType(ListView));
            expect(
              (listView.padding! as EdgeInsets).bottom,
              greaterThanOrEqualTo(112),
            );

            // Scroll through the LendingScreen list so all contact cards build at 360x800
            await tester.scrollUntilVisible(
              find.text('Tong Mama (Gate-2)'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            expect(find.text('Tong Mama (Gate-2)'), findsOneWidget);

            // Also check ContactLedgerScreen (Tanvir with pending card + Settle Up + Receipt) at 360x800
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey<String>('ledger_${theme.brightness.name}'),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  theme: theme,
                  home: const ContactLedgerScreen(contactId: 'c_tanvir'),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Tanvir'), findsOneWidget);
            await tester.tap(find.text('Settle Up'));
            await tester.pumpAndSettle();
            expect(find.text('Confirm Full Settlement'), findsOneWidget);
          } finally {
            FlutterError.onError = prevOnError;
          }
          expect(
            errors,
            isEmpty,
            reason:
                'Overflow/layout errors at 360x800: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        }
      },
    );
  });
}
