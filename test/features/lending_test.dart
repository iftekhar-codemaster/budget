import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hisab_mate/core/theme/app_colors.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/core/widgets/quick_log_sheet.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/lending/presentation/lending_screen.dart';
import 'package:hisab_mate/features/lending/presentation/widgets/contact_editor_sheet.dart';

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

    testWidgets(
      'LendingScreen edits offline contact, validates inputs, and blocks delete on unsettled contact',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final uid = HostelSeedData.demoUser.uid;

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

        // Filter to Offline to isolate Tong Mama (Gate-2)
        await tester.tap(find.text('Offline'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Tong Mama (Gate-2)'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Tong Mama (Gate-2)'), findsOneWidget);

        // Open Contact options -> Edit Contact
        await tester.tap(find.byTooltip('Contact options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit Contact'));
        await tester.pumpAndSettle();

        // Validation: empty display name + malformed BD phone block submission
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_name_field')),
          '   ',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_phone_field')),
          '12345',
        );
        await tester.ensureVisible(find.text('Save Changes'));
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();
        expect(find.text('Display name is required'), findsOneWidget);
        expect(
          find.text('Enter a valid BD number (e.g. 017XXXXXXXX)'),
          findsOneWidget,
        );

        // Enter valid updates and save
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_name_field')),
          'Tong Mama Gate 3',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_role_field')),
          'Tea Stall',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_phone_field')),
          '+8801811223344',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_nagad_field')),
          '01911223344',
        );
        await tester.ensureVisible(find.text('Save Changes'));
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        expect(find.text('Tong Mama Gate 3'), findsOneWidget);
        final updated = (await store.watchContacts(uid).first)
            .firstWhere((c) => c.id == 'c_tong_mama');
        expect(updated.displayName, 'Tong Mama Gate 3');
        expect(updated.roleTag, 'Tea Stall');
        expect(updated.phoneNormalized, '01811223344');
        expect(updated.nagadNumber, '01911223344');

        // Unsettled Tong Mama (-৳30) -> Delete Contact is disabled with warning + Open Ledger shortcut
        await tester.tap(find.byTooltip('Contact options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete Contact'));
        await tester.pumpAndSettle();

        expect(find.text('Cannot delete yet'), findsOneWidget);
        expect(find.text('Open Ledger'), findsOneWidget);
        final deleteBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete Contact'),
        );
        expect(deleteBtn.onPressed, isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'ContactLedgerScreen edits synced friend tag/pin and safely pops GoRouter on deleting settled contact',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final uid = HostelSeedData.demoUser.uid;
        final settledOffline = await store.addOfflineContact(
          uid: uid,
          displayName: 'Photocopy Uncle',
          phone: '01711998877',
          roleTag: 'Print Shop',
          isPinned: false,
        );

        final router = GoRouter(
          initialLocation: '/lending',
          routes: [
            GoRoute(
              path: '/lending',
              builder: (_, _) => const LendingScreen(),
              routes: [
                GoRoute(
                  path: 'contact/:contactId',
                  builder: (_, state) => ContactLedgerScreen(
                    contactId: state.pathParameters['contactId']!,
                  ),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) Push synced friend Rakib -> Edit Contact shows read-only banner & updates roleTag
        router.push('/lending/contact/c_rakib');
        await tester.pumpAndSettle();
        expect(find.text('Rakib'), findsOneWidget);

        await tester.tap(find.byTooltip('Contact options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit Contact'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Synced Friend ·'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey<String>('contact_edit_role_field')),
          'Room 402 Bestie',
        );
        await tester.ensureVisible(find.text('Save Changes'));
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        expect(find.text('Room 402 Bestie'), findsOneWidget);
        final rakibAfter = (await store.watchContacts(uid).first)
            .firstWhere((c) => c.id == 'c_rakib');
        expect(rakibAfter.displayName, 'Rakib');
        expect(rakibAfter.roleTag, 'Room 402 Bestie');

        // 2) Pop back to /lending, push settled offline contact, delete it -> pops back to /lending
        router.pop();
        await tester.pumpAndSettle();
        router.push('/lending/contact/${settledOffline.id}');
        await tester.pumpAndSettle();
        expect(find.text('Photocopy Uncle'), findsOneWidget);
        expect(find.text('01711998877'), findsOneWidget);

        await tester.tap(find.byTooltip('Contact options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete Contact'));
        await tester.pumpAndSettle();

        final deleteBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Delete Contact'),
        );
        expect(deleteBtn.onPressed, isNotNull);
        await tester.tap(find.widgetWithText(FilledButton, 'Delete Contact'));
        await tester.pumpAndSettle();

        // Safely popped back to LendingScreen and removed contact
        expect(find.text('1-on-1 Khata (Pabo / Debo)'), findsOneWidget);
        expect(find.text('Photocopy Uncle'), findsNothing);
        expect(
          (await store.watchContacts(uid).first)
              .any((c) => c.id == settledOffline.id),
          isFalse,
        );
      },
    );

    testWidgets(
      'ContactEditorSheet and Delete dialog render cleanly at 320x640 with 280px keyboard inset in Light & Dark modes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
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
                key: ValueKey<String>('narrow_edit_${theme.brightness.name}'),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  theme: theme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      viewInsets: const EdgeInsets.only(bottom: 280),
                    ),
                    child: child!,
                  ),
                  home: const ContactLedgerScreen(contactId: 'c_tong_mama'),
                ),
              ),
            );
            await tester.pumpAndSettle();

            // Open Edit Contact sheet under 280px keyboard inset at 320x640
            await tester.tap(find.byTooltip('Contact options'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Edit Contact'));
            await tester.pumpAndSettle();
            expect(find.text('Edit Contact'), findsOneWidget);
            await tester.ensureVisible(find.text('Cancel'));
            await tester.tap(find.text('Cancel'));
            await tester.pumpAndSettle();

            // Open Delete Contact dialog under 280px keyboard inset at 320x640
            await tester.tap(find.byTooltip('Contact options'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Delete Contact'));
            await tester.pumpAndSettle();
            expect(find.text('Cannot delete yet'), findsOneWidget);
            await tester.tap(find.text('Cancel'));
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = prevOnError;
          }
          expect(
            errors,
            isEmpty,
            reason:
                'Overflow errors at 320x640 + 280px keyboard inset: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        }
      },
    );

    testWidgets(
      'Contact options PopupMenuButton and synced _ReadOnlyChip render with zero RenderFlex overflow at 320x640 + 280px inset (2.0x textScale & long synced strings at 1.0x, Light & Dark)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in [AppTheme.light, AppTheme.dark]) {
          // Part A: 2.0x textScaler + 280px keyboard inset on LendingScreen & ContactLedgerScreen + synced ContactEditorSheet
          final errors2x = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors2x.add;
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );

            // 1) LendingScreen Contact options PopupMenuButton at 2.0x
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey<String>('lending_2x_${theme.brightness.name}'),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  theme: theme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      viewInsets: const EdgeInsets.only(bottom: 280),
                      textScaler: const TextScaler.linear(2.0),
                    ),
                    child: child!,
                  ),
                  home: const LendingScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.scrollUntilVisible(
              find.text('Rakib'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            final lendingMenuBtn = find.byTooltip('Contact options').first;
            await tester.ensureVisible(lendingMenuBtn);
            await tester.pumpAndSettle();
            await tester.tap(lendingMenuBtn);
            await tester.pumpAndSettle();
            expect(find.text('Edit Contact'), findsOneWidget);
            expect(find.text('Delete Contact'), findsOneWidget);

            // Dismiss menu before switching to ContactLedgerScreen
            await tester.tapAt(const Offset(10, 10));
            await tester.pumpAndSettle();

            // 2) ContactLedgerScreen Contact options PopupMenuButton + synced ContactEditorSheet (_ReadOnlyChip) at 2.0x
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey<String>('ledger_2x_${theme.brightness.name}'),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  theme: theme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      viewInsets: const EdgeInsets.only(bottom: 280),
                      textScaler: const TextScaler.linear(2.0),
                    ),
                    child: child!,
                  ),
                  home: const ContactLedgerScreen(contactId: 'c_rakib'),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byTooltip('Contact options'));
            await tester.pumpAndSettle();
            expect(find.text('Edit Contact'), findsOneWidget);
            expect(find.text('Delete Contact'), findsOneWidget);

            await tester.tap(find.text('Edit Contact'));
            await tester.pumpAndSettle();
            expect(find.textContaining('Synced Friend ·'), findsOneWidget);

            await tester.ensureVisible(find.text('Cancel'));
            await tester.tap(find.text('Cancel'));
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = prevOnError;
          }
          expect(
            errors2x,
            isEmpty,
            reason:
                'Overflow errors at 320x640 + 280px inset + 2.0x (${theme.brightness.name}): ${errors2x.map((e) => e.exceptionAsString()).join(" | ")}',
          );

          // Part B: 1.0x textScaler + 280px keyboard inset with very long synced strings in ContactEditorSheet (_ReadOnlyChip)
          final errorsLong = <FlutterErrorDetails>[];
          final prevOnErrorLong = FlutterError.onError;
          FlutterError.onError = errorsLong.add;
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            final longSyncedContact = ContactPerson(
              id: 'c_long_synced',
              displayName:
                  'LongSyncedRoommateNameForNarrowViewportOverflowRegressionTesting12345',
              phoneNormalized:
                  '+8801711223344-ext-99999999999999999999999999999999999999999999',
              bkashNumber:
                  '01811223344-personal-account-suffix-9999999999999999999999999999',
              nagadNumber:
                  '01911223344-personal-account-suffix-9999999999999999999999999999',
              roleTag: 'Room 402',
              isPinned: true,
              linkedUid: 'uid_long_synced',
              connectionId: 'uid_demo_me_uid_long_synced',
              shortCode: 'HM999Z',
              createdAt: DateTime(2026, 12, 1),
            );

            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey<String>(
                  'long_synced_1x_${theme.brightness.name}',
                ),
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  theme: theme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      viewInsets: const EdgeInsets.only(bottom: 280),
                      textScaler: const TextScaler.linear(1.0),
                    ),
                    child: child!,
                  ),
                  home: Scaffold(
                    body: ContactEditorSheet(
                      uid: HostelSeedData.demoUser.uid,
                      contact: longSyncedContact,
                      clearFloatingNav: false,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.textContaining('Synced Friend · HM999Z'), findsOneWidget);
          } finally {
            FlutterError.onError = prevOnErrorLong;
          }
          expect(
            errorsLong,
            isEmpty,
            reason:
                'Overflow errors for long synced _ReadOnlyChip at 320x640 + 280px inset (${theme.brightness.name}): ${errorsLong.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        }
      },
    );
  });

  group('Wallet Baseline (t2) vs Loan Date (t1) Coupling', () {
    Future<void> pumpQuickLog(
      WidgetTester tester, {
      required InMemoryHostelStore store,
      required String contactId,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: QuickLogSheet(
                initialMode: QuickLogMode.loan,
                initialContactId: contactId,
                initialWalletId: 'wallet_cash',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pickPastDay(WidgetTester tester, DateTime targetDate) async {
      await tester.tap(find.byKey(const Key('quick_log_date_button')));
      await tester.pumpAndSettle();
      // Switch date picker to text input mode for deterministic date entry
      final inputToggle = find.byIcon(Icons.edit_outlined);
      if (inputToggle.evaluate().isNotEmpty) {
        await tester.tap(inputToggle.first);
        await tester.pumpAndSettle();
      }
      final formatted =
          '${targetDate.month}/${targetDate.day}/${targetDate.year}';
      final inputField = find.byType(TextField).last;
      await tester.enterText(inputField, formatted);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Default Today/Now loan (t1 >= t2) deducts from wallet and adds to Pabo',
      (tester) async {
        final store = InMemoryHostelStore(seedClock: DateTime.now());
        final uid = HostelSeedData.demoUser.uid;
        await store.saveInitialWallets(
          uid: uid,
          wallets: [
            Wallet(
              id: 'wallet_cash',
              name: 'Hand Cash',
              type: WalletType.handCash,
              balancePaisa: Money.fromTaka(200),
              updatedAt: DateTime.now(),
              isDefault: true,
            ),
          ],
        );
        final contact = await store.addOfflineContact(
          uid: uid,
          displayName: 'NewFriend',
        );

        await pumpQuickLog(tester, store: store, contactId: contact.id);
        expect(find.byKey(const Key('quick_log_pre_wallet_notice')), findsNothing);

        final amountField = find.byType(TextField).first;
        await tester.enterText(amountField, '50');
        await tester.pumpAndSettle();
        final saveBtn1 = find.text('Save ৳50');
        await tester.ensureVisible(saveBtn1);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn1);
        await tester.pumpAndSettle();

        final wallets = await store.watchWallets(uid).first;
        final cash = wallets.firstWhere((w) => w.id == 'wallet_cash');
        expect(cash.balancePaisa, Money.fromTaka(150));

        final loans = await store.watchAllLoanEntries(uid).first;
        final created = loans.firstWhere((l) => l.contactId == contact.id);
        expect(created.creatorWalletId, 'wallet_cash');
        expect(created.signedDeltaForViewer(uid), Money.fromTaka(50));
      },
    );

    testWidgets(
      'Loan dated before wallet baseline (t1 < t2) shows notice, keeps wallet unchanged, and UNDO leaves wallet unchanged',
      (tester) async {
        final now = DateTime.now();
        final store = InMemoryHostelStore(seedClock: now);
        final uid = HostelSeedData.demoUser.uid;
        await store.saveInitialWallets(
          uid: uid,
          wallets: [
            Wallet(
              id: 'wallet_cash',
              name: 'Hand Cash',
              type: WalletType.handCash,
              balancePaisa: Money.fromTaka(50),
              updatedAt: now,
              isDefault: true,
            ),
          ],
        );
        final contact = await store.addOfflineContact(
          uid: uid,
          displayName: 'OldFriend',
        );

        await pumpQuickLog(tester, store: store, contactId: contact.id);
        await pickPastDay(tester, now.subtract(const Duration(days: 4)));

        expect(
          find.byKey(const Key('quick_log_pre_wallet_notice')),
          findsOneWidget,
        );

        final amountField = find.byType(TextField).first;
        await tester.enterText(amountField, '100');
        await tester.pumpAndSettle();
        final saveBtn2 = find.text('Save ৳100');
        await tester.ensureVisible(saveBtn2);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn2);
        await tester.pumpAndSettle();

        final wallets = await store.watchWallets(uid).first;
        final cash = wallets.firstWhere((w) => w.id == 'wallet_cash');
        expect(cash.balancePaisa, Money.fromTaka(50));

        final loans = await store.watchAllLoanEntries(uid).first;
        final created = loans.firstWhere((l) => l.contactId == contact.id);
        expect(created.creatorWalletId, isNull);
        expect(created.signedDeltaForViewer(uid), Money.fromTaka(100));

        // Soft-delete / UNDO must not refund or change Hand Cash
        await store.softDeleteEntry(currentUid: uid, entry: created);
        final walletsAfterUndo = await store.watchWallets(uid).first;
        final cashAfterUndo =
            walletsAfterUndo.firstWhere((w) => w.id == 'wallet_cash');
        expect(cashAfterUndo.balancePaisa, Money.fromTaka(50));
      },
    );

    testWidgets(
      'Past loan dated after older wallet baseline (t1 > t2) deducts from wallet',
      (tester) async {
        final now = DateTime.now();
        final fiveDaysAgo = now.subtract(const Duration(days: 5));
        final store = InMemoryHostelStore(seedClock: fiveDaysAgo);
        final uid = HostelSeedData.demoUser.uid;
        // Adjust seed wallet balance to ৳200 while keeping createdAt = 5 days ago
        final initialCash = (await store.watchWallets(uid).first)
            .firstWhere((w) => w.id == 'wallet_cash');
        expect(initialCash.createdAt.isBefore(now.subtract(const Duration(days: 2))), isTrue);
        final startingBalance = initialCash.balancePaisa;

        final contact = await store.addOfflineContact(
          uid: uid,
          displayName: 'MidFriend',
        );

        await pumpQuickLog(tester, store: store, contactId: contact.id);
        await pickPastDay(tester, now.subtract(const Duration(days: 2)));

        expect(
          find.byKey(const Key('quick_log_pre_wallet_notice')),
          findsNothing,
        );

        final amountField = find.byType(TextField).first;
        await tester.enterText(amountField, '100');
        await tester.pumpAndSettle();
        final saveBtn3 = find.text('Save ৳100');
        await tester.ensureVisible(saveBtn3);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn3);
        await tester.pumpAndSettle();

        final walletsAfter = await store.watchWallets(uid).first;
        final cashAfter = walletsAfter.firstWhere((w) => w.id == 'wallet_cash');
        expect(cashAfter.balancePaisa, startingBalance - Money.fromTaka(100));
      },
    );
  });
}
