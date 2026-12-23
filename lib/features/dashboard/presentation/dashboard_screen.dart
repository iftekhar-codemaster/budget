import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';
import 'widgets/net_worth_hero_card.dart';
import 'widgets/two_tap_roommate_bar.dart';

/// Home Overview — Calm Material You Botanical Fintech layout (Budget Manager
/// Pro aesthetic): Emerald balance hero, 4 quick actions, 2-Tap Instant Lend,
/// grouped Roommate Balances, Recent Activity list, and 7-day spending bars.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final uid = ref.watch(activeUidProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final accentColor = AppColors.accentFor(brightness);
    final hairline = AppColors.hairlineFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);
    final secondaryContainer = AppColors.secondaryContainerFor(brightness);
    final onSecondaryContainer = AppColors.onSecondaryContainerFor(brightness);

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
    final topSummaries = debtSummary.contactSummaries.take(5).toList();
    final userInitials = _initialsFor(currentUser?.displayName ?? 'HM');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                userInitials,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'HisabMate',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (env.isDemoMode) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'DEMO',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: onSecondaryContainer,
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
            onPressed: () => context.push('/settings'),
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
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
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
                                  ? primaryContainer
                                  : secondaryContainer);
                          final avatarFg = item.isSettled
                              ? theme.colorScheme.onSurfaceVariant
                              : (item.isPabo
                                  ? onPrimaryContainer
                                  : onSecondaryContainer);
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
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: avatarFg,
                                      ),
                                    ),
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
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.contact.isSyncedAppUser
                                              ? 'Synced · ${item.activeEntryCount} entries'
                                              : 'Offline Contact · ${item.activeEntryCount} entries',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 112,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        item.isSettled
                                            ? 'Settled'
                                            : '${item.isPabo ? "Pabo " : "Debo "}${Money.format(item.absBalancePaisa)}',
                                        style: TextStyle(
                                          fontSize: 13.5,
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
                    Card(
                      clipBehavior: Clip.antiAlias,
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

          return ListView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              8,
              horizontalPadding,
              108,
            ),
            children: [
              const NetWorthHeroCard(),
              const SizedBox(height: 10),

              const TwoTapRoommateBar(),
              const SizedBox(height: 16),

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
              const SizedBox(height: 16),

              // Material You 4-circle Quick Actions bar
              _QuickActionStrip(
                onKhata: () => context.go('/lending'),
                onTransfer: () => context.go('/wallets'),
                onScanQr: () => context.push('/settings/scan-qr'),
                onSpending: () => context.go('/budget'),
                accentColor: accentColor,
              ),
              const SizedBox(height: 16),
              _WeeklySpendingCard(transactions: transactions),
            ],
          );
        },
      ),
    );
  }

  static String _initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'HM';
    if (parts.length == 1) {
      return parts.first.substring(0, math.min(2, parts.first.length)).toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  List<_UnifiedActivityItem> _buildUnifiedFeed({
    required String uid,
    required List<ContactPerson> contacts,
    required List<Wallet> wallets,
    required List<WalletTransaction> transactions,
    required List<LoanEntry> loanEntries,
    required Brightness brightness,
  }) {
    final paboColor = AppColors.paboFor(brightness);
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
          positiveColor: paboColor,
          iconBg: isPositivePabo ? primaryContainer : secondaryContainer,
          iconFg: isPositivePabo ? onPrimaryContainer : onSecondaryContainer,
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

      final (iconBg, iconFg, icon, amountPrefix, isPositive) = switch (tx.type) {
        TransactionType.expense => (
            surfaceContainer,
            null,
            category.icon,
            '-',
            false,
          ),
        TransactionType.transferFee => (
            secondaryContainer,
            onSecondaryContainer,
            Icons.percent_rounded,
            '-',
            false,
          ),
        TransactionType.income => (
            primaryContainer,
            onPrimaryContainer,
            Icons.south_west_rounded,
            '+',
            true,
          ),
        TransactionType.transfer => (
            tertiaryContainer,
            onTertiaryContainer,
            Icons.swap_horiz_rounded,
            '',
            false,
          ),
        TransactionType.badDebtWriteOff => (
            secondaryContainer,
            onSecondaryContainer,
            Icons.receipt_long_rounded,
            '-',
            false,
          ),
        TransactionType.loanOut ||
        TransactionType.loanIn ||
        TransactionType.repaymentIn ||
        TransactionType.repaymentOut => (
            tertiaryContainer,
            onTertiaryContainer,
            Icons.swap_horiz_rounded,
            '',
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
          positiveColor: paboColor,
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

    return items.take(8).toList();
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
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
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
    );
  }
}

class _QuickActionStrip extends StatelessWidget {
  const _QuickActionStrip({
    required this.onKhata,
    required this.onTransfer,
    required this.onScanQr,
    required this.onSpending,
    required this.accentColor,
  });

  final VoidCallback onKhata;
  final VoidCallback onTransfer;
  final VoidCallback onScanQr;
  final VoidCallback onSpending;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickCircleAction(
            icon: Icons.people_outline_rounded,
            label: 'Lend',
            filled: true,
            onTap: onKhata,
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
    );
  }
}

class _QuickCircleAction extends StatelessWidget {
  const _QuickCircleAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: filled
                    ? AppColors.primarySeed
                    : AppColors.surfaceContainerFor(brightness),
                borderRadius: BorderRadius.circular(filled ? 16 : 999),
              ),
              child: Icon(
                icon,
                size: 22,
                color: filled ? Colors.white : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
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
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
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
    required this.positiveColor,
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
  final Color positiveColor;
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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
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
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppColors.tabularFigures,
                  color: item.isPositive
                      ? item.positiveColor
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seven-day personal spending bar card (inspired by Banani's WeekChart.jsx),
/// calculated strictly from real `countsTowardBudget` transactions.
class _WeeklySpendingCard extends StatelessWidget {
  const _WeeklySpendingCard({required this.transactions});

  final List<WalletTransaction> transactions;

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
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);

    return Card(
      child: Padding(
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
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Personal budget only · ${Money.format(weeklySum)} total',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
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
                    color: primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '7 days',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: onPrimaryContainer,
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
                        final height = maxVal <= 0
                            ? 14.0
                            : (14.0 + (amount / maxVal) * 52.0);
                        return Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 22,
                                height: height,
                                decoration: BoxDecoration(
                                  color: isToday || (amount > 0 && amount == maxVal)
                                      ? AppColors.primarySeed
                                      : inactiveBar,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                style: TextStyle(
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
      ),
    );
  }
}
