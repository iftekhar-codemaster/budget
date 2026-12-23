import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../domain/services/ledger_calculator.dart';

/// Zero-dependency CustomPainter circular/arc gauge displaying today's
/// Safe-to-Spend allowance, today's spending status, and cycle remaining days.
class SafeToSpendGauge extends StatelessWidget {
  const SafeToSpendGauge({
    super.key,
    required this.status,
  });

  final BudgetStatusSummary status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 48 : 105);
    final isOverBudget = status.isOverBudget;
    final isDailyOverspent =
        status.spentTodayPaisa > status.safeToSpendTodayPaisa;

    final Color gaugeColor;
    if (isOverBudget) {
      gaugeColor = AppColors.deboCoral;
    } else if (isDailyOverspent || status.progressRatio >= 0.85) {
      gaugeColor = AppColors.warningAmber;
    } else {
      gaugeColor = AppColors.accentTeal;
    }

    final Color safeTodayColor =
        isOverBudget ? AppColors.deboCoral : AppColors.paboGreen;

    final Color? spentTodayHighlight = isDailyOverspent
        ? (isOverBudget ? AppColors.deboCoral : AppColors.warningAmber)
        : null;

    final usedPercent = (status.progressRatio * 100).clamp(0, 999).round();

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox(
                width: 220,
                height: 170,
                child: CustomPaint(
                  painter: _SafeToSpendArcPainter(
                    progress: status.progressRatio.clamp(0.0, 1.0),
                    activeColor: gaugeColor,
                    trackColor: theme.colorScheme.outlineVariant.withAlpha(80),
                  ),
                  child: Align(
                    alignment: const Alignment(0, 0.15),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Safe Today',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              Money.format(status.safeToSpendTodayPaisa),
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: safeTodayColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: gaugeColor.withAlpha(28),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isOverBudget
                                  ? 'Over Monthly Cap'
                                  : '$usedPercent% of cycle used',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: gaugeColor,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _GaugeMetricTile(
                    label: 'Spent Today',
                    value: Money.format(status.spentTodayPaisa),
                    highlightColor: spentTodayHighlight,
                    badgeText: isDailyOverspent ? 'Over daily pace' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GaugeMetricTile(
                    label: 'Remaining Cycle Allowance',
                    value: Money.format(status.remainingBudgetPaisa),
                    valueColor: isOverBudget
                        ? AppColors.deboCoral
                        : AppColors.paboGreen,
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
                    value: Money.format(status.plan.totalLimitPaisa),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'Spent: ${Money.format(status.spentThisCyclePaisa)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'Target: ${Money.format(status.plan.totalLimitPaisa)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Note: Loans (Pabo/Debo) never inflate your personal spending!',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugeMetricTile extends StatelessWidget {
  const _GaugeMetricTile({
    required this.label,
    required this.value,
    this.highlightColor,
    this.valueColor,
    this.badgeText,
  });

  final String label;
  final String value;
  final Color? highlightColor;
  final Color? valueColor;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveValueColor = highlightColor ?? valueColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlightColor != null
            ? highlightColor!.withAlpha(isDark ? 24 : 20)
            : theme.colorScheme.surfaceContainerHighest.withAlpha(
                isDark ? 90 : 120,
              ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlightColor != null
              ? highlightColor!.withAlpha(140)
              : theme.colorScheme.outlineVariant.withAlpha(isDark ? 40 : 90),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: effectiveValueColor,
              ),
            ),
          ),
          if (badgeText != null) ...[
            const SizedBox(height: 2),
            Text(
              badgeText!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: highlightColor,
                fontWeight: FontWeight.w700,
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
    final strokeWidth = 14.0;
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

      // Draw a crisp knob indicator at the tip of the active arc.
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
