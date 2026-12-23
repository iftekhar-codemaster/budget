import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/budget_plan_editor_sheet.dart';
import 'widgets/safe_to_spend_gauge.dart';

/// Monthly Hostel Budget, Daily Safe-to-Spend, Cycle Analytics & Category Sub-Limits.
class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _formatCycleRange(DateTime start, DateTime end) {
    final s = '${_monthNames[start.month - 1]} ${start.day}';
    final e = '${_monthNames[end.month - 1]} ${end.day}';
    return '$s – $e';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 48 : 105);
    final status = ref.watch(budgetStatusProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final cycleStartDay = currentUser?.budgetCycleStartDay ?? 1;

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
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
            children: [
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: hairline),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.accentTeal.withAlpha(
                            isDark ? 34 : 24,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.date_range_rounded,
                          size: 20,
                          color: AppColors.accentTeal,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Cycle: ${_formatCycleRange(status.plan.startDate, status.plan.endDate)}',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.paboGreen.withAlpha(
                                      isDark ? 34 : 24,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Loans excluded',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.paboGreen,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Resets on Day $cycleStartDay of each month',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () => BudgetPlanEditorSheet.show(
                          context,
                          plan: status.plan,
                          cycleStartDay: cycleStartDay,
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Edit'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 740) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: SafeToSpendGauge(status: status),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _CategoryDonutCard(status: status),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SafeToSpendGauge(status: status),
                      const SizedBox(height: 14),
                      _CategoryDonutCard(status: status),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Where You Used Money (By Category)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${DefaultCategories.all.length} categories',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  const categories = DefaultCategories.all;
                  if (constraints.maxWidth >= 600) {
                    final rows = <Widget>[];
                    for (var i = 0; i < categories.length; i += 2) {
                      final left = categories[i];
                      final right = i + 1 < categories.length
                          ? categories[i + 1]
                          : null;
                      rows.add(
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _CategoryBreakdownCard(
                                    category: left,
                                    spentPaisa:
                                        status.categorySpentPaisa[left.id] ?? 0,
                                    subLimitPaisa:
                                        status.plan.categoryLimitsPaisa[left.id],
                                    totalSpentThisCyclePaisa:
                                        status.spentThisCyclePaisa,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: right != null
                                      ? _CategoryBreakdownCard(
                                          category: right,
                                          spentPaisa:
                                              status.categorySpentPaisa[
                                                  right.id] ??
                                              0,
                                          subLimitPaisa:
                                              status.plan.categoryLimitsPaisa[
                                                  right.id],
                                          totalSpentThisCyclePaisa:
                                              status.spentThisCyclePaisa,
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    return Column(children: rows);
                  }

                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < categories.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 16,
                              endIndent: 16,
                              color: AppColors.hairlineFor(theme.brightness),
                            ),
                          _CategoryBreakdownCard(
                            category: categories[i],
                            spentPaisa:
                                status.categorySpentPaisa[categories[i].id] ??
                                0,
                            subLimitPaisa:
                                status.plan.categoryLimitsPaisa[categories[i].id],
                            totalSpentThisCyclePaisa:
                                status.spentThisCyclePaisa,
                            inGroupedCard: true,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryDonutCard extends StatelessWidget {
  const _CategoryDonutCard({required this.status});

  final BudgetStatusSummary status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 48 : 105);
    final slices = <_DonutSlice>[];
    final totalSpent = status.spentThisCyclePaisa;

    for (final cat in DefaultCategories.all) {
      final spent = status.categorySpentPaisa[cat.id] ?? 0;
      if (spent > 0) {
        slices.add(
          _DonutSlice(
            category: cat,
            amountPaisa: spent,
            share: totalSpent > 0 ? spent / totalSpent : 0.0,
          ),
        );
      }
    }
    slices.sort((a, b) => b.amountPaisa.compareTo(a.amountPaisa));

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Category Spending Mix',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 124,
                  height: 124,
                  child: CustomPaint(
                    painter: _CategoryDonutPainter(
                      slices: slices,
                      emptyTrackColor:
                          theme.colorScheme.outlineVariant.withAlpha(80),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                Money.format(totalSpent),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              'Cycle Spent',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: slices.isEmpty
                      ? Text(
                          'No expenses recorded in this cycle yet.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final slice in slices.take(5))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: slice.category.color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        slice.category.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${(slice.share * 100).round()}%',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
            if (slices.isNotEmpty) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    children: [
                      for (var i = 0; i < slices.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(
                          flex: math.max(1, (slices[i].share * 1000).round()),
                          child: Container(color: slices[i].category.color),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DonutSlice {
  const _DonutSlice({
    required this.category,
    required this.amountPaisa,
    required this.share,
  });

  final ExpenseCategory category;
  final int amountPaisa;
  final double share;
}

class _CategoryDonutPainter extends CustomPainter {
  const _CategoryDonutPainter({
    required this.slices,
    required this.emptyTrackColor,
  });

  final List<_DonutSlice> slices;
  final Color emptyTrackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = 18.0;
    final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (slices.isEmpty) {
      final paint = Paint()
        ..color = emptyTrackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final gapRadians = slices.length > 1 ? 0.04 : 0.0;
    final totalAvailableAngle = (2 * math.pi) - (gapRadians * slices.length);
    var startAngle = -math.pi / 2;

    for (final slice in slices) {
      final sweep = math.max(0.02, totalAvailableAngle * slice.share);
      final paint = Paint()
        ..color = slice.category.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += sweep + gapRadians;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutPainter oldDelegate) {
    if (oldDelegate.slices.length != slices.length ||
        oldDelegate.emptyTrackColor != emptyTrackColor) {
      return true;
    }
    for (var i = 0; i < slices.length; i++) {
      if (oldDelegate.slices[i].amountPaisa != slices[i].amountPaisa ||
          oldDelegate.slices[i].category.id != slices[i].category.id) {
        return true;
      }
    }
    return false;
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  const _CategoryBreakdownCard({
    required this.category,
    required this.spentPaisa,
    required this.subLimitPaisa,
    required this.totalSpentThisCyclePaisa,
    this.inGroupedCard = false,
  });

  final ExpenseCategory category;
  final int spentPaisa;
  final int? subLimitPaisa;
  final int totalSpentThisCyclePaisa;
  final bool inGroupedCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final trackColor = AppColors.surfaceContainerFor(brightness);
    final hasSubLimit = subLimitPaisa != null && subLimitPaisa! > 0;
    final isOverspent = hasSubLimit && spentPaisa > subLimitPaisa!;
    final subLimitRatio = hasSubLimit ? spentPaisa / subLimitPaisa! : 0.0;
    final isNearLimit = hasSubLimit && !isOverspent && subLimitRatio >= 0.85;
    final sharePct = totalSpentThisCyclePaisa > 0 && spentPaisa > 0
        ? ((spentPaisa / totalSpentThisCyclePaisa) * 100).round()
        : null;

    final Color barColor;
    if (isOverspent) {
      barColor = deboColor;
    } else if (isNearLimit) {
      barColor = warningColor;
    } else {
      barColor = paboColor;
    }

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: category.color.withAlpha(isDark ? 36 : 24),
                  shape: BoxShape.circle,
                ),
                child: Icon(category.icon, color: category.color, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasSubLimit
                          ? 'Sub-limit: ${Money.format(subLimitPaisa!)}'
                          : (sharePct != null
                              ? '$sharePct% of monthly spend'
                              : 'No sub-limit set'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Money.format(spentPaisa),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppColors.tabularFigures,
                      color: isOverspent ? deboColor : null,
                    ),
                  ),
                  if (isOverspent)
                    Text(
                      'Over by ${Money.format(spentPaisa - subLimitPaisa!)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: deboColor,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    )
                  else if (isNearLimit)
                    Text(
                      'Near limit',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: warningColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (hasSubLimit) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: subLimitRatio.clamp(0.0, 1.0),
                minHeight: 6,
                color: barColor,
                backgroundColor: trackColor,
              ),
            ),
          ] else if (spentPaisa > 0 && totalSpentThisCyclePaisa > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (spentPaisa / totalSpentThisCyclePaisa).clamp(0.0, 1.0),
                minHeight: 5,
                color: category.color,
                backgroundColor: trackColor,
              ),
            ),
          ],
        ],
      ),
    );

    if (inGroupedCard) {
      return isOverspent
          ? ColoredBox(color: deboColor.withAlpha(14), child: content)
          : content;
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: isOverspent ? deboColor.withAlpha(180) : hairline,
        ),
      ),
      child: content,
    );
  }
}
