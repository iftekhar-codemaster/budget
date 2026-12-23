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

/// Home Overview, 2-Tap Hostel Micro-Lending Strip, & Recent Activity Feed.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final budgetStatus = ref.watch(budgetStatusProvider);
    final uid = ref.watch(activeUidProvider);
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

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

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accentColor.withAlpha(24),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accentColor.withAlpha(70)),
              ),
              child: Icon(
                Icons.account_balance_wallet_rounded,
                size: 17,
                color: accentColor,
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
                  color: warningColor.withAlpha(30),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: warningColor.withAlpha(90)),
                ),
                child: Text(
                  'DEMO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: warningColor,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle Theme',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleLightDark(),
            icon: Icon(
              brightness == Brightness.dark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Profile, QR & Nightly Reminder',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          final maxContentWidth = isWide ? 820.0 : 600.0;
          final horizontalPadding = math.max(
            16.0,
            (constraints.maxWidth - maxContentWidth) / 2,
          );

          final balancesSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionHeader(
                title: 'Active Roommate Balances',
                count: topSummaries.length,
              ),
              const SizedBox(height: 8),
              for (final item in topSummaries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
                      onTap: () =>
                          context.push('/lending/contact/${item.contact.id}'),
                      leading: CircleAvatar(
                        backgroundColor: (item.isSettled
                                ? accentColor
                                : (item.isPabo ? paboColor : deboColor))
                            .withAlpha(28),
                        child: Text(
                          item.contact.initials,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: item.isSettled
                                ? accentColor
                                : (item.isPabo ? paboColor : deboColor),
                          ),
                        ),
                      ),
                      title: Text(
                        item.contact.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        item.contact.isSyncedAppUser
                            ? 'Synced • ${item.activeEntryCount} entries'
                            : 'Offline Contact • ${item.activeEntryCount} entries',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        item.isSettled
                            ? 'Settled'
                            : '${item.isPabo ? "Pabo " : "Debo "}${Money.format(item.absBalancePaisa)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppColors.tabularFigures,
                          color: item.isSettled
                              ? theme.colorScheme.onSurfaceVariant
                              : (item.isPabo ? paboColor : deboColor),
                        ),
                      ),
                    ),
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
                      count: activityFeed.length,
                    ),
                    const SizedBox(height: 8),
                    for (final activity in activityFeed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _ActivityRowCard(item: activity),
                      ),
                  ],
                );

          return ListView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              6,
              horizontalPadding,
              104,
            ),
            children: [
              const NetWorthHeroCard(),
              const SizedBox(height: 8),

              if (budgetStatus != null) ...[
                Card(
                  child: ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 0,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: accentColor.withAlpha(28),
                      child: Icon(
                        Icons.shield_outlined,
                        color: accentColor,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      'Safe to Spend Today: ${Money.format(budgetStatus.safeToSpendTodayPaisa)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                    subtitle: Text(
                      'Monthly Spent: ${Money.format(budgetStatus.spentThisCyclePaisa)} / ${Money.format(budgetStatus.plan.totalLimitPaisa)} (${budgetStatus.remainingDaysInCycle}d left)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.go('/budget'),
                  ),
                ),
                const SizedBox(height: 8),
              ],

              const TwoTapRoommateBar(),
              const SizedBox(height: 12),

              if (isWide && activityFeed.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: balancesSection),
                    const SizedBox(width: 14),
                    Expanded(child: activitySection),
                  ],
                )
              else ...[
                balancesSection,
                if (activityFeed.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  activitySection,
                ],
              ],
            ],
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
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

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

      final badgeLabel = switch (entry.entryType) {
        LoanEntryType.loan => isPositivePabo ? 'Pabo Loan' : 'Debo Loan',
        LoanEntryType.repayment => 'Repayment',
        LoanEntryType.settlement => 'Settled',
      };

      final title = entry.note.trim().isNotEmpty
          ? entry.note.trim()
          : (isRepayment
              ? '$badgeLabel • $contactName'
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
          subtitle: subtitleParts.join(' • '),
          badgeLabel: badgeLabel,
          amountText: Money.format(entry.amountPaisa),
          color: isPositivePabo ? paboColor : deboColor,
          icon: isRepayment
              ? Icons.handshake_outlined
              : (isPositivePabo
                  ? Icons.north_east_rounded
                  : Icons.south_west_rounded),
        ),
      );
    }

    for (final tx in transactions) {
      // Avoid duplicating loan/repayment rows already shown from `loanEntries`,
      // while keeping friend-paid personal expenses (`countsTowardBudget`).
      if (tx.linkedLoanEntryId != null && !tx.countsTowardBudget) {
        continue;
      }

      final walletName = walletById[tx.walletId]?.name ?? 'Wallet';
      final category = DefaultCategories.byId(tx.categoryId);

      final (badge, color, icon, amountPrefix) = switch (tx.type) {
        TransactionType.expense => (
            'Expense',
            deboColor,
            category.icon,
            '-',
          ),
        TransactionType.transferFee => (
            'Cash-Out Fee',
            warningColor,
            Icons.percent_rounded,
            '-',
          ),
        TransactionType.income => (
            'Allowance',
            paboColor,
            Icons.south_west_rounded,
            '+',
          ),
        TransactionType.transfer => (
            'Transfer',
            accentColor,
            Icons.swap_horiz_rounded,
            '',
          ),
        TransactionType.badDebtWriteOff => (
            'Write-Off',
            deboColor,
            Icons.receipt_long_rounded,
            '-',
          ),
        TransactionType.loanOut ||
        TransactionType.loanIn ||
        TransactionType.repaymentIn ||
        TransactionType.repaymentOut => (
            tx.type.label,
            accentColor,
            Icons.swap_horiz_rounded,
            '',
          ),
      };

      final title = tx.note.trim().isNotEmpty ? tx.note.trim() : tx.type.label;
      final subtitle = tx.countsTowardBudget
          ? '${category.label} • $walletName'
          : walletName;

      items.add(
        _UnifiedActivityItem(
          occurredAt: tx.occurredAt,
          createdAt: tx.createdAt,
          title: title,
          subtitle: subtitle,
          badgeLabel: badge,
          amountText: '$amountPrefix${Money.format(tx.amountPaisa)}',
          color: color,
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(140),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: AppColors.tabularFigures,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _UnifiedActivityItem {
  const _UnifiedActivityItem({
    required this.occurredAt,
    required this.createdAt,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.amountText,
    required this.color,
    required this.icon,
  });

  final DateTime occurredAt;
  final DateTime createdAt;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final String amountText;
  final Color color;
  final IconData icon;
}

class _ActivityRowCard extends StatelessWidget {
  const _ActivityRowCard({required this.item});

  final _UnifiedActivityItem item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        leading: CircleAvatar(
          backgroundColor: item.color.withAlpha(26),
          child: Icon(item.icon, size: 18, color: item.color),
        ),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          item.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              item.amountText,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: AppColors.tabularFigures,
                color: item.color,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: item.color.withAlpha(22),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                item.badgeLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: item.color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
