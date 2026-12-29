import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../domain/models/budget_plan.dart';
import '../../../../domain/models/wallet_transaction.dart';

/// Interactive 7-day capsule bar chart computed strictly from
/// `countsTowardBudget == true` transactions, with automatic cycle-aware
/// 7-day window anchoring and an active-day `#F7C578` apricot tooltip pill.
class WeeklyCapsuleBarChart extends StatefulWidget {
  const WeeklyCapsuleBarChart({
    super.key,
    required this.plan,
    required this.transactions,
    this.referenceNow,
  });

  final BudgetPlan plan;
  final List<WalletTransaction> transactions;
  final DateTime? referenceNow;

  @override
  State<WeeklyCapsuleBarChart> createState() => _WeeklyCapsuleBarChartState();
}

class _WeeklyCapsuleBarChartState extends State<WeeklyCapsuleBarChart> {
  static const List<String> _shortWeekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _singleWeekdays = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  static const List<String> _monthNames = <String>[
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

  DateTime? _selectedDate;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  List<_DaySpendBucket> _computeWindowBuckets() {
    final now = widget.referenceNow ?? DateTime.now();
    final today = _dateOnly(now);
    final trailingStart = today.subtract(const Duration(days: 6));

    final spendByDate = <DateTime, int>{};
    var hasTrailingSpend = false;
    DateTime? latestCycleExpenseDate;

    for (final tx in widget.transactions) {
      if (!tx.countsTowardBudget) continue;
      final txDate = _dateOnly(tx.occurredAt);
      spendByDate[txDate] = (spendByDate[txDate] ?? 0) + tx.amountPaisa;

      if (!txDate.isBefore(trailingStart) && !txDate.isAfter(today)) {
        hasTrailingSpend = true;
      }

      if (!tx.occurredAt.isBefore(widget.plan.startDate) &&
          !tx.occurredAt.isAfter(widget.plan.endDate)) {
        if (latestCycleExpenseDate == null ||
            txDate.isAfter(latestCycleExpenseDate)) {
          latestCycleExpenseDate = txDate;
        }
      }
    }

    final anchorEnd = hasTrailingSpend
        ? today
        : (latestCycleExpenseDate ?? today);

    return List<_DaySpendBucket>.generate(7, (index) {
      final date = anchorEnd.subtract(Duration(days: 6 - index));
      final weekdayIdx = date.weekday - 1;
      return _DaySpendBucket(
        date: date,
        shortLetter: _singleWeekdays[weekdayIdx],
        dayLabel: _shortWeekdays[weekdayIdx],
        amountPaisa: spendByDate[date] ?? 0,
      );
    });
  }

  int _resolveSelectedIndex(List<_DaySpendBucket> buckets) {
    if (_selectedDate != null) {
      final match = buckets.indexWhere((b) => b.date == _selectedDate);
      if (match != -1) return match;
    }

    var bestIndex = 6;
    var maxAmount = 0;
    for (var i = 0; i < buckets.length; i++) {
      final amt = buckets[i].amountPaisa;
      if (amt > maxAmount) {
        maxAmount = amt;
        bestIndex = i;
      } else if (amt == maxAmount && maxAmount > 0 && i == 6) {
        bestIndex = 6;
      }
    }
    return bestIndex;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);

    final buckets = _computeWindowBuckets();
    final selectedIndex = _resolveSelectedIndex(buckets);
    final selected = buckets[selectedIndex];
    final windowTotalPaisa = buckets.fold<int>(
      0,
      (sum, item) => sum + item.amountPaisa,
    );
    final maxBarPaisa = buckets.fold<int>(
      0,
      (maxVal, item) => math.max(maxVal, item.amountPaisa),
    );

    final firstDate = buckets.first.date;
    final lastDate = buckets.last.date;
    final rangeLabel =
        '${_monthNames[firstDate.month - 1]} ${firstDate.day} – ${_monthNames[lastDate.month - 1]} ${lastDate.day}';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline, width: 1),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '7-Day Spending Pulse',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$rangeLabel · ${Money.format(windowTotalPaisa)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: AppMotion.durationFor(context, AppMotion.snappy),
                switchInCurve: AppMotion.decelerate,
                switchOutCurve: AppMotion.exit,
                transitionBuilder: (child, animation) {
                  if (!AppMotion.spatialEnabled(context)) {
                    return FadeTransition(opacity: animation, child: child);
                  }
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.25),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: Container(
                  key: ValueKey<String>(
                    'tooltip_${selected.date.toIso8601String()}_${selected.amountPaisa}',
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.apricot,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${selected.dayLabel} · ${Money.format(selected.amountPaisa)}',
                    style: AppTheme.textStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.obsidian,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 146,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < buckets.length; i++)
                  Expanded(
                    child: _CapsuleBarColumn(
                      key: ValueKey<String>('weekly_bar_$i'),
                      bucket: buckets[i],
                      isSelected: i == selectedIndex,
                      fillRatio: maxBarPaisa > 0 && buckets[i].amountPaisa > 0
                          ? (buckets[i].amountPaisa / maxBarPaisa)
                              .clamp(0.14, 1.0)
                          : 0.0,
                      trackColor: surfaceContainer,
                      isDark: isDark,
                      onTap: () {
                        setState(() {
                          _selectedDate = buckets[i].date;
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySpendBucket {
  const _DaySpendBucket({
    required this.date,
    required this.shortLetter,
    required this.dayLabel,
    required this.amountPaisa,
  });

  final DateTime date;
  final String shortLetter;
  final String dayLabel;
  final int amountPaisa;
}

class _CapsuleBarColumn extends StatelessWidget {
  const _CapsuleBarColumn({
    super.key,
    required this.bucket,
    required this.isSelected,
    required this.fillRatio,
    required this.trackColor,
    required this.isDark,
    required this.onTap,
  });

  final _DaySpendBucket bucket;
  final bool isSelected;
  final double fillRatio;
  final Color trackColor;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const double capsuleHeight = 108;

    final Color activeBarColor;
    if (isSelected) {
      activeBarColor = isDark ? AppColors.indigoEnd : AppColors.obsidian;
    } else if (fillRatio > 0) {
      activeBarColor = AppColors.indigoStart.withAlpha(isDark ? 140 : 105);
    } else {
      activeBarColor = Colors.transparent;
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${bucket.dayLabel} ${Money.format(bucket.amountPaisa)}',
      child: PressScale(
        scale: 0.95,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  width: 26,
                  height: capsuleHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: trackColor,
                      borderRadius: BorderRadius.circular(999),
                      border: isSelected
                          ? Border.all(
                              color: AppColors.apricot,
                              width: 1.5,
                            )
                          : null,
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: AppMotion.durationFor(
                          context,
                          AppMotion.state,
                        ),
                        curve: AppMotion.decelerate,
                        width: 26,
                        height: fillRatio > 0
                            ? capsuleHeight * fillRatio
                            : (isSelected ? 12 : 0),
                        decoration: BoxDecoration(
                          color: fillRatio > 0
                              ? activeBarColor
                              : (isSelected
                                  ? AppColors.apricot.withAlpha(180)
                                  : Colors.transparent),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedContainer(
                  duration: AppMotion.durationFor(context, AppMotion.snappy),
                  curve: AppMotion.decelerate,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isDark ? AppColors.apricot : AppColors.obsidian)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    bucket.shortLetter,
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected
                          ? (isDark ? AppColors.obsidian : Colors.white)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
