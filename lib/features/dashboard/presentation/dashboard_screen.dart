import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/quick_presets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';

/// Home Overview & 2-Tap Hostel Micro-Lending Strip.
/// (Owned for rich expansion & custom widgets by Agent Task `TASK_02`).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final availablePaisa = ref.watch(totalAvailableBalanceProvider);
    final debtSummary = ref.watch(debtSummaryProvider);
    final budgetStatus = ref.watch(budgetStatusProvider);
    final pinnedContacts = ref.watch(pinnedContactsProvider);
    final uid = ref.watch(activeUidProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('HisabMate'),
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Hero Available Money + Net Position Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Available Money (Cash + bKash + Nagad)',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Money.format(availablePaisa),
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricPill(
                          label: 'Pabo (To Receive)',
                          value: Money.format(debtSummary.totalPaboPaisa),
                          color: AppColors.paboGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricPill(
                          label: 'Debo (To Pay)',
                          value: Money.format(debtSummary.totalDeboPaisa),
                          color: AppColors.deboCoral,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Daily Safe-to-Spend Strip
          if (budgetStatus != null)
            Card(
              child: ListTile(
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
          const SizedBox(height: 18),

          // 2-Tap Instant ৳50 / ৳40 Roommate Lend Bar
          Text(
            '2-Tap Instant Lend (Default: ৳50 Cash)',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pinnedContacts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final friend = pinnedContacts[index];
                return ActionChip(
                  avatar: CircleAvatar(
                    radius: 14,
                    child: Text(
                      friend.initials,
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          friend.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Tap: Lent ${Money.format(QuickPresets.microAmountsPaisa[3])}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  onPressed: () async {
                    await ref.read(loanRepositoryProvider).recordLoan(
                          currentUid: uid,
                          contact: friend,
                          currentUserIsLender: true,
                          amountPaisa: QuickPresets.microAmountsPaisa[3], // ৳50
                          walletId: 'wallet_cash',
                          note: 'Quick hostel micro-loan',
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Logged ৳50 lent to ${friend.displayName}!',
                          ),
                        ),
                      );
                    }
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 18),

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
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
