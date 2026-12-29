import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/counterparty_resolution_card.dart';
import '../../../core/widgets/hisab_mate_logo.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';
import 'widgets/net_worth_hero_card.dart';
import 'widgets/two_tap_roommate_bar.dart';

/// Home Overview (R2):
/// - Stacked wallet balance deck (`NetWorthHeroCard`: apricot peek + indigo hero
///   + bottom-right notched `Quick Log` obsidian pill)
/// - Apricot `CounterpartyResolutionCard` when synced entries are pending
/// - 4-column `#FFFFFF` `24px` quick action bar
/// - 2-Tap Instant Lend (`TwoTapRoommateBar`)
/// - Active Roommate Balances & Recent Hostel Activity (`#FFFFFF` `24px`)
/// - 7-day personal spending capsule bar card
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final demoOverride = ref.watch(demoModeOverrideProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final uid = ref.watch(activeUidProvider);
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final hairline = AppColors.hairlineFor(brightness);
    final cardSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);

    final contacts = switch (ref.watch(contactsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final transactions = switch (ref.watch(transactionsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <WalletTransaction>[],
    };
    final loanEntries = switch (ref.watch(allLoanEntriesStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <LoanEntry>[],
    };

    final activityFeed = _buildUnifiedFeed(
      uid: uid,
      contacts: contacts,
      wallets: wallets,
      transactions: transactions,
      loanEntries: loanEntries,
      brightness: brightness,
    );
    final topSummaries = debtSummary.contactSummaries.take(3).toList();
    final pendingEntries = debtSummary.pendingResolutionEntries;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const HisabMateLogo(size: 34, borderRadius: 11),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'HisabMate',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (env.isDemoMode || demoOverride) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.apricotSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.apricot.withAlpha(140),
                  ),
                ),
                child: Text(
                  'DEMO',
                  style: AppTheme.textStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.apricotInk,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          _HeaderIconCircle(
            tooltip: 'Toggle Theme',
            icon: brightness == Brightness.dark
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleLightDark(),
          ),
          const SizedBox(width: 8),
          _HeaderIconCircle(
            tooltip: 'Profile, QR & Nightly Reminder',
            icon: Icons.qr_code_2_rounded,
            onPressed: () => context.go('/profile'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          final maxContentWidth = isWide ? 840.0 : 600.0;
          final horizontalPadding = math.max(
            16.0,
            (constraints.maxWidth - maxContentWidth) / 2,
          );

          final balancesSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionHeader(
                title: 'Active Roommate Balances',
                actionLabel: 'See all',
                onAction: () => context.go('/lending'),
              ),
              const SizedBox(height: 10),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: hairline, width: 1),
                  boxShadow: isDark ? null : AppColors.lightCardShadow,
                ),
                child: topSummaries.isEmpty
                    ? InkWell(
                        onTap: () => context.go('/lending'),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: surfaceContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.person_add_alt_1_rounded,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'No roommates tracked yet',
                                      style: AppTheme.textStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Tap to add an offline friend or link by Hostel Code',
                                      style: AppTheme.textStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      )
                    : Column(
                  children: [
                    for (var i = 0; i < topSummaries.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 16,
                          endIndent: 16,
                          color: hairline,
                        ),
                      Builder(
                        builder: (context) {
                          final item = topSummaries[i];
                          final avatarBg = item.isSettled
                              ? surfaceContainer
                              : (item.isPabo
                                  ? (isDark
                                      ? AppColors.paboGreen.withAlpha(38)
                                      : AppColors.mintSoft)
                                  : (isDark
                                      ? AppColors.coralNegative.withAlpha(38)
                                      : AppColors.coralSoft));
                          final avatarFg = item.isSettled
                              ? theme.colorScheme.onSurfaceVariant
                              : (item.isPabo ? paboColor : deboColor);
                          final statusDot = item.contact.isSyncedAppUser
                              ? AppColors.paboGreen
                              : AppColors.apricot;

                          return InkWell(
                            onTap: () => context.push(
                              '/lending/contact/${item.contact.id}',
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: avatarBg,
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          item.contact.initials,
                                          style: AppTheme.textStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: avatarFg,
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        right: -1,
                                        bottom: -1,
                                        child: Container(
                                          width: 11,
                                          height: 11,
                                          decoration: BoxDecoration(
                                            color: statusDot,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: cardSurface,
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.contact.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.textStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.contact.isSyncedAppUser
                                              ? 'Synced · ${item.activeEntryCount} entries'
                                              : 'Offline Contact · ${item.activeEntryCount} entries',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.textStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 118,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: item.isSettled
                                              ? surfaceContainer
                                              : (item.isPabo
                                                  ? (isDark
                                                      ? AppColors.paboGreen
                                                          .withAlpha(32)
                                                      : AppColors.mintSoft)
                                                  : (isDark
                                                      ? AppColors.coralNegative
                                                          .withAlpha(32)
                                                      : AppColors.coralSoft)),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          item.isSettled
                                              ? 'Settled'
                                              : '${item.isPabo ? "Pabo " : "Debo "}${Money.format(item.absBalancePaisa)}',
                                          style: AppTheme.textStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures:
                                                AppColors.tabularFigures,
                                            color: item.isSettled
                                                ? theme.colorScheme
                                                    .onSurfaceVariant
                                                : (item.isPabo
                                                    ? paboColor
                                                    : deboColor),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          final activitySection = activityFeed.isEmpty
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionHeader(
                      title: 'Recent Hostel Activity',
                      actionLabel: 'View all',
                      onAction: () => context.go('/wallets'),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: cardSurface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: hairline, width: 1),
                        boxShadow: isDark ? null : AppColors.lightCardShadow,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < activityFeed.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                indent: 16,
                                endIndent: 16,
                                color: hairline,
                              ),
                            _ActivityRow(item: activityFeed[i]),
                          ],
                        ],
                      ),
                    ),
                  ],
                );

          return RefreshIndicator(
            onRefresh: () => ref.read(syncRefreshProvider)(),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                8,
                horizontalPadding,
                116,
              ),
              children: [
                const NetWorthHeroCard(),
                const SizedBox(height: 14),

                SmoothSizeSwitcher(
                  child: pendingEntries.isEmpty
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('dashboard_pending_empty'),
                        )
                      : Column(
                          key: ValueKey<String>(
                            'dashboard_pending_${pendingEntries.map((e) => e.id).join('_')}',
                          ),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0;
                                i < pendingEntries.length;
                                i++) ...[
                              if (i > 0) const SizedBox(height: 10),
                              CounterpartyResolutionCard(
                                key: ValueKey<String>(
                                  'dashboard_pending_${pendingEntries[i].id}',
                                ),
                                entry: pendingEntries[i],
                                currentUid: uid,
                                clearFloatingNav: true,
                              ),
                            ],
                            const SizedBox(height: 14),
                          ],
                        ),
                ),

                _QuickActionBar(
                  onLend: () => context.go('/lending'),
                  onTransfer: () => context.go('/wallets'),
                  onScanQr: () => context.push('/profile/scan-qr'),
                  onSpending: () => context.go('/budget'),
                  cardSurface: cardSurface,
                  hairline: hairline,
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                const TwoTapRoommateBar(),
                const SizedBox(height: 18),

                if (isWide && activityFeed.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: balancesSection),
                      const SizedBox(width: 16),
                      Expanded(child: activitySection),
                    ],
                  )
                else ...[
                  balancesSection,
                  if (activityFeed.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    activitySection,
                  ],
                ],
                const SizedBox(height: 18),

                _WeeklySpendingCard(
                  transactions: transactions,
                  cardSurface: cardSurface,
                  hairline: hairline,
                  isDark: isDark,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<_UnifiedActivityItem> _buildUnifiedFeed({
    required String uid,
    required List<ContactPerson> contacts,
    required List<Wallet> wallets,
    required List<WalletTransaction> transactions,
    required List<LoanEntry> loanEntries,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);
    final secondaryContainer = AppColors.secondaryContainerFor(brightness);
    final onSecondaryContainer = AppColors.onSecondaryContainerFor(brightness);
    final tertiaryContainer = AppColors.tertiaryContainerFor(brightness);
    final onTertiaryContainer = AppColors.onTertiaryContainerFor(brightness);

    final contactById = {for (final c in contacts) c.id: c};
    final contactByConn = {
      for (final c in contacts)
        if (c.connectionId != null) c.connectionId!: c,
    };
    final walletById = {for (final w in wallets) w.id: w};

    final items = <_UnifiedActivityItem>[];

    for (final entry in loanEntries) {
      if (entry.isDeleted) continue;
      final contact = (entry.connectionId != null
              ? contactByConn[entry.connectionId]
              : null) ??
          contactById[entry.contactId];
      final contactName = contact?.displayName ?? 'Roommate';
      final walletName = entry.creatorWalletId != null
          ? walletById[entry.creatorWalletId!]?.name
          : null;

      final delta = entry.signedDeltaForViewer(uid);
      final isPositivePabo = delta > 0;
      final isRepayment = entry.entryType == LoanEntryType.repayment ||
          entry.entryType == LoanEntryType.settlement;

      final title = entry.note.trim().isNotEmpty
          ? entry.note.trim()
          : (isRepayment
              ? '${entry.entryType.label} · $contactName'
              : (isPositivePabo
                  ? 'Lent to $contactName'
                  : 'Borrowed from $contactName'));

      final subtitleParts = <String>[
        contactName,
        ?walletName,
        if (entry.isSharedSynced) 'Synced' else 'Local',
      ];

      items.add(
        _UnifiedActivityItem(
          occurredAt: entry.occurredAt,
          createdAt: entry.createdAt,
          title: title,
          subtitle: subtitleParts.join(' · '),
          amountText:
              '${isPositivePabo ? "+" : "-"}${Money.format(entry.amountPaisa)}',
          isPositive: isPositivePabo,
          isNegativeExpense: !isPositivePabo,
          positiveColor: paboColor,
          negativeColor: deboColor,
          iconBg: isPositivePabo
              ? (isDark ? AppColors.paboGreen.withAlpha(32) : AppColors.mintSoft)
              : (isDark
                  ? AppColors.coralNegative.withAlpha(32)
                  : AppColors.coralSoft),
          iconFg: isPositivePabo ? paboColor : deboColor,
          icon: isRepayment
              ? Icons.handshake_outlined
              : (isPositivePabo
                  ? Icons.north_east_rounded
                  : Icons.south_west_rounded),
        ),
      );
    }

    for (final tx in transactions) {
      if (tx.linkedLoanEntryId != null && !tx.countsTowardBudget) {
        continue;
      }

      final walletName = walletById[tx.walletId]?.name ?? 'Wallet';
      final category = DefaultCategories.byId(tx.categoryId);

      final (iconBg, iconFg, icon, amountPrefix, isPositive, isNeg) =
          switch (tx.type) {
        TransactionType.expense => (
            surfaceContainer,
            null,
            category.icon,
            '-',
            false,
            true,
          ),
        TransactionType.transferFee => (
            secondaryContainer,
            onSecondaryContainer,
            Icons.percent_rounded,
            '-',
            false,
            true,
          ),
        TransactionType.income => (
            isDark ? AppColors.paboGreen.withAlpha(32) : AppColors.mintSoft,
            paboColor,
            Icons.south_west_rounded,
            '+',
            true,
            false,
          ),
        TransactionType.transfer => (
            tertiaryContainer,
            onTertiaryContainer,
            Icons.swap_horiz_rounded,
            '',
            false,
            false,
          ),
        TransactionType.badDebtWriteOff => (
            isDark ? AppColors.coralNegative.withAlpha(32) : AppColors.coralSoft,
            deboColor,
            Icons.receipt_long_rounded,
            '-',
            false,
            true,
          ),
        TransactionType.loanOut ||
        TransactionType.loanIn ||
        TransactionType.repaymentIn ||
        TransactionType.repaymentOut => (
            primaryContainer,
            onPrimaryContainer,
            Icons.swap_horiz_rounded,
            '',
            false,
            false,
          ),
      };

      final title = tx.note.trim().isNotEmpty ? tx.note.trim() : tx.type.label;
      final subtitle = tx.countsTowardBudget
          ? '${category.label} · $walletName'
          : walletName;

      items.add(
        _UnifiedActivityItem(
          occurredAt: tx.occurredAt,
          createdAt: tx.createdAt,
          title: title,
          subtitle: subtitle,
          amountText: '$amountPrefix${Money.format(tx.amountPaisa)}',
          isPositive: isPositive,
          isNegativeExpense: isNeg,
          positiveColor: paboColor,
          negativeColor: deboColor,
          iconBg: iconBg,
          iconFg: iconFg,
          icon: icon,
        ),
      );
    }

    items.sort((a, b) {
      final byOccurred = b.occurredAt.compareTo(a.occurredAt);
      if (byOccurred != 0) return byOccurred;
      return b.createdAt.compareTo(a.createdAt);
    });

    return items.take(5).toList();
  }
}

class _HeaderIconCircle extends StatelessWidget {
  const _HeaderIconCircle({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return PressScale(
      scale: 0.92,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: brightness == Brightness.dark
              ? AppColors.darkCard
              : AppColors.lightSurface,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.hairlineFor(brightness)),
        ),
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          iconSize: 19,
          onPressed: onPressed,
          icon: Icon(icon),
        ),
      ),
    );
  }
}

/// R2 4-Column `#FFFFFF` `24px` Action Bar (`Lend`, `Transfer`, `Scan QR`, `Spending`)
class _QuickActionBar extends StatelessWidget {
  const _QuickActionBar({
    required this.onLend,
    required this.onTransfer,
    required this.onScanQr,
    required this.onSpending,
    required this.cardSurface,
    required this.hairline,
    required this.isDark,
  });

  final VoidCallback onLend;
  final VoidCallback onTransfer;
  final VoidCallback onScanQr;
  final VoidCallback onSpending;
  final Color cardSurface;
  final Color hairline;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('dashboard_action_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline, width: 1),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      child: Row(
        children: [
          Expanded(
            child: _QuickCircleAction(
              icon: Icons.people_outline_rounded,
              label: 'Lend',
              isHighlighted: true,
              onTap: onLend,
            ),
          ),
          Expanded(
            child: _QuickCircleAction(
              icon: Icons.swap_horiz_rounded,
              label: 'Transfer',
              onTap: onTransfer,
            ),
          ),
          Expanded(
            child: _QuickCircleAction(
              icon: Icons.qr_code_scanner_rounded,
              label: 'Scan QR',
              onTap: onScanQr,
            ),
          ),
          Expanded(
            child: _QuickCircleAction(
              icon: Icons.donut_large_rounded,
              label: 'Spending',
              onTap: onSpending,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickCircleAction extends StatelessWidget {
  const _QuickCircleAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isHighlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final pillBg = isHighlighted
        ? (isDark ? AppColors.indigoStart : AppColors.obsidian)
        : AppColors.surfaceContainerFor(brightness);
    final iconColor = isHighlighted ? Colors.white : theme.colorScheme.onSurface;

    return PressScale(
      scale: 0.94,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: iconColor,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTheme.textStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.accentFor(theme.brightness);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.textStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.25,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                actionLabel,
                style: AppTheme.textStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnifiedActivityItem {
  const _UnifiedActivityItem({
    required this.occurredAt,
    required this.createdAt,
    required this.title,
    required this.subtitle,
    required this.amountText,
    required this.isPositive,
    required this.isNegativeExpense,
    required this.positiveColor,
    required this.negativeColor,
    required this.iconBg,
    required this.iconFg,
    required this.icon,
  });

  final DateTime occurredAt;
  final DateTime createdAt;
  final String title;
  final String subtitle;
  final String amountText;
  final bool isPositive;
  final bool isNegativeExpense;
  final Color positiveColor;
  final Color negativeColor;
  final Color iconBg;
  final Color? iconFg;
  final IconData icon;
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.item});

  final _UnifiedActivityItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amountColor = item.isPositive
        ? item.positiveColor
        : (item.isNegativeExpense
            ? item.negativeColor
            : theme.colorScheme.onSurface);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: item.iconBg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              item.icon,
              size: 18,
              color: item.iconFg ?? theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 112),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                item.amountText,
                style: AppTheme.textStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppColors.tabularFigures,
                  color: amountColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seven-day personal spending capsule bar card, calculated strictly from
/// `countsTowardBudget == true` transactions.
class _WeeklySpendingCard extends StatelessWidget {
  const _WeeklySpendingCard({
    required this.transactions,
    required this.cardSurface,
    required this.hairline,
    required this.isDark,
  });

  final List<WalletTransaction> transactions;
  final Color cardSurface;
  final Color hairline;
  final bool isDark;

  static const List<String> _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    final dailyTotals = List<int>.filled(7, 0);
    var weeklySum = 0;
    for (final tx in transactions) {
      if (!tx.countsTowardBudget) continue;
      final txDay = DateTime(
        tx.occurredAt.year,
        tx.occurredAt.month,
        tx.occurredAt.day,
      );
      final diffDays = todayStart.difference(txDay).inDays;
      if (diffDays >= 0 && diffDays < 7) {
        final slot = 6 - diffDays;
        dailyTotals[slot] += tx.amountPaisa;
        weeklySum += tx.amountPaisa;
      }
    }

    final maxVal = dailyTotals.fold<int>(0, math.max);
    final inactiveBar = AppColors.surfaceContainerHighFor(brightness);
    final activeBar = isDark ? AppColors.indigoStart : AppColors.obsidian;

    return Container(
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline, width: 1),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spending last 7 days',
                      style: AppTheme.textStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Personal budget only · ${Money.format(weeklySum)} total',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainerFor(brightness),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '7 days',
                  style: AppTheme.textStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onPrimaryContainerFor(brightness),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 88,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 7; i++)
                  Builder(
                    builder: (context) {
                      final date = todayStart.subtract(
                        Duration(days: 6 - i),
                      );
                      final label = _dayLetters[date.weekday - 1];
                      final amount = dailyTotals[i];
                      final isToday = i == 6;
                      final isHighlighted =
                          isToday || (amount > 0 && amount == maxVal);
                      final height = maxVal <= 0
                          ? 14.0
                          : (14.0 + (amount / maxVal) * 52.0);
                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            AnimatedContainer(
                              duration: AppMotion.durationFor(
                                context,
                                AppMotion.state,
                              ),
                              curve: AppMotion.decelerate,
                              width: 22,
                              height: height,
                              decoration: BoxDecoration(
                                color: isHighlighted ? activeBar : inactiveBar,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              style: AppTheme.textStyle(
                                fontSize: 11.5,
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isToday
                                    ? AppColors.accentFor(brightness)
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
