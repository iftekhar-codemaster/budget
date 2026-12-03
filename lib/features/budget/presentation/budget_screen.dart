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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.accentTeal.withAlpha(28),
                    child: const Icon(
                      Icons.date_range_rounded,
                      size: 18,
                      color: AppColors.accentTeal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cycle: ${_formatCycleRange(status.plan.startDate, status.plan.endDate)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Resets on Day $cycleStartDay of each month',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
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
          SafeToSpendGauge(status: status),
          const SizedBox(height: 16),
          _CategoryDonutCard(status: status),
          const SizedBox(height: 18),
          Text(
            'Where You Used Money (By Category)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final cat in DefaultCategories.all)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _CategoryBreakdownCard(
                category: cat,
                spentPaisa: status.categorySpentPaisa[cat.id] ?? 0,
                subLimitPaisa: status.plan.categoryLimitsPaisa[cat.id],
                totalSpentThisCyclePaisa: status.spentThisCyclePaisa,
              ),
            ),
        ],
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
                  width: 132,
                  height: 132,
                  child: CustomPaint(
                    painter: _CategoryDonutPainter(
                      slices: slices,
                      emptyTrackColor:
                          theme.colorScheme.outlineVariant.withAlpha(80),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            Money.format(totalSpent),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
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
                      for (final slice in slices)
                        Expanded(
                          flex: math.max(1, (slice.share * 1000).round()),
                          child: Container(color: slice.category.color),
                        ),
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
  });

  final ExpenseCategory category;
  final int spentPaisa;
  final int? subLimitPaisa;
  final int totalSpentThisCyclePaisa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSubLimit = subLimitPaisa != null && subLimitPaisa! > 0;
    final isOverspent = hasSubLimit && spentPaisa > subLimitPaisa!;
    final subLimitRatio = hasSubLimit ? spentPaisa / subLimitPaisa! : 0.0;
    final isNearLimit = hasSubLimit && !isOverspent && subLimitRatio >= 0.85;

    final Color barColor;
    if (isOverspent) {
      barColor = AppColors.deboCoral;
    } else if (isNearLimit) {
      barColor = AppColors.warningAmber;
    } else {
      barColor = category.color;
    }

    return Card(
      shape: isOverspent
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: AppColors.deboCoral.withAlpha(180)),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: category.color.withAlpha(32),
                  child: Icon(category.icon, color: category.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasSubLimit
                            ? 'Sub-limit: ${Money.format(subLimitPaisa!)}'
                            : 'No sub-limit set',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Money.format(spentPaisa),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isOverspent ? AppColors.deboCoral : null,
                      ),
                    ),
                    if (isOverspent)
                      Text(
                        'Over by ${Money.format(spentPaisa - subLimitPaisa!)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.deboCoral,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else if (isNearLimit)
                      Text(
                        'Near limit',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.warningAmber,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (hasSubLimit) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: subLimitRatio.clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
                color: barColor,
                backgroundColor: barColor.withAlpha(36),
              ),
            ] else if (spentPaisa > 0 && totalSpentThisCyclePaisa > 0) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (spentPaisa / totalSpentThisCyclePaisa).clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(8),
                color: category.color,
                backgroundColor: category.color.withAlpha(28),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
