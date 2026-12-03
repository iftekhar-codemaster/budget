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
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                  color: AppColors.warningAmber.withAlpha(35),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'DEMO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warningAmber,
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
            icon: const Icon(Icons.brightness_6_rounded),
          ),
          IconButton(
            tooltip: 'Profile, QR & Nightly Reminder',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
        children: [
          const NetWorthHeroCard(),
          const SizedBox(height: 10),

          if (budgetStatus != null) ...[
            Card(
              child: ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: CircleAvatar(
                  backgroundColor: AppColors.accentTeal.withAlpha(35),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: AppColors.accentTeal,
                  ),
                ),
                title: Text(
                  'Safe to Spend Today: ${Money.format(budgetStatus.safeToSpendTodayPaisa)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Monthly Spent: ${Money.format(budgetStatus.spentThisCyclePaisa)} / ${Money.format(budgetStatus.plan.totalLimitPaisa)} (${budgetStatus.remainingDaysInCycle}d left)',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go('/budget'),
              ),
            ),
            const SizedBox(height: 10),
          ],

          const TwoTapRoommateBar(),
          const SizedBox(height: 12),

          Text(
            'Active Roommate Balances',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final item in debtSummary.contactSummaries.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () =>
                      context.push('/lending/contact/${item.contact.id}'),
                  leading: CircleAvatar(child: Text(item.contact.initials)),
                  title: Text(
                    item.contact.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    item.contact.isSyncedAppUser
                        ? 'Synced • ${item.activeEntryCount} entries'
                        : 'Offline Contact • ${item.activeEntryCount} entries',
                  ),
                  trailing: Text(
                    item.isSettled
                        ? 'Settled'
                        : '${item.isPabo ? "Pabo " : "Debo "}${Money.format(item.absBalancePaisa)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: item.isSettled
                          ? null
                          : (item.isPabo
                              ? AppColors.paboGreen
                              : AppColors.deboCoral),
                    ),
                  ),
                ),
              ),
            ),

          if (activityFeed.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Recent Hostel Activity',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final activity in activityFeed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ActivityRowCard(item: activity),
              ),
          ],
        ],
      ),
    );
  }

  List<_UnifiedActivityItem> _buildUnifiedFeed({
    required String uid,
    required List<ContactPerson> contacts,
    required List<Wallet> wallets,
    required List<WalletTransaction> transactions,
    required List<LoanEntry> loanEntries,
  }) {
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
          color: isPositivePabo ? AppColors.paboGreen : AppColors.deboCoral,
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
            AppColors.deboCoral,
            category.icon,
            '-',
          ),
        TransactionType.transferFee => (
            'Cash-Out Fee',
            AppColors.warningAmber,
            Icons.percent_rounded,
            '-',
          ),
        TransactionType.income => (
            'Allowance',
            AppColors.paboGreen,
            Icons.south_west_rounded,
            '+',
          ),
        TransactionType.transfer => (
            'Transfer',
            AppColors.accentTeal,
            Icons.swap_horiz_rounded,
            '',
          ),
        TransactionType.badDebtWriteOff => (
            'Write-Off',
            AppColors.deboCoral,
            Icons.receipt_long_rounded,
            '-',
          ),
        TransactionType.loanOut ||
        TransactionType.loanIn ||
        TransactionType.repaymentIn ||
        TransactionType.repaymentOut => (
            tx.type.label,
            AppColors.accentTeal,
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
        leading: CircleAvatar(
          backgroundColor: item.color.withAlpha(28),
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
