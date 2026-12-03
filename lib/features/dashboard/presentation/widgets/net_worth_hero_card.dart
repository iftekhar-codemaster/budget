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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Available Now (Cash + bKash + Nagad)',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 2),
            Text(
              Money.format(availablePaisa),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            if (wallets.isNotEmpty) ...[
              const SizedBox(height: 8),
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
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricPill(
                    label: 'Pabo (To Receive)',
                    value: Money.format(debtSummary.totalPaboPaisa),
                    color: AppColors.paboGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricPill(
                    label: 'Debo (To Pay)',
                    value: Money.format(debtSummary.totalDeboPaisa),
                    color: AppColors.deboCoral,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.accentTeal.withAlpha(22),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance_rounded,
                    size: 16,
                    color: AppColors.accentTeal,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Effective Money (Available + Pabo - Debo)',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                      color: effectivePaisa >= 0
                          ? AppColors.accentTeal
                          : AppColors.deboCoral,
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
    final color = wallet.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(wallet.type.icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            '${wallet.name}: ${Money.format(wallet.balancePaisa)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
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
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
