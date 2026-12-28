import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Reusable HisabMate Wallet brand mark.
///
/// Renders the rounded indigo squircle (`#7B72F7` → `#9087FF`) with the white
/// wallet icon and subtle apricot (`#F7C578`) clasp accent, or a translucent
/// white glass badge when placed over an indigo hero banner ([onGradientHero]).
class HisabMateLogo extends StatelessWidget {
  const HisabMateLogo({
    super.key,
    this.size = 44,
    this.borderRadius,
    this.onGradientHero = false,
  });

  final double size;
  final double? borderRadius;
  final bool onGradientHero;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? (size * 0.28);
    final iconSize = size * 0.56;
    final dotSize = (size * 0.22).clamp(6.0, 16.0);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: onGradientHero ? null : AppColors.heroIndigoGradient,
              color: onGradientHero ? Colors.white.withAlpha(42) : null,
              borderRadius: BorderRadius.circular(radius),
              boxShadow: onGradientHero ? null : AppColors.lightCardShadow,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.account_balance_wallet_rounded,
              color: Colors.white,
              size: iconSize,
            ),
          ),
          Positioned(
            right: -(dotSize * 0.14),
            bottom: -(dotSize * 0.14),
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: AppColors.apricot,
                shape: BoxShape.circle,
                border: Border.all(
                  color: onGradientHero
                      ? AppColors.indigoStart
                      : Theme.of(context).colorScheme.surface,
                  width: (size * 0.045).clamp(1.5, 2.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
