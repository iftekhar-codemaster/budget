import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_primitives.dart';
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
            final pillWidth = isUltraCompact ? 48.0 : 50.0;
            const pillHeight = 48.0;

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
                      vertical: 6,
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
                    child: LayoutBuilder(
                      builder: (context, trackConstraints) {
                        final itemCount = _items.length;
                        final rawGap = itemCount > 1
                            ? (trackConstraints.maxWidth -
                                    itemCount * pillWidth) /
                                (itemCount - 1)
                            : 0.0;
                        final slotGap = rawGap > 0 ? rawGap : 0.0;
                        final safeIndex = currentIndex.clamp(0, itemCount - 1);
                        final indicatorLeft =
                            safeIndex * (pillWidth + slotGap);

                        return Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.centerLeft,
                          children: [
                            AnimatedPositioned(
                              duration: AppMotion.durationFor(
                                context,
                                AppMotion.navPill,
                              ),
                              curve: AppMotion.decelerate,
                              left: indicatorLeft,
                              top: 0,
                              width: pillWidth,
                              height: pillHeight,
                              child: const IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: AppColors.lightSurface,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < itemCount; i++)
                                  _FloatingNavPillItem(
                                    item: _items[i],
                                    isSelected: currentIndex == i,
                                    width: pillWidth,
                                    height: pillHeight,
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
                          ],
                        );
                      },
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
    required this.width,
    required this.height,
    required this.badgeCount,
    required this.onTap,
  });

  final _NavDestinationItem item;
  final bool isSelected;
  final double width;
  final double height;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final targetColor = isSelected
        ? AppColors.obsidian
        : Colors.white.withAlpha(190);
    final spatial = AppMotion.spatialEnabled(context);

    final iconWidget = AnimatedScale(
      scale: spatial && isSelected ? 1.06 : 1.0,
      duration: AppMotion.durationFor(context, AppMotion.snappy),
      curve: AppMotion.decelerate,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(begin: targetColor, end: targetColor),
        duration: AppMotion.durationFor(context, AppMotion.snappy),
        curve: AppMotion.decelerate,
        builder: (context, animatedColor, _) {
          return Icon(
            isSelected ? item.selectedIcon : item.icon,
            size: 22,
            color: animatedColor ?? targetColor,
          );
        },
      ),
    );

    final iconWithBadge = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        iconWidget,
        Positioned(
          top: -6,
          right: -10,
          child: AnimatedSwitcher(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            switchInCurve: AppMotion.decelerate,
            switchOutCurve: AppMotion.exit,
            transitionBuilder: (child, animation) {
              if (!spatial) {
                return FadeTransition(opacity: animation, child: child);
              }
              return ScaleTransition(
                scale: animation,
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: badgeCount > 0
                ? Badge(
                    key: ValueKey<int>(badgeCount),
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
                  )
                : const SizedBox.shrink(key: ValueKey<int>(0)),
          ),
        ),
      ],
    );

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
            child: PressScale(
              scale: 0.92,
              child: SizedBox(
                width: width,
                height: height,
                child: Center(child: iconWithBadge),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
