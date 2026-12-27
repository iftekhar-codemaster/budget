import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers/repository_providers.dart';

class AppShellScreen extends ConsumerWidget {
  const AppShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const List<_NavDestinationItem> _items = <_NavDestinationItem>[
    _NavDestinationItem(
      key: ValueKey<String>('nav_home'),
      label: 'Home',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
    ),
    _NavDestinationItem(
      key: ValueKey<String>('nav_khata'),
      label: 'Khata',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
    _NavDestinationItem(
      key: ValueKey<String>('nav_wallets'),
      label: 'Wallets',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    _NavDestinationItem(
      key: ValueKey<String>('nav_budget'),
      label: 'Budget',
      icon: Icons.pie_chart_outline_rounded,
      selectedIcon: Icons.pie_chart_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debtSummary = ref.watch(debtSummaryProvider);
    final pendingCount = debtSummary.pendingResolutionEntries.length;
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 360;
            final outerHorizontalMargin = isCompact ? 12.0 : 20.0;
            final innerHorizontalPadding = isCompact ? 8.0 : 10.0;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                outerHorizontalMargin,
                0,
                outerHorizontalMargin,
                14,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    height: 64,
                    padding: EdgeInsets.symmetric(
                      horizontal: innerHorizontalPadding,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.obsidian,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withAlpha(20),
                        width: 1,
                      ),
                      boxShadow: AppColors.floatingPillShadow,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < _items.length; i++)
                          Flexible(
                            fit: FlexFit.loose,
                            child: _FloatingNavPillItem(
                              item: _items[i],
                              isSelected: currentIndex == i,
                              isCompact: isCompact,
                              badgeCount: i == 1 ? pendingCount : 0,
                              onTap: () {
                                navigationShell.goBranch(
                                  i,
                                  initialLocation: i == currentIndex,
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NavDestinationItem {
  const _NavDestinationItem({
    required this.key,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final ValueKey<String> key;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _FloatingNavPillItem extends StatelessWidget {
  const _FloatingNavPillItem({
    required this.item,
    required this.isSelected,
    required this.isCompact,
    required this.badgeCount,
    required this.onTap,
  });

  final _NavDestinationItem item;
  final bool isSelected;
  final bool isCompact;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = isSelected
        ? AppColors.obsidian
        : Colors.white.withAlpha(185);

    Widget iconWidget = Icon(
      isSelected ? item.selectedIcon : item.icon,
      size: isSelected ? 20 : 22,
      color: iconColor,
    );

    if (badgeCount > 0) {
      iconWidget = Badge(
        isLabelVisible: true,
        backgroundColor: AppColors.apricot,
        textColor: AppColors.obsidian,
        label: Text(
          '$badgeCount',
          style: AppTheme.textStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.obsidian,
            fontFeatures: AppColors.tabularFigures,
          ),
        ),
        child: iconWidget,
      );
    }

    final horizontalPadding = isSelected
        ? (isCompact ? 12.0 : 14.0)
        : (isCompact ? 8.0 : 12.0);

    return Semantics(
      label: item.label,
      button: true,
      selected: isSelected,
      child: Tooltip(
        message: item.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: item.key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            splashColor: Colors.white.withAlpha(24),
            highlightColor: Colors.white.withAlpha(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.lightSurface : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    iconWidget,
                    if (isSelected) ...[
                      SizedBox(width: isCompact ? 5 : 7),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            item.label,
                            maxLines: 1,
                            style: AppTheme.textStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.obsidian,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
