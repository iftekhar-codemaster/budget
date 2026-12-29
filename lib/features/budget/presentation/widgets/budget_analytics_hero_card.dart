import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/default_categories.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../domain/services/ledger_calculator.dart';

/// Dark obsidian `#141519` analytics hero card featuring the cycle window,
/// `'Loans excluded'` badge, multi-segment `CustomPaint` Donut Chart,
/// 2x2 Category Legend (top 4 categories), and explicit loan-vs-budget
/// coupling note.
class BudgetAnalyticsHeroCard extends StatelessWidget {
  const BudgetAnalyticsHeroCard({
    super.key,
    required this.status,
    required this.cycleStartDay,
    this.onEditPlan,
  });

  final BudgetStatusSummary status;
  final int cycleStartDay;
  final VoidCallback? onEditPlan;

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

  static String formatCycleRange(DateTime start, DateTime end) {
    final s = '${_monthNames[start.month - 1]} ${start.day}';
    final e = '${_monthNames[end.month - 1]} ${end.day}';
    return '$s – $e';
  }

  @override
  Widget build(BuildContext context) {
    final totalSpent = status.spentThisCyclePaisa;
    final slices = <_DonutSlice>[];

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

    final topFour = slices.take(4).toList();
    final remainingPositive = math.max(0, status.remainingBudgetPaisa);
    final cycleRange = formatCycleRange(
      status.plan.startDate,
      status.plan.endDate,
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: Colors.white.withAlpha(20),
          width: 1,
        ),
        boxShadow: AppColors.floatingPillShadow,
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.obsidianElevated,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withAlpha(18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.date_range_rounded,
                          size: 14,
                          color: AppColors.indigoEnd,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Cycle: $cycleRange',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.textStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (onEditPlan != null) ...[
                const SizedBox(width: 8),
                Material(
                  color: AppColors.obsidianElevated,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    onTap: onEditPlan,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withAlpha(20),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Edit',
                            style: AppTheme.textStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.paboGreen.withAlpha(32),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.paboGreen.withAlpha(80),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      size: 13,
                      color: AppColors.paboGreen,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Loans excluded',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.textStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.paboGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Resets on Day $cycleStartDay of each month',
                style: AppTheme.textStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withAlpha(165),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWideCard = constraints.maxWidth >= 560;
              final donutWidget = _buildDonut(context, totalSpent, slices);
              final legendWidget = _buildLegendGrid(topFour);
              final cycleStatsRow = _buildCycleStatsColumn(
                totalSpent: totalSpent,
                remainingPositive: remainingPositive,
              );

              if (isWideCard) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    donutWidget,
                    const SizedBox(width: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildWideStatsStrip(
                            totalSpent: totalSpent,
                            remainingPositive: remainingPositive,
                          ),
                          const SizedBox(height: 12),
                          legendWidget,
                        ],
                      ),
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      donutWidget,
                      const SizedBox(width: 16),
                      Expanded(child: cycleStatsRow),
                    ],
                  ),
                  const SizedBox(height: 16),
                  legendWidget,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.obsidianElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withAlpha(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.apricot,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Loans (Pabo/Debo) excluded · Only expenses & fees count',
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withAlpha(205),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonut(
    BuildContext context,
    int totalSpent,
    List<_DonutSlice> slices,
  ) {
    final spatial = AppMotion.spatialEnabled(context);
    return SizedBox(
      width: 136,
      height: 136,
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: spatial ? 0.0 : 1.0, end: 1.0),
          duration: AppMotion.durationFor(context, AppMotion.chart),
          curve: AppMotion.decelerate,
          builder: (context, sweepProgress, child) {
            return CustomPaint(
              painter: _CategoryDonutPainter(
                slices: slices,
                emptyTrackColor: Colors.white.withAlpha(30),
                sweepProgress: spatial ? sweepProgress : 1.0,
              ),
              child: child,
            );
          },
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedPaisaText(
                      paisa: totalSpent,
                      style: AppTheme.textStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Cycle Spent',
                    style: AppTheme.textStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withAlpha(165),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCycleStatsColumn({
    required int totalSpent,
    required int remainingPositive,
  }) {
    final isOver = status.isOverBudget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Monthly Cap',
          style: AppTheme.textStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withAlpha(160),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedPaisaText(
            paisa: status.plan.totalLimitPaisa,
            style: AppTheme.textStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFeatures: AppColors.tabularFigures,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isOver ? 'Over Cap By' : 'Remaining',
          style: AppTheme.textStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withAlpha(160),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedPaisaText(
            paisa: isOver
                ? status.remainingBudgetPaisa.abs()
                : remainingPositive,
            style: AppTheme.textStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: isOver ? AppColors.coralNegative : AppColors.paboGreen,
              fontFeatures: AppColors.tabularFigures,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${status.remainingDaysInCycle} ${status.remainingDaysInCycle == 1 ? 'day' : 'days'} left in cycle',
          style: AppTheme.textStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.apricot,
            fontFeatures: AppColors.tabularFigures,
          ),
        ),
      ],
    );
  }

  Widget _buildWideStatsStrip({
    required int totalSpent,
    required int remainingPositive,
  }) {
    final isOver = status.isOverBudget;
    return Row(
      children: [
        Expanded(
          child: _ObsidianStatChip(
            label: 'Monthly Cap',
            paisa: status.plan.totalLimitPaisa,
            valueColor: Colors.white,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ObsidianStatChip(
            label: isOver ? 'Over Cap By' : 'Remaining',
            paisa: isOver
                ? status.remainingBudgetPaisa.abs()
                : remainingPositive,
            valueColor: isOver ? AppColors.coralNegative : AppColors.paboGreen,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ObsidianStatChip(
            label: 'Cycle Pace',
            value: '${status.remainingDaysInCycle}d left',
            valueColor: AppColors.apricot,
          ),
        ),
      ],
    );
  }

  Widget _buildLegendGrid(List<_DonutSlice> topFour) {
    if (topFour.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.obsidianElevated,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withAlpha(14)),
        ),
        child: Text(
          'No expenses recorded in this cycle yet. Tap + or Quick Log to track spending.',
          style: AppTheme.textStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: Colors.white.withAlpha(175),
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < topFour.length; i += 2) {
      final left = topFour[i];
      final right = i + 1 < topFour.length ? topFour[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < topFour.length ? 8 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _LegendTile(slice: left)),
                const SizedBox(width: 8),
                Expanded(
                  child: right != null
                      ? _LegendTile(slice: right)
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
      children: rows,
    );
  }
}

class _ObsidianStatChip extends StatelessWidget {
  const _ObsidianStatChip({
    required this.label,
    this.value,
    this.paisa,
    required this.valueColor,
  });

  final String label;
  final String? value;
  final int? paisa;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final textStyle = AppTheme.textStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w800,
      color: valueColor,
      fontFeatures: AppColors.tabularFigures,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.obsidianElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withAlpha(14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.textStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white.withAlpha(160),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: paisa != null
                ? AnimatedPaisaText(paisa: paisa!, style: textStyle)
                : Text(value ?? '', style: textStyle),
          ),
        ],
      ),
    );
  }
}

class _LegendTile extends StatelessWidget {
  const _LegendTile({required this.slice});

  final _DonutSlice slice;

  @override
  Widget build(BuildContext context) {
    final pct = (slice.share * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.obsidianElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withAlpha(14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: slice.category.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  slice.category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withAlpha(220),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Money.format(slice.amountPaisa),
                    style: AppTheme.textStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$pct%',
                style: AppTheme.textStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withAlpha(165),
                  fontFeatures: AppColors.tabularFigures,
                ),
              ),
            ],
          ),
        ],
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
    this.sweepProgress = 1.0,
  });

  final List<_DonutSlice> slices;
  final Color emptyTrackColor;
  final double sweepProgress;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 17.0;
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

    final clampedSweep = sweepProgress.clamp(0.0, 1.0);
    if (clampedSweep <= 0.0) {
      final trackPaint = Paint()
        ..color = emptyTrackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, trackPaint);
      return;
    }

    final gapRadians = slices.length > 1 ? 0.045 : 0.0;
    final totalAvailableAngle = (2 * math.pi) - (gapRadians * slices.length);
    final maxAnimatedAngle = (2 * math.pi) * clampedSweep;
    var startAngle = -math.pi / 2;
    var consumedAngle = 0.0;

    for (final slice in slices) {
      if (consumedAngle >= maxAnimatedAngle) break;
      final fullSweep = math.max(0.025, totalAvailableAngle * slice.share);
      final remainingAngle = maxAnimatedAngle - consumedAngle;
      final drawSweep = math.min(fullSweep, remainingAngle);
      if (drawSweep > 0) {
        final paint = Paint()
          ..color = slice.category.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt;
        canvas.drawArc(rect, startAngle, drawSweep, false, paint);
      }
      startAngle += fullSweep + gapRadians;
      consumedAngle += fullSweep + gapRadians;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutPainter oldDelegate) {
    if (oldDelegate.slices.length != slices.length ||
        oldDelegate.emptyTrackColor != emptyTrackColor ||
        oldDelegate.sweepProgress != sweepProgress) {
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
