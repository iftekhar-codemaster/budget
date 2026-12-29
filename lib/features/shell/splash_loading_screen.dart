import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_primitives.dart';
import '../../core/widgets/hisab_mate_logo.dart';

/// Branded in-app splash screen shown while live Neon session restoration and
/// `/v1/bootstrap` complete on cold start, preventing any flash of zeroed data.
class SplashLoadingScreen extends StatelessWidget {
  const SplashLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.lightCanvas,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EntranceReveal(
                  child: HisabMateLogo(size: 76, borderRadius: 22),
                ),
                const SizedBox(height: 18),
                Text(
                  'HisabMate',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Hostel Khata • Wallets • Budget',
                  textAlign: TextAlign.center,
                  style: AppTheme.textStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: 160,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: isDark
                          ? AppColors.darkSurfaceContainer
                          : AppColors.lightSurfaceContainerHigh,
                      color: AppColors.indigoStart,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Syncing your hostel ledger...',
                  textAlign: TextAlign.center,
                  style: AppTheme.textStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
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
