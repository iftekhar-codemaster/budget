import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../domain/services/ledger_calculator.dart';

/// Cycle Progress & Daily Safe-to-Spend Gauge card styled in R1 tokens
/// (`#FFFFFF` `24px` surface in Light / `#1C1E26` in Dark, tabular numerals,
/// capsule cycle progress bar, and `'Over daily pace'` alert pill).
class SafeToSpendGauge extends StatelessWidget {
  const SafeToSpendGauge({
    super.key,
    required this.status,
  });

  final BudgetStatusSummary status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final hairline = AppColors.hairlineFor(brightness);
    final trackColor = AppColors.surfaceContainerFor(brightness);

    final isOverBudget = status.isOverBudget;
    final isDailyOverspent =
        status.spentTodayPaisa > status.safeToSpendTodayPaisa;

    final Color gaugeColor;
    if (isOverBudget) {
      gaugeColor = deboColor;
    } else if (isDailyOverspent || status.progressRatio >= 0.85) {
      gaugeColor = AppColors.apricot;
    } else {
      gaugeColor = paboColor;
    }

    final Color safeTodayColor = isOverBudget ? deboColor : paboColor;

    final Color? spentTodayHighlight = isDailyOverspent
        ? (isOverBudget ? AppColors.deboCoral : AppColors.warningAmber)
        : null;

    final usedPercent = (status.progressRatio * 100).clamp(0, 999).round();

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
          LayoutBuilder(
            builder: (context, constraints) {
              final titleWidget = Text(
                'Cycle Progress & Safe Pace',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.textStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                  letterSpacing: -0.25,
                ),
              );
              final pillWidget = Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isOverBudget
                      ? AppColors.coralSoft
                      : (isDailyOverspent
                          ? AppColors.apricotSoft
                          : AppColors.mintSoft),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isOverBudget
                      ? 'Over Monthly Cap'
                      : '$usedPercent% of cycle used',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isOverBudget
                        ? AppColors.coralNegative
                        : (isDailyOverspent
                            ? AppColors.apricotInk
                            : AppColors.mintPositive),
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              );
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              if (constraints.maxWidth < 320 || textScale > 1.15) {
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    titleWidget,
                    pillWidget,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleWidget),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.48,
                    ),
                    child: pillWidget,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 210,
              height: 142,
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: AppMotion.spatialEnabled(context)
                        ? 0.0
                        : status.progressRatio.clamp(0.0, 1.0),
                    end: status.progressRatio.clamp(0.0, 1.0),
                  ),
                  duration: AppMotion.durationFor(
                    context,
                    const Duration(milliseconds: 420),
                  ),
                  curve: AppMotion.decelerate,
                  builder: (context, animatedProgress, child) {
                    return TweenAnimationBuilder<Color?>(
                      tween: ColorTween(begin: gaugeColor, end: gaugeColor),
                      duration: AppMotion.durationFor(
                        context,
                        const Duration(milliseconds: 420),
                      ),
                      curve: AppMotion.decelerate,
                      builder: (context, animatedColor, _) {
                        return CustomPaint(
                          painter: _SafeToSpendArcPainter(
                            progress: animatedProgress,
                            activeColor: animatedColor ?? gaugeColor,
                            trackColor: trackColor,
                          ),
                          child: child,
                        );
                      },
                    );
                  },
                  child: Align(
                    alignment: const Alignment(0, 0.05),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Safe Today',
                            style: AppTheme.textStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedPaisaText(
                              paisa: status.safeToSpendTodayPaisa,
                              style: AppTheme.textStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                                fontFeatures: AppColors.tabularFigures,
                                color: safeTodayColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isOverBudget
                                ? 'Pause non-essential spends'
                                : 'Per-day allowance',
                            style: AppTheme.textStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _GaugeMetricTile(
                  label: 'Spent Today',
                  paisa: status.spentTodayPaisa,
                  highlightColor: spentTodayHighlight,
                  valueColor: isDailyOverspent
                      ? (isOverBudget ? deboColor : warningColor)
                      : null,
                  badgeText: isDailyOverspent ? 'Over daily pace' : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _GaugeMetricTile(
                  label: 'Remaining Cycle Allowance',
                  paisa: status.remainingBudgetPaisa,
                  valueColor: isOverBudget ? deboColor : paboColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _GaugeMetricTile(
                  label: 'Remaining Days',
                  value:
                      '${status.remainingDaysInCycle} ${status.remainingDaysInCycle == 1 ? 'day' : 'days'}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _GaugeMetricTile(
                  label: 'Cycle Target',
                  paisa: status.plan.totalLimitPaisa,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Spent: ${Money.format(status.spentThisCyclePaisa)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Target: ${Money.format(status.plan.totalLimitPaisa)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedProgressBar(
            value: status.progressRatio.clamp(0.0, 1.0),
            minHeight: 8,
            color: isOverBudget
                ? AppColors.coralNegative
                : (isDailyOverspent
                    ? AppColors.apricot
                    : AppColors.indigoStart),
            backgroundColor: trackColor,
          ),
        ],
      ),
    );
  }
}

class _GaugeMetricTile extends StatelessWidget {
  const _GaugeMetricTile({
    required this.label,
    this.value,
    this.paisa,
    this.highlightColor,
    this.valueColor,
    this.badgeText,
  });

  final String label;
  final String? value;
  final int? paisa;
  final Color? highlightColor;
  final Color? valueColor;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final effectiveValueColor = valueColor ?? highlightColor;
    final valueStyle = AppTheme.textStyle(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      fontFeatures: AppColors.tabularFigures,
      color: effectiveValueColor ?? theme.colorScheme.onSurface,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlightColor != null
            ? highlightColor!.withAlpha(isDark ? 24 : 20)
            : AppColors.surfaceContainerFor(brightness),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlightColor != null
              ? highlightColor!.withAlpha(160)
              : AppColors.hairlineFor(brightness),
        ),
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
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: paisa != null
                ? AnimatedPaisaText(paisa: paisa!, style: valueStyle)
                : Text(value ?? '', style: valueStyle),
          ),
          if (badgeText != null) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.obsidian,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badgeText!,
                style: AppTheme.textStyle(
                  fontSize: 10.5,
                  color: highlightColor ?? AppColors.warningAmber,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SafeToSpendArcPainter extends CustomPainter {
  const _SafeToSpendArcPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  final double progress;
  final Color activeColor;
  final Color trackColor;

  static const double _startAngle = 5 * math.pi / 6; // 150 deg
  static const double _totalSweep = 4 * math.pi / 3; // 240 deg

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 14.0;
    final radius = math.min(size.width, size.height) / 2 - strokeWidth;
    final center = Offset(size.width / 2, size.height * 0.56);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, _startAngle, _totalSweep, false, trackPaint);

    if (progress > 0) {
      final activeSweep = _totalSweep * progress.clamp(0.0, 1.0);
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(rect, _startAngle, activeSweep, false, activePaint);

      final tipAngle = _startAngle + activeSweep;
      final tipCenter = Offset(
        center.dx + radius * math.cos(tipAngle),
        center.dy + radius * math.sin(tipAngle),
      );
      canvas.drawCircle(
        tipCenter,
        4.5,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SafeToSpendArcPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}
