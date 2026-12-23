import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/models/wallet.dart';

/// Material You Hero Balance Card (inspired by Budget Manager Pro):
/// Deep botanical emerald container with Total Balance, subtle wallet pills,
/// Effective Money pill, embedded crisp inset Safe-to-Spend + Pabo/Debo panel,
/// and monthly cycle pace bar.
class NetWorthHeroCard extends ConsumerWidget {
  const NetWorthHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availablePaisa = ref.watch(totalAvailableBalanceProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final budgetStatus = ref.watch(budgetStatusProvider);
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };
    final effectivePaisa = availablePaisa + debtSummary.netPositionPaisa;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final hairline = AppColors.hairlineFor(brightness);
    final insetSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;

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

    return Container(
      decoration: BoxDecoration(
        color: AppColors.primarySeed,
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Balance + Effective Money Pill
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total balance',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withAlpha(205),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(availablePaisa),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.7,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 148),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Net ',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white.withAlpha(205),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                Money.format(effectivePaisa),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Quiet translucent per-wallet pills
          if (wallets.isNotEmpty) ...[
            const SizedBox(height: 8),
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

          const SizedBox(height: 10),

          // Embedded crisp white inset panel (Safe to Spend + Pabo / Debo)
          Container(
            decoration: BoxDecoration(
              color: insetSurface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                if (budgetStatus != null) ...[
                  InkWell(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    onTap: () => context.go('/budget'),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainerFor(brightness),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.bolt_rounded,
                              size: 17,
                              color: AppColors.onPrimaryContainerFor(
                                brightness,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Safe to Spend Today',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    Money.format(
                                      budgetStatus.safeToSpendTodayPaisa,
                                    ),
                                    style: theme.textTheme.titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          fontFeatures:
                                              AppColors.tabularFigures,
                                        ),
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
                                '${budgetStatus.remainingDaysInCycle}d left',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                isOverToday ? 'Over pace' : 'On track',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isOverToday ? warningColor : paboColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, thickness: 1, color: hairline),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _InsetDebtStat(
                            label: 'Pabo (To Receive)',
                            value: Money.format(debtSummary.totalPaboPaisa),
                            color: paboColor,
                          ),
                        ),
                        VerticalDivider(
                          width: 18,
                          thickness: 1,
                          color: hairline,
                        ),
                        Expanded(
                          child: _InsetDebtStat(
                            label: 'Debo (To Pay)',
                            value: Money.format(debtSummary.totalDeboPaisa),
                            color: deboColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Monthly spend pace bar inside the emerald hero
          if (budgetStatus != null) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${Money.format(budgetStatus.spentThisCyclePaisa)} spent of ${Money.format(budgetStatus.plan.totalLimitPaisa)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withAlpha(225),
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$pct% of cycle',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withAlpha(225),
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: barProgress,
                minHeight: 5,
                backgroundColor: Colors.white.withAlpha(60),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(26),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: wallet.color == AppColors.primarySeed
                  ? AppColors.primaryContainerLight
                  : wallet.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '${wallet.name}: ${Money.format(wallet.balancePaisa)}',
            style: const TextStyle(
              fontSize: 11,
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

class _InsetDebtStat extends StatelessWidget {
  const _InsetDebtStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              fontFeatures: AppColors.tabularFigures,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
