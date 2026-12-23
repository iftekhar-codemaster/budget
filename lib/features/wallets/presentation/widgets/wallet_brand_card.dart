import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../domain/models/wallet.dart';

/// Clean Material You wallet card with soft circular brand icon badge,
/// crisp tabular balance, and minimal action buttons (`+ Expense`,
/// `+ Allowance`, `Transfer`).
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
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final brandColor = wallet.color;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);

    return Card(
      child: Padding(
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
                    color: brandColor.withAlpha(isDark ? 44 : 26),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(wallet.type.icon, color: brandColor, size: 21),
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
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (wallet.isDefault)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryContainerFor(
                                  brightness,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Default',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.onPrimaryContainerFor(
                                    brightness,
                                  ),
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
                        fontFeatures: AppColors.tabularFigures,
                        color: wallet.balancePaisa < 0
                            ? deboColor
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
                TextButton.icon(
                  onPressed: onAddExpense,
                  style: TextButton.styleFrom(
                    backgroundColor: surfaceContainer,
                    foregroundColor: deboColor,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.remove_circle_outline, size: 15),
                  label: const Text('+ Expense'),
                ),
                TextButton.icon(
                  onPressed: onAddIncome,
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.primaryContainerFor(brightness),
                    foregroundColor: AppColors.onPrimaryContainerFor(
                      brightness,
                    ),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline, size: 15),
                  label: const Text('+ Allowance'),
                ),
                TextButton.icon(
                  onPressed: onTransfer,
                  style: TextButton.styleFrom(
                    backgroundColor: surfaceContainer,
                    foregroundColor: paboColor,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                  label: const Text('Transfer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
