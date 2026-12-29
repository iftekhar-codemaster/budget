import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Canonical floating obsidian feedback toast (`#141519` pill/card with
/// `#F7C578` apricot Undo action) shared across Home, Khata, Wallets, Budget,
/// and Auth screens.
class AppToast {
  const AppToast._();

  static void show(
    BuildContext context, {
    required String message,
    String? undoLabel,
    VoidCallback? onUndo,
    Duration duration = const Duration(seconds: 4),
    bool isError = false,
    bool clearFloatingNav = true,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    showWithMessenger(
      messenger,
      message: message,
      undoLabel: undoLabel,
      onUndo: onUndo,
      duration: duration,
      isError: isError,
      clearFloatingNav: clearFloatingNav,
    );
  }

  static void showWithMessenger(
    ScaffoldMessengerState messenger, {
    required String message,
    String? undoLabel,
    VoidCallback? onUndo,
    Duration duration = const Duration(seconds: 4),
    bool isError = false,
    bool clearFloatingNav = true,
  }) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.obsidian,
        elevation: 6,
        duration: duration,
        margin: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          clearFloatingNav ? 16 : 12,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isError
                ? AppColors.coralNegative.withAlpha(180)
                : Colors.white.withAlpha(24),
            width: 1,
          ),
        ),
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              size: 18,
              color: isError ? AppColors.coralNegative : AppColors.paboGreen,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.textStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        action: (undoLabel != null && onUndo != null)
            ? SnackBarAction(
                label: undoLabel,
                textColor: AppColors.apricot,
                onPressed: onUndo,
              )
            : null,
      ),
    );
  }
}
