import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../domain/models/wallet.dart';

/// Branded fintech card for `Hand Cash`, `bKash`, `Nagad`, or a Custom Wallet.
///
/// Preserves bare `Text(wallet.name)` exclusively as the card title so widget
/// tests asserting `find.text('bKash')` / `find.text('Hand Cash')` match once.
class WalletBrandCard extends StatelessWidget {
  const WalletBrandCard({
    super.key,
    required this.wallet,
    required this.onAddExpense,
    required this.onAddIncome,
    required this.onTransfer,
  });

  final Wallet wallet;
  final VoidCallback onAddExpense;
  final VoidCallback onAddIncome;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final brandColor = wallet.color;
    final surfaceBase = isDark ? AppColors.darkCard : AppColors.lightSurface;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: brandColor.withAlpha(isDark ? 105 : 90),
          width: 1.1,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              brandColor.withAlpha(isDark ? 38 : 22),
              surfaceBase,
            ],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: brandColor.withAlpha(isDark ? 42 : 28),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: brandColor.withAlpha(isDark ? 70 : 50),
                    ),
                  ),
                  child: Icon(wallet.type.icon, color: brandColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            wallet.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (wallet.isDefault)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: brandColor.withAlpha(isDark ? 36 : 24),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Default',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: brandColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        wallet.accountNumber?.isNotEmpty == true
                            ? wallet.accountNumber!
                            : 'Personal Wallet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      Money.format(wallet.balancePaisa),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: wallet.balancePaisa < 0
                            ? AppColors.deboCoral
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onAddExpense,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.deboCoral,
                    side: BorderSide(color: AppColors.deboCoral.withAlpha(90)),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.remove_circle_outline_rounded, size: 16),
                  label: const Text('+ Expense'),
                ),
                OutlinedButton.icon(
                  onPressed: onAddIncome,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.paboGreen,
                    side: BorderSide(color: AppColors.paboGreen.withAlpha(90)),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                  label: const Text('+ Allowance'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onTransfer,
                  style: FilledButton.styleFrom(
                    backgroundColor: brandColor.withAlpha(isDark ? 36 : 26),
                    foregroundColor: isDark ? brandColor : theme.colorScheme.onSurface,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  icon: Icon(
                    Icons.currency_exchange_rounded,
                    size: 16,
                    color: brandColor,
                  ),
                  label: const Text('Cash-Out / Transfer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
