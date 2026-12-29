import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/quick_log_sheet.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/wallet_transaction.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/budget_analytics_hero_card.dart';
import 'widgets/budget_plan_editor_sheet.dart';
import 'widgets/safe_to_spend_gauge.dart';
import 'widgets/weekly_capsule_bar_chart.dart';

/// Monthly Hostel Budget & Analytics Screen (R5):
/// - Dark Obsidian `#141519` Analytics Hero with Donut Chart, 2x2 Legend &
///   Loan-vs-Budget Coupling Note
/// - Interactive Weekly Capsule Bar Chart with Apricot `#F7C578` Tooltip
/// - Cycle Progress & Daily Safe-to-Spend Gauge
/// - Interactive 2x2 Category Spending Mix Grid
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  String? _selectedCategoryId;

  @override
  Widget build(BuildContext context) {
    final budgetAsync = ref.watch(activeBudgetStreamProvider);
    final status = ref.watch(budgetStatusProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final transactions = switch (ref.watch(transactionsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <WalletTransaction>[],
    };
    final cycleStartDay = currentUser?.budgetCycleStartDay ?? 1;

    if (budgetAsync.hasError) {
      return Scaffold(
        appBar: AppBar(title: const Text('Monthly Budget & Spending')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 40,
                  color: AppColors.coralNegative,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Could not load monthly budget',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Please check your connection and try again.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    ref.invalidate(activeBudgetStreamProvider);
                    ref.read(syncRefreshProvider)();
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (status == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Monthly Budget & Spending')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Budget & Spending'),
        actions: [
          IconButton(
            tooltip: 'Quick Log',
            icon: const Icon(Icons.bolt_rounded),
            onPressed: () => QuickLogSheet.show(
              context,
              initialMode: QuickLogMode.expense,
            ),
          ),
          IconButton(
            tooltip: 'Edit Budget Plan',
            onPressed: () => BudgetPlanEditorSheet.show(
              context,
              plan: status.plan,
              cycleStartDay: cycleStartDay,
            ),
            icon: const Icon(Icons.edit_calendar_rounded),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: RefreshIndicator(
            onRefresh: () => ref.read(syncRefreshProvider)(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
              children: [
                BudgetAnalyticsHeroCard(
                  status: status,
                  cycleStartDay: cycleStartDay,
                  onEditPlan: () => BudgetPlanEditorSheet.show(
                    context,
                    plan: status.plan,
                    cycleStartDay: cycleStartDay,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final categoryMixSection = _CategorySpendingMixSection(
                      status: status,
                      selectedCategoryId: _selectedCategoryId,
                      onSelectCategory: (catId) {
                        setState(() {
                          _selectedCategoryId =
                              _selectedCategoryId == catId ? null : catId;
                        });
                      },
                      onQuickLogExpense: () => QuickLogSheet.show(
                        context,
                        initialMode: QuickLogMode.expense,
                      ),
                    );

                    if (constraints.maxWidth >= 740) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SafeToSpendGauge(status: status),
                                const SizedBox(height: 14),
                                WeeklyCapsuleBarChart(
                                  plan: status.plan,
                                  transactions: transactions,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 6,
                            child: categoryMixSection,
                          ),
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WeeklyCapsuleBarChart(
                          plan: status.plan,
                          transactions: transactions,
                        ),
                        const SizedBox(height: 14),
                        SafeToSpendGauge(status: status),
                        const SizedBox(height: 18),
                        categoryMixSection,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySpendingMixSection extends StatelessWidget {
  const _CategorySpendingMixSection({
    required this.status,
    required this.selectedCategoryId,
    required this.onSelectCategory,
    required this.onQuickLogExpense,
  });

  final BudgetStatusSummary status;
  final String? selectedCategoryId;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onQuickLogExpense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    const categories = DefaultCategories.all;
    final selectedCat = selectedCategoryId != null
        ? DefaultCategories.byId(selectedCategoryId)
        : null;
    final selectedSpent = selectedCategoryId != null
        ? (status.categorySpentPaisa[selectedCategoryId!] ?? 0)
        : 0;

    final rows = <Widget>[];
    for (var i = 0; i < categories.length; i += 2) {
      final left = categories[i];
      final right = i + 1 < categories.length ? categories[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < categories.length ? 10 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _CategoryMixTileCard(
                    key: ValueKey<String>('category_card_${left.id}'),
                    category: left,
                    spentPaisa: status.categorySpentPaisa[left.id] ?? 0,
                    subLimitPaisa: status.plan.categoryLimitsPaisa[left.id],
                    totalSpentThisCyclePaisa: status.spentThisCyclePaisa,
                    isSelected: selectedCategoryId == left.id,
                    onTap: () => onSelectCategory(left.id),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: right != null
                      ? _CategoryMixTileCard(
                          key: ValueKey<String>('category_card_${right.id}'),
                          category: right,
                          spentPaisa: status.categorySpentPaisa[right.id] ?? 0,
                          subLimitPaisa:
                              status.plan.categoryLimitsPaisa[right.id],
                          totalSpentThisCyclePaisa: status.spentThisCyclePaisa,
                          isSelected: selectedCategoryId == right.id,
                          onTap: () => onSelectCategory(right.id),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 2, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Category Spending Mix',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerFor(brightness),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${categories.length} categories',
                  style: AppTheme.textStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
        ),
        SmoothSizeSwitcher(
          child: selectedCat == null
              ? const SizedBox.shrink(
                  key: ValueKey<String>('selected_cat_empty'),
                )
              : Padding(
                  key: ValueKey<String>('selected_cat_${selectedCat.id}'),
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.obsidianElevated
                          : AppColors.obsidian,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selectedCat.icon,
                          size: 17,
                          color: AppColors.apricot,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${selectedCat.label} · ${Money.format(selectedSpent)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.textStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PressScale(
                          child: GestureDetector(
                            onTap: onQuickLogExpense,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.apricot,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '+ Log',
                                style: AppTheme.textStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.obsidian,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Column(children: rows),
      ],
    );
  }
}

class _CategoryMixTileCard extends StatelessWidget {
  const _CategoryMixTileCard({
    super.key,
    required this.category,
    required this.spentPaisa,
    required this.subLimitPaisa,
    required this.totalSpentThisCyclePaisa,
    required this.isSelected,
    required this.onTap,
  });

  final ExpenseCategory category;
  final int spentPaisa;
  final int? subLimitPaisa;
  final int totalSpentThisCyclePaisa;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final trackColor = AppColors.surfaceContainerFor(brightness);

    final hasSubLimit = subLimitPaisa != null && subLimitPaisa! > 0;
    final isOverspent = hasSubLimit && spentPaisa > subLimitPaisa!;
    final subLimitRatio = hasSubLimit ? spentPaisa / subLimitPaisa! : 0.0;
    final isNearLimit = hasSubLimit && !isOverspent && subLimitRatio >= 0.85;
    final sharePct = totalSpentThisCyclePaisa > 0 && spentPaisa > 0
        ? ((spentPaisa / totalSpentThisCyclePaisa) * 100).round()
        : 0;

    final Color barColor;
    if (isOverspent) {
      barColor = AppColors.deboCoral;
    } else if (isNearLimit) {
      barColor = AppColors.apricot;
    } else if (hasSubLimit) {
      barColor = paboColor;
    } else {
      barColor = category.color;
    }

    final Color borderColor;
    final double borderWidth;
    if (isSelected) {
      borderColor = AppColors.indigoStart;
      borderWidth = 2;
    } else if (isOverspent) {
      borderColor = AppColors.deboCoral.withAlpha(180);
      borderWidth = 1.25;
    } else {
      borderColor = hairline;
      borderWidth = 1;
    }

    return PressScale(
      scale: 0.97,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            curve: AppMotion.decelerate,
            decoration: BoxDecoration(
              color: isSelected
                  ? (isDark
                      ? AppColors.indigoStart.withAlpha(28)
                      : AppColors.primaryContainerLight.withAlpha(120))
                  : (isDark ? AppColors.darkCard : AppColors.lightSurface),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderColor, width: borderWidth),
              boxShadow: isDark ? null : AppColors.lightCardShadow,
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: category.color.withAlpha(isDark ? 38 : 26),
                        shape: BoxShape.circle,
                      ),
                      child:
                          Icon(category.icon, color: category.color, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isOverspent
                              ? AppColors.coralSoft
                              : (isNearLimit
                                  ? AppColors.apricotSoft
                                  : trackColor),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isOverspent
                              ? 'Over'
                              : (isNearLimit ? 'Near' : '$sharePct%'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.textStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isOverspent
                                ? AppColors.deboCoral
                                : (isNearLimit
                                    ? AppColors.apricotInk
                                    : theme.colorScheme.onSurfaceVariant),
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  category.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedPaisaText(
                    paisa: spentPaisa,
                    style: AppTheme.textStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppColors.tabularFigures,
                      color: isOverspent
                          ? AppColors.deboCoral
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                if (isOverspent)
                  Text(
                    'Over by ${Money.format(spentPaisa - subLimitPaisa!)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      color: AppColors.deboCoral,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  )
                else if (isNearLimit)
                  Text(
                    'Near limit',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      color: warningColor,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  Text(
                    hasSubLimit
                        ? 'Cap: ${Money.format(subLimitPaisa!)}'
                        : (spentPaisa > 0
                            ? '$sharePct% of cycle'
                            : 'No sub-limit'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                const SizedBox(height: 8),
                AnimatedProgressBar(
                  value: hasSubLimit
                      ? subLimitRatio.clamp(0.0, 1.0)
                      : (totalSpentThisCyclePaisa > 0
                          ? (spentPaisa / totalSpentThisCyclePaisa)
                              .clamp(0.0, 1.0)
                          : 0.0),
                  minHeight: 6,
                  color: barColor,
                  backgroundColor: trackColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
