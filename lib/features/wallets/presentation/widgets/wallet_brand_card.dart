import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../domain/models/wallet.dart';

/// R1-styled wallet card (`#FFFFFF` / `darkCard` `24px` surface with hairline
/// border, circular brand icon badge, `Default` pill, tabular balance, and
/// pill quick actions `+ Expense`, `+ Allowance`, `Transfer`).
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
    final cardSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;

    return Container(
      key: ValueKey<String>('wallet_card_${wallet.id}'),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.hairlineFor(brightness),
          width: 1,
        ),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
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
                  color: brandColor.withAlpha(isDark ? 44 : 24),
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
                          style: AppTheme.textStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (wallet.isDefault)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainerFor(brightness),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Default',
                              style: AppTheme.textStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.onPrimaryContainerFor(
                                  brightness,
                                ),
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
                      style: AppTheme.textStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 116),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: AnimatedPaisaText(
                    paisa: wallet.balancePaisa,
                    style: AppTheme.textStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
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
              PressScale(
                child: TextButton.icon(
                  onPressed: onAddExpense,
                  style: TextButton.styleFrom(
                    backgroundColor: isDark
                        ? surfaceContainer
                        : AppColors.coralSoft.withAlpha(170),
                    foregroundColor: deboColor,
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    textStyle: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.remove_circle_outline, size: 15),
                  label: const Text('+ Expense'),
                ),
              ),
              PressScale(
                child: TextButton.icon(
                  onPressed: onAddIncome,
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.primaryContainerFor(brightness),
                    foregroundColor:
                        AppColors.onPrimaryContainerFor(brightness),
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    textStyle: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline, size: 15),
                  label: const Text('+ Allowance'),
                ),
              ),
              PressScale(
                child: TextButton.icon(
                  onPressed: onTransfer,
                  style: TextButton.styleFrom(
                    backgroundColor: isDark
                        ? surfaceContainer
                        : AppColors.mintSoft.withAlpha(180),
                    foregroundColor: paboColor,
                    visualDensity: VisualDensity.compact,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    textStyle: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                  label: const Text('Transfer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
