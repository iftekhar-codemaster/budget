import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/theme/app_colors.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/budget_analytics_hero_card.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/safe_to_spend_gauge.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/weekly_capsule_bar_chart.dart';

void main() {
  final seedClock = DateTime(2026, 12, 15, 14, 0);

  Widget buildHarness(
    InMemoryHostelStore store, {
    ThemeData? theme,
  }) {
    return ProviderScope(
      overrides: [
        inMemoryStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.dark,
        home: const BudgetScreen(),
      ),
    );
  }

  testWidgets(
    'BudgetScreen renders BudgetAnalyticsHeroCard, WeeklyCapsuleBarChart, SafeToSpendGauge, and Category Spending Mix',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      expect(find.text('Monthly Budget & Spending'), findsOneWidget);
      expect(find.byType(BudgetAnalyticsHeroCard), findsOneWidget);
      expect(find.byType(WeeklyCapsuleBarChart), findsOneWidget);
      expect(find.byType(SafeToSpendGauge), findsOneWidget);

      // AppBar compact Quick-Log icon button with NO visible 'Quick Log' text.
      expect(find.byTooltip('Quick Log'), findsOneWidget);
      expect(find.text('Quick Log'), findsNothing);

      // Dark obsidian analytics hero card contents.
      expect(find.text('Loans excluded'), findsOneWidget);
      expect(
        find.text('Loans (Pabo/Debo) excluded · Only expenses & fees count'),
        findsOneWidget,
      );
      expect(find.text('৳1,558.50'), findsWidgets);

      // Cycle progress gauge labels.
      expect(find.text('Safe Today'), findsOneWidget);
      expect(find.text('Spent Today'), findsOneWidget);
      expect(find.text('Remaining Cycle Allowance'), findsOneWidget);
      expect(find.text('Remaining Days'), findsOneWidget);
      expect(find.text('Spent: ৳1,558.50'), findsOneWidget);
      expect(find.text('Target: ৳6,000'), findsOneWidget);

      // Scroll down to verify Category Spending Mix 2x2 grid.
      await tester.scrollUntilVisible(
        find.text('Category Spending Mix'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Category Spending Mix'), findsOneWidget);
      expect(find.text('Meal & Dining'), findsWidgets);
      expect(find.text('Tea & Snacks (Tong)'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('category_card_meal_dining')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AppBar Quick Log icon opens QuickLogSheet in My Expense mode',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Quick Log'));
      await tester.pumpAndSettle();

      expect(find.text('Personal Expense • Budgeted'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
    },
  );

  testWidgets(
    'WeeklyCapsuleBarChart anchors to latest cycle expense, shows apricot tooltip, updates on tap, and excludes loans',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      // Highest spend in seeded Dec 9–15 window is Dec 12 (Sat) ৳1,250.
      final bar5 = find.byKey(const ValueKey<String>('weekly_bar_5'));
      await tester.scrollUntilVisible(
        bar5,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Sat · ৳1,250'), findsOneWidget);

      // Tap Dec 14 (index 5 = Mon, ৳210 Tong snacks) & Dec 15 (index 6 = Tue, ৳80 Rickshaw).
      await tester.tap(bar5);
      await tester.pumpAndSettle();
      expect(find.text('Mon · ৳210'), findsOneWidget);

      final bar6 = find.byKey(const ValueKey<String>('weekly_bar_6'));
      await tester.tap(bar6);
      await tester.pumpAndSettle();
      expect(find.text('Tue · ৳80'), findsOneWidget);

      // Recording a ৳500 loan today does NOT shift or change weekly spending bars.
      final contacts = await store.watchContacts(HostelSeedData.demoUser.uid).first;
      final sakib = contacts.firstWhere((c) => c.id == 'c_sakib');
      await store.recordLoan(
        currentUid: HostelSeedData.demoUser.uid,
        contact: sakib,
        currentUserIsLender: true,
        amountPaisa: Money.fromTaka(500),
        walletId: 'wallet_bkash',
        note: 'Loan excluded from weekly bars',
        occurredAt: DateTime.now(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tue · ৳80'), findsOneWidget);

      // Logging a personal expense today anchors the 7-day window to today.
      await store.logExpense(
        uid: HostelSeedData.demoUser.uid,
        walletId: 'wallet_cash',
        amountPaisa: Money.fromTaka(350),
        categoryId: 'meal_dining',
        note: 'Today canteen bill',
        occurredAt: DateTime.now(),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('weekly_bar_6')));
      await tester.pumpAndSettle();
      expect(find.textContaining('৳350'), findsWidgets);
    },
  );

  testWidgets(
    'Category Spending Mix 2x2 grid supports tap selection and deselection',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      final mealCard = find.byKey(
        const ValueKey<String>('category_card_meal_dining'),
      );
      await tester.scrollUntilVisible(
        mealCard,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(mealCard);
      await tester.pumpAndSettle();
      expect(find.text('Meal & Dining · ৳1,250'), findsOneWidget);

      // Tapping again clears selection.
      await tester.tap(mealCard);
      await tester.pumpAndSettle();
      expect(find.text('Meal & Dining · ৳1,250'), findsNothing);
    },
  );

  testWidgets(
    'Updating monthly cap & cycle start day via BudgetPlanEditorSheet recalculates Safe Today',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BudgetScreen)),
      );
      final initialStatus = container.read(budgetStatusProvider)!;
      final initialSafeToday = initialStatus.safeToSpendTodayPaisa;

      // Open BudgetPlanEditorSheet via AppBar edit action.
      await tester.tap(find.byTooltip('Edit Budget Plan'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Budget & Cycle'), findsOneWidget);

      // Update monthly cap from 6000 to 9000.
      final capField = find.byKey(const ValueKey('budget_total_limit_field'));
      await tester.enterText(capField, '9000');
      await tester.pumpAndSettle();

      // Change cycle start day to 2 (ensures seeded Dec 9-15 txs remain in cycle).
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day 2 of month').last);
      await tester.pumpAndSettle();

      // Save updated plan.
      await tester.tap(find.byKey(const ValueKey('save_budget_plan_btn')));
      await tester.pumpAndSettle();

      final updatedStatus = container.read(budgetStatusProvider)!;
      final updatedUser = container.read(authRepositoryProvider).currentUserSync!;

      expect(updatedStatus.plan.totalLimitPaisa, Money.fromTaka(9000));
      expect(updatedUser.budgetCycleStartDay, 2);
      expect(
        updatedStatus.plan.cycleKey,
        LedgerCalculator.activeCycleWindow(
          referenceDate: DateTime.now(),
          cycleStartDay: 2,
        ).cycleKey,
      );
      expect(updatedStatus.safeToSpendTodayPaisa, greaterThan(initialSafeToday));
      expect(
        find.text(Money.format(updatedStatus.safeToSpendTodayPaisa)),
        findsOneWidget,
      );
      expect(find.text('Resets on Day 2 of each month'), findsOneWidget);
    },
  );

  testWidgets(
    'Category sub-limit overspend shows coral warning and clearing sub-limit removes it',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store));
      await tester.pumpAndSettle();

      // Open editor sheet and lower Tea & Snacks (Tong) sub-limit from ৳700 to ৳150
      // while seeded spent is ৳210 -> should trigger Over by ৳60 in AppColors.deboCoral.
      await tester.tap(find.byTooltip('Edit Budget Plan'));
      await tester.pumpAndSettle();

      final tongField = find.byKey(const ValueKey('cat_limit_tong_snacks'));
      await tester.scrollUntilVisible(
        tongField,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(tongField, '150');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('save_budget_plan_btn')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Over by ৳60'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final overText = tester.widget<Text>(find.text('Over by ৳60'));
      expect(overText.style?.color, AppColors.deboCoral);

      // Re-open editor sheet and clear the Tea & Snacks sub-limit.
      await tester.tap(find.byTooltip('Edit Budget Plan'));
      await tester.pumpAndSettle();

      final clearBtn = find.byKey(const ValueKey('clear_cat_limit_tong_snacks'));
      await tester.scrollUntilVisible(
        clearBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('save_budget_plan_btn')));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BudgetScreen)),
      );
      expect(
        container
            .read(budgetStatusProvider)!
            .plan
            .categoryLimitsPaisa
            .containsKey('tong_snacks'),
        isFalse,
      );
      expect(find.text('Over by ৳60'), findsNothing);
    },
  );

  testWidgets(
    'Recording a ৳500 loan does NOT change spentThisCyclePaisa or category spending',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BudgetScreen)),
      );
      final beforeStatus = container.read(budgetStatusProvider)!;
      final beforeSpent = beforeStatus.spentThisCyclePaisa;
      final beforeCategories = Map<String, int>.from(
        beforeStatus.categorySpentPaisa,
      );
      final beforeSafeToday = beforeStatus.safeToSpendTodayPaisa;

      final contacts = await store.watchContacts(HostelSeedData.demoUser.uid).first;
      final sakib = contacts.firstWhere((c) => c.id == 'c_sakib');

      await store.recordLoan(
        currentUid: HostelSeedData.demoUser.uid,
        contact: sakib,
        currentUserIsLender: true,
        amountPaisa: Money.fromTaka(500),
        walletId: 'wallet_bkash',
        note: 'Hostel semester fee help',
        occurredAt: DateTime.now(),
      );
      await tester.pumpAndSettle();

      final afterStatus = container.read(budgetStatusProvider)!;
      expect(afterStatus.spentThisCyclePaisa, beforeSpent);
      expect(afterStatus.categorySpentPaisa, beforeCategories);
      expect(afterStatus.safeToSpendTodayPaisa, beforeSafeToday);
    },
  );

  testWidgets(
    'SafeToSpendGauge highlights Spent Today when spentTodayPaisa exceeds safeToSpendTodayPaisa',
    (WidgetTester tester) async {
      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BudgetScreen)),
      );
      final currentStatus = container.read(budgetStatusProvider)!;
      // Guarantee spentTodayPaisa > new safeToSpendTodayPaisa for any day of month:
      // X > R / (D + 1) => X > (R - X) / D.
      final remaining = currentStatus.remainingBudgetPaisa > 0
          ? currentStatus.remainingBudgetPaisa
          : 0;
      final days = currentStatus.remainingDaysInCycle < 1
          ? 1
          : currentStatus.remainingDaysInCycle;
      final overspendPaisa = (remaining ~/ (days + 1)) + Money.fromTaka(100);

      await store.logExpense(
        uid: HostelSeedData.demoUser.uid,
        walletId: 'wallet_cash',
        amountPaisa: overspendPaisa,
        categoryId: 'meal_dining',
        note: 'Special dinner treat',
        occurredAt: DateTime.now(),
      );
      await tester.pumpAndSettle();

      expect(find.text('Over daily pace'), findsOneWidget);
      final overPaceText = tester.widget<Text>(find.text('Over daily pace'));
      expect(
        overPaceText.style?.color,
        anyOf(AppColors.warningAmber, AppColors.deboCoral),
      );
    },
  );

  testWidgets(
    'BudgetScreen and BudgetPlanEditorSheet render with zero overflow at 360x800 mobile viewport',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      expect(find.text('Spent: ৳1,558.50'), findsOneWidget);
      expect(find.text('Target: ৳6,000'), findsOneWidget);

      // Scroll through the full BudgetScreen list on 360x800.
      await tester.drag(find.byType(ListView).first, const Offset(0, -650));
      await tester.pumpAndSettle();

      // Open BudgetPlanEditorSheet on 360x800.
      await tester.tap(find.byTooltip('Edit Budget Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Budget & Cycle'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BudgetScreen places SafeToSpendGauge & Category Spending Mix side-by-side at 840x900 tablet viewport',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(840, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryHostelStore(seedClock: seedClock);
      await tester.pumpWidget(buildHarness(store, theme: AppTheme.light));
      await tester.pumpAndSettle();

      final safePos = tester.getTopLeft(find.text('Safe Today'));
      final mixPos = tester.getTopLeft(find.text('Category Spending Mix'));
      expect((safePos.dy - mixPos.dy).abs(), lessThan(80));
      expect(mixPos.dx, greaterThan(safePos.dx + 150));
      expect(tester.takeException(), isNull);
    },
  );
}
