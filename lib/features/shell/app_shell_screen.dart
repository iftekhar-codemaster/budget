import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers/repository_providers.dart';

class AppShellScreen extends ConsumerStatefulWidget {
  const AppShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends ConsumerState<AppShellScreen>
    with WidgetsBindingObserver {
  DateTime? _lastAutoSyncAt;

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
    _NavDestinationItem(
      key: ValueKey<String>('nav_profile'),
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _maybeTriggerLiveSync();
    }
  }

  void _maybeTriggerLiveSync() {
    if (!mounted) return;
    final env = ref.read(appEnvironmentProvider);
    final demoOverride = ref.read(demoModeOverrideProvider);
    if (!env.isNeonLive || demoOverride) return;

    final now = DateTime.now();
    if (_lastAutoSyncAt != null &&
        now.difference(_lastAutoSyncAt!) < const Duration(seconds: 4)) {
      return;
    }
    _lastAutoSyncAt = now;
    unawaited(ref.read(syncRefreshProvider)());
  }

  @override
  Widget build(BuildContext context) {
    final debtSummary = ref.watch(debtSummaryProvider);
    final pendingCount = debtSummary.pendingResolutionEntries.length;
    final currentIndex = widget.navigationShell.currentIndex;

    return Scaffold(
      extendBody: true,
      body: widget.navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isUltraCompact = constraints.maxWidth < 340;
            final isCompact = constraints.maxWidth < 380;
            final outerHorizontalMargin =
                isUltraCompact ? 12.0 : (isCompact ? 16.0 : 22.0);
            final innerHorizontalPadding =
                isUltraCompact ? 8.0 : (isCompact ? 10.0 : 12.0);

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
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Container(
                    height: 62,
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
                          _FloatingNavPillItem(
                            item: _items[i],
                            isSelected: currentIndex == i,
                            isUltraCompact: isUltraCompact,
                            badgeCount: i == 1 ? pendingCount : 0,
                            onTap: () {
                              if (i != currentIndex) {
                                _maybeTriggerLiveSync();
                              }
                              widget.navigationShell.goBranch(
                                i,
                                initialLocation: i == currentIndex,
                              );
                            },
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
    required this.isUltraCompact,
    required this.badgeCount,
    required this.onTap,
  });

  final _NavDestinationItem item;
  final bool isSelected;
  final bool isUltraCompact;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = isSelected
        ? AppColors.obsidian
        : Colors.white.withAlpha(190);

    Widget iconWidget = Icon(
      isSelected ? item.selectedIcon : item.icon,
      size: 22,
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
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: isUltraCompact ? 44 : 50,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.lightSurface : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: iconWidget,
            ),
          ),
        ),
      ),
    );
  }
}
