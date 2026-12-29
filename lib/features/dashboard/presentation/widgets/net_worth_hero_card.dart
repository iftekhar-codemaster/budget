import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../core/widgets/quick_log_sheet.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/models/wallet.dart';
import '../../../../domain/services/ledger_calculator.dart';
import '../../../budget/presentation/widgets/budget_plan_editor_sheet.dart';

/// R2 Stacked Wallet Balance Deck:
/// - `#F7C578` apricot top peek card (`Effective Net` + `Safe today` / debt summary)
/// - `#7B72F7`–`#9087FF` indigo gradient total-balance hero card (`28px` radius)
///   with wallet breakdown pills, `Pabo`/`Debo` status pill row, cycle spend bar,
///   and bottom-right notched obsidian **`Quick Log`** pill button.
class NetWorthHeroCard extends ConsumerWidget {
  const NetWorthHeroCard({super.key});

  static const double _peekOffset = 42.0;
  static const double _notchWidth = 138.0;
  static const double _notchHeight = 52.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availablePaisa = ref.watch(totalAvailableBalanceProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final budgetStatus = ref.watch(budgetStatusProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };

    final effectivePaisa = availablePaisa + debtSummary.netPositionPaisa;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;

    final pct = budgetStatus == null || budgetStatus.plan.totalLimitPaisa <= 0
        ? 0
        : ((budgetStatus.spentThisCyclePaisa /
                    budgetStatus.plan.totalLimitPaisa) *
                100)
            .round()
            .clamp(0, 999);
    final barProgress = budgetStatus == null
        ? 0.0
        : budgetStatus.progressRatio.clamp(0.0, 1.0);
    final isOverToday = budgetStatus != null &&
        budgetStatus.spentTodayPaisa > budgetStatus.safeToSpendTodayPaisa;

    void openBreakdownSheet() {
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (_) => _NetWorthAndSafePaceSheet(
          availablePaisa: availablePaisa,
          debtSummary: debtSummary,
          effectivePaisa: effectivePaisa,
          budgetStatus: budgetStatus,
          cycleStartDay: currentUser?.budgetCycleStartDay ?? 1,
        ),
      );
    }

    return EntranceReveal(
      child: Stack(
      clipBehavior: Clip.none,
      children: [
        // Back / Top Apricot Peek Card
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.apricot,
            borderRadius: BorderRadius.circular(28),
            boxShadow: isDark ? null : AppColors.lightCardShadow,
          ),
          padding: const EdgeInsets.fromLTRB(18, 11, 16, 36),
          child: Row(
            children: [
              Flexible(
                child: PressScale(
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      key: const ValueKey<String>('hero_effective_net_btn'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: openBreakdownSheet,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 2,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 15,
                                color: AppColors.obsidian,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Effective Net ',
                                style: AppTheme.textStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.obsidian.withAlpha(200),
                                ),
                              ),
                              AnimatedPaisaText(
                                paisa: effectivePaisa,
                                style: AppTheme.textStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.obsidian,
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                Icons.info_outline_rounded,
                                size: 13,
                                color: AppColors.obsidian.withAlpha(170),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: PressScale(
                    child: Material(
                      color: AppColors.obsidian.withAlpha(22),
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => context.go(
                          budgetStatus != null ? '/budget' : '/lending',
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              budgetStatus != null
                                  ? 'Safe today: ${Money.format(budgetStatus.safeToSpendTodayPaisa)}'
                                  : 'Net debt: ${Money.format(debtSummary.netPositionPaisa, showPlusSign: true)}',
                              maxLines: 1,
                              style: AppTheme.textStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.obsidian,
                                fontFeatures: AppColors.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Front Indigo Gradient Hero Card + Bottom-Right Notched Quick Log Button
        Padding(
          padding: const EdgeInsets.only(top: _peekOffset),
          child: Stack(
            children: [
              ClipPath(
                clipper: const _BottomRightNotchedCardClipper(
                  cornerRadius: 28,
                  notchWidth: _notchWidth,
                  notchHeight: _notchHeight,
                ),
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: AppColors.heroIndigoGradient,
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Total balance header + pace chip
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total balance',
                                  style: AppTheme.textStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withAlpha(215),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedPaisaText(
                                    paisa: availablePaisa,
                                    style: AppTheme.textStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.0,
                                      height: 1.12,
                                      color: Colors.white,
                                      fontFeatures: AppColors.tabularFigures,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (budgetStatus != null) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: PressScale(
                                child: Material(
                                  color: Colors.white.withAlpha(32),
                                  borderRadius: BorderRadius.circular(999),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: openBreakdownSheet,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.white.withAlpha(40),
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                color: isOverToday
                                                    ? AppColors.apricot
                                                    : AppColors.paboGreen,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              isOverToday
                                                  ? 'Over pace · ${budgetStatus.remainingDaysInCycle}d left'
                                                  : 'On track · ${budgetStatus.remainingDaysInCycle}d left',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: AppTheme.textStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                fontFeatures:
                                                    AppColors.tabularFigures,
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
                          ],
                        ],
                      ),

                      // Horizontal wallet breakdown pills
                      if (wallets.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0; i < wallets.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                _HeroWalletPill(wallet: wallets[i]),
                              ],
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // Compact Pabo / Debo status pill row
                      Row(
                        children: [
                          Expanded(
                            child: _DebtStatusPill(
                              label: 'Pabo (To Receive)',
                              paisa: debtSummary.totalPaboPaisa,
                              dotColor: AppColors.paboGreen,
                              onTap: () => context.go('/lending'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DebtStatusPill(
                              label: 'Debo (To Pay)',
                              paisa: debtSummary.totalDeboPaisa,
                              dotColor: AppColors.coralNegative,
                              onTap: () => context.go('/lending'),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Bottom cycle spend bar clearing the right Quick Log notch
                      Padding(
                        padding: const EdgeInsets.only(right: _notchWidth - 6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 38),
                          child: budgetStatus != null
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${Money.format(budgetStatus.spentThisCyclePaisa)} / ${Money.format(budgetStatus.plan.totalLimitPaisa)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.textStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  Colors.white.withAlpha(230),
                                              fontFeatures:
                                                  AppColors.tabularFigures,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '$pct%',
                                          style: AppTheme.textStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            fontFeatures:
                                                AppColors.tabularFigures,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    AnimatedProgressBar(
                                      value: barProgress,
                                      minHeight: 5,
                                      backgroundColor:
                                          Colors.white.withAlpha(56),
                                      color: AppColors.apricot,
                                    ),
                                  ],
                                )
                              : Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Loans excluded from budget',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.textStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withAlpha(215),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom-right Notched Obsidian Quick Log Pill Button
              Positioned(
                right: 0,
                bottom: 0,
                child: PressScale(
                  child: Material(
                    color: AppColors.obsidian,
                    borderRadius: BorderRadius.circular(999),
                    elevation: 3,
                    shadowColor: Colors.black.withAlpha(80),
                    child: InkWell(
                      key: const ValueKey<String>('hero_quick_log_btn'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        useRootNavigator: true,
                        isScrollControlled: true,
                        useSafeArea: true,
                        showDragHandle: true,
                        sheetAnimationStyle: AppMotion.sheetStyle(context),
                        builder: (_) => const QuickLogSheet(),
                      ),
                      child: Container(
                        width: 130,
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withAlpha(26),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.bolt_rounded,
                              size: 18,
                              color: AppColors.apricot,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Quick Log',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.textStyle(
                                  fontSize: 13,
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

class _HeroWalletPill extends StatelessWidget {
  const _HeroWalletPill({required this.wallet});

  final Wallet wallet;

  @override
  Widget build(BuildContext context) {
    final dotColor = wallet.color == AppColors.primarySeed
        ? AppColors.apricot
        : wallet.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(32),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${wallet.name}: ${Money.format(wallet.balancePaisa)}',
            style: AppTheme.textStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFeatures: AppColors.tabularFigures,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _DebtStatusPill extends StatelessWidget {
  const _DebtStatusPill({
    required this.label,
    required this.paisa,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final int paisa;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: Material(
        color: Colors.white.withAlpha(28),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withAlpha(34)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.textStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withAlpha(220),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedPaisaText(
                    paisa: paisa,
                    style: AppTheme.textStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppColors.tabularFigures,
                      color: Colors.white,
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

/// Clips a smooth concave pocket out of the bottom-right corner so the
/// obsidian `Quick Log` pill button nests directly into the indigo card.
class _BottomRightNotchedCardClipper extends CustomClipper<Path> {
  const _BottomRightNotchedCardClipper({
    required this.cornerRadius,
    required this.notchWidth,
    required this.notchHeight,
  });

  final double cornerRadius;
  final double notchWidth;
  final double notchHeight;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.min(cornerRadius, math.min(w, h) / 2);
    final nw = math.min(notchWidth, math.max(0.0, w - r - 24));
    final nh = math.min(notchHeight, math.max(0.0, h - r - 24));

    if (nw <= 24 || nh <= 24) {
      return Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Offset.zero & size,
            Radius.circular(r),
          ),
        );
    }

    const outerFillet = 16.0;
    const innerFillet = 22.0;

    return Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - nh - outerFillet)
      ..quadraticBezierTo(w, h - nh, w - outerFillet, h - nh)
      ..lineTo(w - nw + innerFillet, h - nh)
      ..quadraticBezierTo(w - nw, h - nh, w - nw, h - nh + innerFillet)
      ..lineTo(w - nw, h - outerFillet)
      ..quadraticBezierTo(w - nw, h, w - nw - outerFillet, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _BottomRightNotchedCardClipper oldClipper) {
    return cornerRadius != oldClipper.cornerRadius ||
        notchWidth != oldClipper.notchWidth ||
        notchHeight != oldClipper.notchHeight;
  }
}

class _NetWorthAndSafePaceSheet extends StatelessWidget {
  const _NetWorthAndSafePaceSheet({
    required this.availablePaisa,
    required this.debtSummary,
    required this.effectivePaisa,
    required this.budgetStatus,
    required this.cycleStartDay,
  });

  final int availablePaisa;
  final OverallDebtSummary debtSummary;
  final int effectivePaisa;
  final BudgetStatusSummary? budgetStatus;
  final int cycleStartDay;

  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String _shortDate(DateTime dt) => '${_months[dt.month - 1]} ${dt.day}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final hairline = AppColors.hairlineFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final accent = AppColors.accentFor(brightness);
    final status = budgetStatus;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'How Your Numbers Work',
                  style: AppTheme.textStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                    letterSpacing: -0.35,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerFor(brightness),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'EFFECTIVE NET FORMULA',
                        style: AppTheme.textStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _FormulaRow(
                        label: 'Total Wallet Balance',
                        value: Money.format(availablePaisa),
                      ),
                      _FormulaRow(
                        label: '+ Pabo (Roommates owe you)',
                        value: '+${Money.format(debtSummary.totalPaboPaisa)}',
                        valueColor: paboColor,
                      ),
                      _FormulaRow(
                        label: '− Debo (You owe roommates)',
                        value: '−${Money.format(debtSummary.totalDeboPaisa)}',
                        valueColor: deboColor,
                      ),
                      Divider(height: 16, color: hairline),
                      _FormulaRow(
                        label: '= Effective Net',
                        value: Money.format(effectivePaisa),
                        isBold: true,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "Lending ৳50 moves money from Wallet Cash to Pabo, so your Effective Net stays unchanged and your Monthly Budget isn't touched.",
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerFor(brightness),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'SAFE TODAY & CYCLE COUNTDOWN',
                          style: AppTheme.textStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: accent,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _FormulaRow(
                          label: 'Cycle Window (Reset Day $cycleStartDay)',
                          value:
                              '${_shortDate(status.plan.startDate)} – ${_shortDate(status.plan.endDate)}',
                        ),
                        _FormulaRow(
                          label: 'Cycle Progress',
                          value:
                              'Day ${status.currentDayOfCycle} of ${status.totalDaysInCycle} • ${status.remainingDaysInCycle}d left',
                        ),
                        _FormulaRow(
                          label: 'Remaining Budget',
                          value:
                              '${Money.format(status.remainingBudgetPaisa)} (${Money.format(status.plan.totalLimitPaisa)} − ${Money.format(status.spentThisCyclePaisa)})',
                        ),
                        Divider(height: 16, color: hairline),
                        _FormulaRow(
                          label: '= Safe Today',
                          value:
                              '${Money.format(status.safeToSpendTodayPaisa)}/day',
                          valueColor: status.isOverBudget ? deboColor : paboColor,
                          isBold: true,
                        ),
                        _FormulaRow(
                          label: 'Full-month base pace',
                          value:
                              '${Money.format(status.baseDailyBudgetPaisa)}/day',
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            BudgetPlanEditorSheet.show(
                              context,
                              plan: status.plan,
                              cycleStartDay: cycleStartDay,
                            );
                          },
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Adjust Budget & Cycle Reset Day'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormulaRow extends StatelessWidget {
  const _FormulaRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isBold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTheme.textStyle(
                fontSize: isBold ? 13.5 : 12.5,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
                color: isBold
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTheme.textStyle(
                fontSize: isBold ? 14 : 12.5,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
                color: valueColor ?? theme.colorScheme.onSurface,
                fontFeatures: AppColors.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
