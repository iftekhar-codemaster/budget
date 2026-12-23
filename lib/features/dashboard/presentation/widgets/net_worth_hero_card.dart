import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/models/wallet.dart';

/// Displays Available Now (Cash + bKash + Nagad), per-wallet brand pills,
/// Pabo / Debo summary, and Effective Money (Available + Pabo - Debo).
class NetWorthHeroCard extends ConsumerWidget {
  const NetWorthHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availablePaisa = ref.watch(totalAvailableBalanceProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };
    final effectivePaisa = availablePaisa + debtSummary.netPositionPaisa;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: brightness == Brightness.light
                ? [
                    AppColors.lightSurface,
                    AppColors.primarySeed.withAlpha(10),
                  ]
                : [
                    AppColors.darkCard,
                    AppColors.accentTeal.withAlpha(18),
                  ],
          ),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Available Now (Cash + bKash + Nagad)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withAlpha(24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accentColor.withAlpha(70)),
                  ),
                  child: Text(
                    'Liquid',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(availablePaisa),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  fontFeatures: AppColors.tabularFigures,
                ),
              ),
            ),
            if (wallets.isNotEmpty) ...[
              const SizedBox(height: 7),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < wallets.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _WalletMiniPill(wallet: wallets[i]),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: _MetricPill(
                    label: 'Pabo (To Receive)',
                    value: Money.format(debtSummary.totalPaboPaisa),
                    color: paboColor,
                    icon: Icons.north_east_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricPill(
                    label: 'Debo (To Pay)',
                    value: Money.format(debtSummary.totalDeboPaisa),
                    color: deboColor,
                    icon: Icons.south_west_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: accentColor.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withAlpha(55)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.account_balance_rounded,
                    size: 16,
                    color: accentColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Effective Money (Available + Pabo - Debo)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    Money.format(effectivePaisa),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppColors.tabularFigures,
                      color: effectivePaisa >= 0 ? accentColor : deboColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletMiniPill extends StatelessWidget {
  const _WalletMiniPill({required this.wallet});

  final Wallet wallet;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = wallet.color;
    final textColor = brightness == Brightness.light
        ? Color.lerp(color, Colors.black, 0.18) ?? color
        : color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(brightness == Brightness.light ? 20 : 26),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(wallet.type.icon, size: 14, color: textColor),
          const SizedBox(width: 5),
          Text(
            '${wallet.name}: ${Money.format(wallet.balancePaisa)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: AppColors.tabularFigures,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withAlpha(brightness == Brightness.light ? 18 : 26),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                fontFeatures: AppColors.tabularFigures,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
