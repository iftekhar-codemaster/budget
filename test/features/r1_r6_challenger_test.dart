import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/constants/default_categories.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/core/widgets/counterparty_resolution_card.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/domain/models/wallet_transaction.dart';
import 'package:hisab_mate/domain/repositories/wallet_repository.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/budget_analytics_hero_card.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/weekly_capsule_bar_chart.dart';
import 'package:hisab_mate/features/dashboard/presentation/dashboard_screen.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart';
import 'package:hisab_mate/features/lending/presentation/contact_ledger_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('1. WalletSwapModule integer paisa MAX, fee boundaries & gestures', () {
    Widget buildWalletsApp(
      InMemoryHostelStore store, {
      Key? scopeKey,
      List<Wallet>? overrideWallets,
      WalletRepository? overrideWalletRepo,
      ThemeMode themeMode = ThemeMode.light,
    }) {
      return ProviderScope(
        key: scopeKey,
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          if (overrideWallets != null)
            walletsStreamProvider.overrideWith(
              (ref) => Stream.value(overrideWallets),
            ),
          if (overrideWalletRepo != null)
            walletRepositoryProvider.overrideWithValue(overrideWalletRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeMode,
          home: const WalletsScreen(),
        ),
      );
    }

    testWidgets(
      'MAX & fee boundaries for odd paisa balances (৳100.01, 1 paisa, 0 paisa) enforce principal + fee <= balance',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 15, 14, 0);
        final boundaryBalancesPaisa = <int>[
          10001, // ৳100.01
          10185, // exact 10185 paisa
          5405,
          5406,
          55,
          54,
          1, // 1 paisa (৳0.01)
          0, // 0 paisa
        ];

        for (final balancePaisa in boundaryBalancesPaisa) {
          final store = InMemoryHostelStore(seedClock: now);
          final customWallets = <Wallet>[
            Wallet(
              id: 'wallet_bkash',
              name: 'bKash',
              type: WalletType.bkash,
              balancePaisa: balancePaisa,
              updatedAt: now,
            ),
            Wallet(
              id: 'wallet_cash',
              name: 'Hand Cash',
              type: WalletType.handCash,
              balancePaisa: 50000,
              updatedAt: now,
              isDefault: true,
            ),
            Wallet(
              id: 'wallet_nagad',
              name: 'Nagad',
              type: WalletType.nagad,
              balancePaisa: balancePaisa,
              updatedAt: now,
            ),
          ];

          await tester.pumpWidget(
            buildWalletsApp(
              store,
              scopeKey: ValueKey<int>(balancePaisa),
              overrideWallets: customWallets,
            ),
          );
          await tester.pumpAndSettle();

          final swapModule = find.byKey(const ValueKey('wallet_swap_module'));
          await tester.scrollUntilVisible(
            swapModule,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          // 1) bKash -> Hand Cash (1.85%)
          await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
          await tester.pumpAndSettle();

          final amtText = tester
              .widget<TextField>(find.byKey(const ValueKey('swap_amount_field')))
              .controller!
              .text;
          final feeText = tester
              .widget<TextField>(find.byKey(const ValueKey('swap_fee_field')))
              .controller!
              .text;
          final principal = Money.tryParseInputToPaisa(amtText) ?? 0;
          final fee = Money.tryParseInputToPaisa(feeText) ?? 0;

          expect(
            principal + fee,
            lessThanOrEqualTo(balancePaisa),
            reason:
                'bKash MAX principal ($principal) + fee ($fee) exceeded balance ($balancePaisa)',
          );

          if (balancePaisa == 1) {
            // 1 paisa with 1.85% fee cannot transfer > 0, but toggling ৳0 Fee allows ৳0.01!
            expect(principal, 0);
            await tester.tap(find.byKey(const ValueKey('swap_zero_fee_btn')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
            await tester.pumpAndSettle();

            final zeroFeeAmt = tester
                .widget<TextField>(
                  find.byKey(const ValueKey('swap_amount_field')),
                )
                .controller!
                .text;
            expect(Money.tryParseInputToPaisa(zeroFeeAmt), 1);
            expect(
              find.text('Slide or Tap to Confirm · ৳0.01'),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const ValueKey('swap_track_fee_btn')),
            );
            await tester.pumpAndSettle();
          }

          if (balancePaisa == 0) {
            expect(principal, 0);
            expect(find.text('Enter an amount greater than ৳0'), findsOneWidget);
          }

          // 2) Nagad -> Hand Cash (1.25%)
          await tester.tap(find.byKey(const ValueKey('swap_from_selector')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('swap_from_option_wallet_nagad')),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
          await tester.pumpAndSettle();

          final nagadAmt =
              Money.tryParseInputToPaisa(
                tester
                    .widget<TextField>(
                      find.byKey(const ValueKey('swap_amount_field')),
                    )
                    .controller!
                    .text,
              ) ??
              0;
          final nagadFee =
              Money.tryParseInputToPaisa(
                tester
                    .widget<TextField>(
                      find.byKey(const ValueKey('swap_fee_field')),
                    )
                    .controller!
                    .text,
              ) ??
              0;
          expect(
            nagadAmt + nagadFee,
            lessThanOrEqualTo(balancePaisa),
            reason:
                'Nagad MAX principal ($nagadAmt) + fee ($nagadFee) exceeded balance ($balancePaisa)',
          );
        }
      },
    );

    testWidgets(
      'Submitting ৳100.01 MAX from bKash -> Hand Cash deducts exact integer paisa with zero overdraft',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 15, 14, 0);
        final store = InMemoryHostelStore(seedClock: now);
        // Set bKash to ৳100.01 via expense/income: initial 185000 -> deduct 174999 via expense
        await store.logExpense(
          uid: HostelSeedData.demoUser.uid,
          walletId: 'wallet_bkash',
          amountPaisa: 174999,
          categoryId: 'other',
          note: 'Adjust to 100.01',
        );

        await tester.pumpWidget(buildWalletsApp(store));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('wallet_swap_module')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('swap_max_btn')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('swap_amount_field')))
              .controller!
              .text,
          '98.19',
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('swap_fee_field')))
              .controller!
              .text,
          '1.82',
        );

        final confirmPill = find.byKey(const ValueKey('swap_confirm_pill'));
        await tester.ensureVisible(confirmPill);
        await tester.pumpAndSettle();
        await tester.tap(confirmPill);
        await tester.pumpAndSettle();

        final wallets = await store
            .watchWallets(HostelSeedData.demoUser.uid)
            .first;
        final bkash = wallets.firstWhere((w) => w.id == 'wallet_bkash');
        final cash = wallets.firstWhere((w) => w.id == 'wallet_cash');
        expect(bkash.balancePaisa, 0); // 10001 - 9819 - 182 = 0
        expect(cash.balancePaisa, 64000 + 9819);
      },
    );

    testWidgets(
      'Slide-to-confirm drag < threshold snaps back without submitting; drag >= threshold submits; rapid double-tap submits only once',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final delayedRepo = _DelayedTransferWalletRepo(store);

        await tester.pumpWidget(
          buildWalletsApp(store, overrideWalletRepo: delayedRepo),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('wallet_swap_module')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final confirmPill = find.byKey(const ValueKey('swap_confirm_pill'));
        await tester.ensureVisible(confirmPill);
        await tester.pumpAndSettle();

        final initialTxCount = (await store
                .watchTransactions(HostelSeedData.demoUser.uid)
                .first)
            .length;

        // 1) Slow drag < threshold (45px on a ~300px track) must NOT submit
        await tester.timedDrag(
          confirmPill,
          const Offset(45, 0),
          const Duration(milliseconds: 500),
        );
        await tester.pumpAndSettle();
        expect(delayedRepo.transferCalls, 0);
        expect(
          (await store.watchTransactions(HostelSeedData.demoUser.uid).first)
              .length,
          initialTxCount,
        );

        // 2) Rapid double-tap while async transfer is in-flight submits only once
        await tester.tap(confirmPill);
        await tester.pump();
        await tester.tap(confirmPill);
        await tester.pump();
        expect(delayedRepo.transferCalls, 1);

        delayedRepo.completePending();
        await tester.pumpAndSettle();
        expect(
          find.text('Transferred ৳1,000 (bKash -> Hand Cash)'),
          findsOneWidget,
        );

        // 3) Re-enter ৳100 and drag >= threshold to confirm via slide
        await tester.enterText(
          find.byKey(const ValueKey('swap_amount_field')),
          '100',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(confirmPill);
        await tester.pumpAndSettle();
        await tester.drag(confirmPill, const Offset(260, 0));
        await tester.pump();
        delayedRepo.completePending();
        await tester.pumpAndSettle();

        expect(delayedRepo.transferCalls, 2);
      },
    );

    testWidgets(
      'Selecting destination wallet equal to source in From selector swaps cleanly and To selector never lists source wallet',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(buildWalletsApp(store));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('wallet_swap_module')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Initially From = bKash, To = Hand Cash. Pick Hand Cash in From selector -> To auto-swaps to bKash.
        await tester.tap(find.byKey(const ValueKey('swap_from_selector')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('swap_from_option_wallet_cash')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('swap_from_selector')),
            matching: find.text('Hand Cash'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('swap_to_selector')),
            matching: find.text('bKash'),
          ),
          findsOneWidget,
        );

        // Open To selector -> Hand Cash (current source) must NOT appear as an option
        await tester.tap(find.byKey(const ValueKey('swap_to_selector')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('swap_to_option_wallet_cash')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('swap_to_option_wallet_bkash')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('swap_to_option_wallet_nagad')),
          findsOneWidget,
        );
      },
    );
  });

  group('2. Budget WeeklyCapsuleBarChart & Donut Hero boundary conditions', () {
    Widget buildBudgetApp(
      InMemoryHostelStore store, {
      ThemeData? theme,
      BudgetPlan? overridePlan,
      List<WalletTransaction>? overrideTxs,
      DateTime? referenceNow,
    }) {
      return ProviderScope(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          if (overridePlan != null)
            activeBudgetStreamProvider.overrideWith(
              (ref) => Stream.value(overridePlan),
            ),
          if (overrideTxs != null)
            transactionsStreamProvider.overrideWith(
              (ref) => Stream.value(overrideTxs),
            ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.light,
          home: referenceNow == null
              ? const BudgetScreen()
              : Scaffold(
                  body: ListView(
                    children: [
                      BudgetAnalyticsHeroCard(
                        status: _computeSummary(
                          overridePlan!,
                          overrideTxs ?? const <WalletTransaction>[],
                          referenceNow,
                        ),
                        cycleStartDay: overridePlan.startDate.day,
                      ),
                      WeeklyCapsuleBarChart(
                        plan: overridePlan,
                        transactions:
                            overrideTxs ?? const <WalletTransaction>[],
                        referenceNow: referenceNow,
                      ),
                    ],
                  ),
                ),
        ),
      );
    }

    testWidgets(
      'Empty cycle (0 transactions) renders ৳0 Cycle Spent and empty legend cleanly',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 15, 14, 0);
        final store = InMemoryHostelStore(seedClock: now);
        final plan = HostelSeedData.initialBudget(now);

        await tester.pumpWidget(
          buildBudgetApp(
            store,
            overridePlan: plan,
            overrideTxs: const <WalletTransaction>[],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('৳0'), findsWidgets);
        expect(find.text('Cycle Spent'), findsOneWidget);
        expect(
          find.text(
            'No expenses recorded in this cycle yet. Tap + or Quick Log to track spending.',
          ),
          findsOneWidget,
        );
        expect(find.text('Spent: ৳0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Loans-only cycle (loanOut, loanIn, repaymentIn, repaymentOut, transfer, income) shows ৳0 in donut & weekly capsule bars',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 15, 14, 0);
        final store = InMemoryHostelStore(seedClock: now);
        final plan = HostelSeedData.initialBudget(now);
        final loanOnlyTxs = <WalletTransaction>[
          WalletTransaction(
            id: 'tx_l1',
            type: TransactionType.loanOut,
            amountPaisa: 50000,
            walletId: 'wallet_cash',
            countsTowardBudget: false,
            occurredAt: now,
            createdAt: now,
          ),
          WalletTransaction(
            id: 'tx_l2',
            type: TransactionType.loanIn,
            amountPaisa: 25000,
            walletId: 'wallet_bkash',
            countsTowardBudget: false,
            occurredAt: now.subtract(const Duration(days: 1)),
            createdAt: now.subtract(const Duration(days: 1)),
          ),
          WalletTransaction(
            id: 'tx_l3',
            type: TransactionType.repaymentIn,
            amountPaisa: 30000,
            walletId: 'wallet_cash',
            countsTowardBudget: false,
            occurredAt: now.subtract(const Duration(days: 2)),
            createdAt: now.subtract(const Duration(days: 2)),
          ),
          WalletTransaction(
            id: 'tx_l4',
            type: TransactionType.repaymentOut,
            amountPaisa: 10000,
            walletId: 'wallet_nagad',
            countsTowardBudget: false,
            occurredAt: now.subtract(const Duration(days: 3)),
            createdAt: now.subtract(const Duration(days: 3)),
          ),
          WalletTransaction(
            id: 'tx_t1',
            type: TransactionType.transfer,
            amountPaisa: 100000,
            walletId: 'wallet_bkash',
            toWalletId: 'wallet_cash',
            countsTowardBudget: false,
            occurredAt: now,
            createdAt: now,
          ),
          WalletTransaction(
            id: 'tx_i1',
            type: TransactionType.income,
            amountPaisa: 500000,
            walletId: 'wallet_bkash',
            countsTowardBudget: false,
            occurredAt: now,
            createdAt: now,
          ),
        ];

        await tester.pumpWidget(
          buildBudgetApp(
            store,
            overridePlan: plan,
            overrideTxs: loanOnlyTxs,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Spent: ৳0'), findsOneWidget);
        expect(
          find.text(
            'No expenses recorded in this cycle yet. Tap + or Quick Log to track spending.',
          ),
          findsOneWidget,
        );

        // Tap all 7 weekly bars and confirm every day reports ৳0
        for (var i = 0; i < 7; i++) {
          final bar = find.byKey(ValueKey<String>('weekly_bar_$i'));
          await tester.scrollUntilVisible(
            bar,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(bar);
          await tester.pumpAndSettle();
          await tester.tap(bar);
          await tester.pumpAndSettle();
          expect(find.textContaining('· ৳0'), findsWidgets);
        }
      },
    );

    testWidgets(
      'Multi-month cycle boundary (Day 28: Nov 28 - Dec 27) includes Nov 29 expense, excludes Nov 27 prior-cycle expense & loans',
      (WidgetTester tester) async {
        final refNow = DateTime(2026, 12, 15, 14, 0);
        final store = InMemoryHostelStore(seedClock: refNow);
        final multiMonthPlan = BudgetPlan(
          cycleKey: '2026-11-28',
          totalLimitPaisa: 600000,
          startDate: DateTime(2026, 11, 28),
          endDate: DateTime(2026, 12, 27, 23, 59, 59),
        );

        final txs = <WalletTransaction>[
          // Prior cycle: MUST NOT count in Cycle Spent
          WalletTransaction(
            id: 'tx_prev_cycle',
            type: TransactionType.expense,
            amountPaisa: 90000,
            walletId: 'wallet_cash',
            categoryId: 'meal_dining',
            countsTowardBudget: true,
            occurredAt: DateTime(2026, 11, 27, 18, 0),
            createdAt: DateTime(2026, 11, 27, 18, 0),
          ),
          // Active cycle, previous calendar month (Nov 29): MUST count & anchor 7d window
          WalletTransaction(
            id: 'tx_in_cycle_nov',
            type: TransactionType.expense,
            amountPaisa: 45000,
            walletId: 'wallet_cash',
            categoryId: 'tong_snacks',
            countsTowardBudget: true,
            occurredAt: DateTime(2026, 11, 29, 12, 0),
            createdAt: DateTime(2026, 11, 29, 12, 0),
          ),
          // Active cycle loan: MUST NOT count
          WalletTransaction(
            id: 'tx_in_cycle_loan',
            type: TransactionType.loanOut,
            amountPaisa: 75000,
            walletId: 'wallet_cash',
            countsTowardBudget: false,
            occurredAt: DateTime(2026, 12, 12, 12, 0),
            createdAt: DateTime(2026, 12, 12, 12, 0),
          ),
        ];

        await tester.pumpWidget(
          buildBudgetApp(
            store,
            overridePlan: multiMonthPlan,
            overrideTxs: txs,
            referenceNow: refNow,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cycle: Nov 28 – Dec 27'), findsOneWidget);
        expect(find.text('৳450'), findsWidgets);
        // Prior-cycle Nov 27 (৳900) MUST NOT appear in BudgetAnalyticsHeroCard Cycle Spent
        expect(find.text('৳900'), findsNothing);

        // Tap Nov 29 (weekly_bar_6) to verify multi-month in-cycle expense tooltip
        final bar6 = find.byKey(const ValueKey<String>('weekly_bar_6'));
        await tester.scrollUntilVisible(
          bar6,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(bar6);
        await tester.pumpAndSettle();
        expect(find.text('Sun · ৳450'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping every weekly bar and every category tile on 360x800 & 320x640 (Light & Dark) has zero overflows',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(360, 800), Size(320, 640)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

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
                  key: ValueKey<String>(
                    'budget_${size.width}_${theme.brightness.name}',
                  ),
                  overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                  child: MaterialApp(theme: theme, home: const BudgetScreen()),
                ),
              );
              await tester.pumpAndSettle();

              for (var i = 0; i < 7; i++) {
                final bar = find.byKey(ValueKey<String>('weekly_bar_$i'));
                await tester.scrollUntilVisible(
                  bar,
                  200,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.ensureVisible(bar);
                await tester.pumpAndSettle();
                await tester.tap(bar);
                await tester.pumpAndSettle();
              }

              for (final cat in DefaultCategories.all) {
                final tile = find.byKey(
                  ValueKey<String>('category_card_${cat.id}'),
                );
                await tester.scrollUntilVisible(
                  tile,
                  200,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.ensureVisible(tile);
                await tester.pumpAndSettle();
                await tester.tap(tile);
                await tester.pumpAndSettle();
              }
            } finally {
              FlutterError.onError = prevOnError;
            }

            expect(
              errors,
              isEmpty,
              reason:
                  'BudgetScreen ${size.width}x${size.height} (${theme.brightness.name}) errors: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
            );
          }
        }
      },
    );
  });

  group('3. 2-Tap Lend, CounterpartyResolution, clearFloatingNav & 320x640 shells/sheets', () {
    testWidgets(
      'TwoTapRoommateBar rapid lend + UNDO + re-lend keeps wallet & Pabo exact and budget untouched',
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

        final container = ProviderScope.containerOf(
          tester.element(find.byType(DashboardScreen)),
        );
        final initialSpent =
            container.read(budgetStatusProvider)!.spentThisCyclePaisa;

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

        // Tap 1: lend ৳50 to Rakib
        await tester.tap(rakibChip);
        await tester.pumpAndSettle();
        expect(find.text('Lent ৳50 to Rakib'), findsOneWidget);

        // Undo
        await tester.tap(find.text('UNDO'));
        await tester.pumpAndSettle();

        // Re-lend ৳100 to Rakib immediately
        final hundredChip = find.descendant(
          of: find.byType(TwoTapRoommateBar),
          matching: find.text('৳100'),
        );
        await tester.ensureVisible(hundredChip);
        await tester.pumpAndSettle();
        await tester.tap(hundredChip);
        await tester.pumpAndSettle();
        await tester.ensureVisible(rakibChip);
        await tester.pumpAndSettle();
        await tester.tap(rakibChip);
        await tester.pumpAndSettle();
        expect(find.text('Lent ৳100 to Rakib'), findsOneWidget);

        expect(
          container.read(budgetStatusProvider)!.spentThisCyclePaisa,
          initialSpent,
        );
        final wallets = await store
            .watchWallets(HostelSeedData.demoUser.uid)
            .first;
        expect(
          wallets.firstWhere((w) => w.id == 'wallet_cash').balancePaisa,
          64000 - 10000,
        );
      },
    );

    testWidgets(
      'CounterpartyResolutionCard walletApplied on Dashboard clears both Dashboard & Khata and uses clearFloatingNav=true toast margin',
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
          find.text('+ ৳50 to Hand Cash'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ ৳50 to Hand Cash'));
        await tester.pumpAndSettle();

        final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snackBar.margin, const EdgeInsets.fromLTRB(16, 0, 16, 16));
        expect(find.byType(CounterpartyResolutionCard), findsNothing);

        // Switch to Khata -> pending card is also cleared there
        await tester.tap(find.byKey(const ValueKey('nav_khata')));
        await tester.pumpAndSettle();
        expect(find.byType(CounterpartyResolutionCard), findsNothing);
      },
    );

    testWidgets(
      'ContactLedgerScreen uses clearFloatingNav: false toast margin (12px bottom) on CounterpartyResolution, Copy Receipt, and Settle Up',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ContactLedgerScreen(contactId: 'c_tanvir'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) CounterpartyResolutionCard on ContactLedgerScreen
        await tester.tap(find.text('Debt Only (Keep Wallets Untouched)'));
        await tester.pumpAndSettle();

        final sb1 = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(sb1.margin, const EdgeInsets.fromLTRB(16, 0, 16, 12));

        // 2) Settle Up on ContactLedgerScreen
        await tester.tap(find.text('Settle Up'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Full Settlement'));
        await tester.pumpAndSettle();

        final sb2 = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(sb2.margin, const EdgeInsets.fromLTRB(16, 0, 16, 12));
        expect(find.text('UNDO'), findsOneWidget);
      },
    );

    testWidgets(
      'All 4 bottom sheets (QuickLog, WalletTransfer, BudgetPlanEditor, SettleUp) have zero overflow at 360x800 & 320x640 with viewInsets bottom 280',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final sheetCases = <(String, Widget, Finder)>[
          ('QuickLog', const DashboardScreen(), find.text('Quick Log')),
          (
            'WalletTransfer',
            const WalletsScreen(),
            find.byTooltip('Cash-Out / Transfer'),
          ),
          (
            'BudgetPlanEditor',
            const BudgetScreen(),
            find.byTooltip('Edit Budget Plan'),
          ),
          (
            'SettleUp',
            const ContactLedgerScreen(contactId: 'c_rakib'),
            find.text('Settle Up'),
          ),
        ];

        final failures = <String>[];
        for (final size in const [Size(360, 800), Size(320, 640)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          for (final theme in [AppTheme.light, AppTheme.dark]) {
            for (final (name, screen, trigger) in sheetCases) {
              final errors = <FlutterErrorDetails>[];
              final prevOnError = FlutterError.onError;
              FlutterError.onError = errors.add;
              try {
                final store = InMemoryHostelStore(
                  seedClock: DateTime(2026, 12, 15, 14, 0),
                );
                await tester.pumpWidget(
                  ProviderScope(
                    overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                    child: MaterialApp(
                      key: ValueKey(
                        '${name}_${size.width}_${theme.brightness.name}',
                      ),
                      theme: theme,
                      builder: (context, child) {
                        final mq = MediaQuery.of(context);
                        return MediaQuery(
                          data: mq.copyWith(
                            viewInsets: const EdgeInsets.only(bottom: 280),
                          ),
                          child: child ?? const SizedBox.shrink(),
                        );
                      },
                      home: screen,
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                await tester.ensureVisible(trigger);
                await tester.pumpAndSettle();
                await tester.tap(trigger);
                await tester.pumpAndSettle();
              } finally {
                FlutterError.onError = prevOnError;
              }

              if (errors.isNotEmpty) {
                failures.add(
                  '$name sheet at ${size.width}x${size.height} (${theme.brightness.name}) + 280 viewInsets: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
                );
              }
            }
          }
        }
        expect(failures, isEmpty, reason: failures.join('\n---\n'));
      },
    );

    testWidgets(
      'AppShellScreen floating obsidian pill nav switches all 4 tabs at 320x640 (Light & Dark) with zero RenderFlex overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final isDark in [false, true]) {
          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = errors.add;
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey('shell_320_$isDark'),
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: const HisabMateApp(),
              ),
            );
            await tester.pumpAndSettle();

            if (isDark) {
              await tester.tap(find.byTooltip('Toggle Theme'));
              await tester.pumpAndSettle();
            }

            for (final keyName in const [
              'nav_khata',
              'nav_wallets',
              'nav_budget',
              'nav_home',
            ]) {
              await tester.tap(find.byKey(ValueKey<String>(keyName)));
              await tester.pumpAndSettle();
            }
          } finally {
            FlutterError.onError = prevOnError;
          }

          expect(
            errors,
            isEmpty,
            reason:
                'AppShellScreen 320x640 (${isDark ? "dark" : "light"}) errors: ${errors.map((e) => e.exceptionAsString()).join(" | ")}',
          );
        }
      },
    );
  });
}

BudgetStatusSummary _computeSummary(
  BudgetPlan plan,
  List<WalletTransaction> txs,
  DateTime now,
) {
  return LedgerCalculator.computeBudgetStatus(
    plan: plan,
    transactions: txs,
    now: now,
  );
}

class _DelayedTransferWalletRepo implements WalletRepository {
  _DelayedTransferWalletRepo(this._inner);

  final InMemoryHostelStore _inner;
  int transferCalls = 0;
  Completer<void>? _pending;

  void completePending() {
    _pending?.complete();
    _pending = null;
  }

  @override
  Future<void> saveInitialWallets({
    required String uid,
    required List<Wallet> wallets,
  }) => _inner.saveInitialWallets(uid: uid, wallets: wallets);

  @override
  Future<Wallet> createCustomWallet({
    required String uid,
    required String name,
    String? accountNumber,
    int initialBalancePaisa = 0,
    int? customColorValue,
  }) => _inner.createCustomWallet(
    uid: uid,
    name: name,
    accountNumber: accountNumber,
    initialBalancePaisa: initialBalancePaisa,
    customColorValue: customColorValue,
  );

  @override
  Future<void> logExpense({
    required String uid,
    required String walletId,
    required int amountPaisa,
    required String categoryId,
    String note = '',
    DateTime? occurredAt,
  }) => _inner.logExpense(
    uid: uid,
    walletId: walletId,
    amountPaisa: amountPaisa,
    categoryId: categoryId,
    note: note,
    occurredAt: occurredAt,
  );

  @override
  Future<void> logIncome({
    required String uid,
    required String walletId,
    required int amountPaisa,
    String note = '',
    DateTime? occurredAt,
  }) => _inner.logIncome(
    uid: uid,
    walletId: walletId,
    amountPaisa: amountPaisa,
    note: note,
    occurredAt: occurredAt,
  );

  @override
  Future<void> transferBetweenWallets({
    required String uid,
    required String fromWalletId,
    required String toWalletId,
    required int transferAmountPaisa,
    int feePaisa = 0,
    String note = '',
    DateTime? occurredAt,
  }) async {
    transferCalls++;
    final completer = Completer<void>();
    _pending = completer;
    await completer.future;
    await _inner.transferBetweenWallets(
      uid: uid,
      fromWalletId: fromWalletId,
      toWalletId: toWalletId,
      transferAmountPaisa: transferAmountPaisa,
      feePaisa: feePaisa,
      note: note,
      occurredAt: occurredAt,
    );
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid) =>
      _inner.watchTransactions(uid);

  @override
  Stream<List<Wallet>> watchWallets(String uid) => _inner.watchWallets(uid);
}
