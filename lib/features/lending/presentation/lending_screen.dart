import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/loan_entry.dart';

/// 1-on-1 Hostel Debt Khata (`Pabo` / `Debo`) + Smart Counterparty Resolution Prompts.
/// (Owned for full expansion by Agent Task `TASK_03`).
class LendingScreen extends ConsumerWidget {
  const LendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debtSummary = ref.watch(debtSummaryProvider);
    final uid = ref.watch(activeUidProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('1-on-1 Khata (Pabo / Debo)'),
        actions: [
          IconButton(
            tooltip: 'Add Offline or Synced Friend',
            onPressed: () => _showAddContactDialog(context, ref),
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Pending 1-Tap Counterparty Wallet/Expense Prompts
          for (final pending in debtSummary.pendingResolutionEntries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PendingResolutionCard(entry: pending, currentUid: uid),
            ),

          for (final summary in debtSummary.contactSummaries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  onTap: () =>
                      context.push('/lending/contact/${summary.contact.id}'),
                  leading: CircleAvatar(
                    child: Text(summary.contact.initials),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          summary.contact.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (summary.contact.isSyncedAppUser)
                        const Icon(
                          Icons.cloud_done_rounded,
                          size: 16,
                          color: AppColors.accentTeal,
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${summary.contact.roleTag ?? "Contact"} • ${summary.activeEntryCount} items',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        summary.isSettled
                            ? '৳0'
                            : Money.format(summary.absBalancePaisa),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: summary.isSettled
                              ? null
                              : (summary.isPabo
                                  ? AppColors.paboGreen
                                  : AppColors.deboCoral),
                        ),
                      ),
                      Text(
                        summary.isSettled
                            ? 'Settled'
                            : (summary.isPabo
                                ? 'Pabo (Owes me)'
                                : 'Debo (I owe)'),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showAddContactDialog(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final codeOrPhoneCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Hostel Friend or Offline Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeOrPhoneCtrl,
              decoration: const InputDecoration(
                labelText: 'Hostel Code (e.g. HM305A) or Phone',
                helperText: 'Matches app user automatically if found!',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Name (for offline contact like Tong Mama)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final query = codeOrPhoneCtrl.text.trim();
              final contactRepo = ref.read(contactRepositoryProvider);
              final currentUser = ref.read(authRepositoryProvider).currentUserSync;

              if (query.isNotEmpty && currentUser != null) {
                final found = await contactRepo.lookupAppUserByCodeOrPhone(query);
                if (found != null && found.uid != currentUser.uid) {
                  await contactRepo.linkAppUserContact(
                    currentUser: currentUser,
                    targetUser: found,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  return;
                }
              }

              final fallbackName = nameCtrl.text.trim();
              if (fallbackName.isNotEmpty) {
                await contactRepo.addOfflineContact(
                  uid: ref.read(activeUidProvider),
                  displayName: fallbackName,
                  phone: query.isEmpty ? null : query,
                );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save Contact'),
          ),
        ],
      ),
    );
  }
}

class _PendingResolutionCard extends ConsumerWidget {
  const _PendingResolutionCard({
    required this.entry,
    required this.currentUid,
  });

  final LoanEntry entry;
  final String currentUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amountStr = Money.format(entry.amountPaisa);
    return Card(
      color: AppColors.warningAmber.withAlpha(24),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Synced Entry: $amountStr (${entry.note.isEmpty ? "Loan" : entry.note})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Debt updated! How should this affect YOUR personal wallet/budget?',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () => ref
                      .read(loanRepositoryProvider)
                      .resolveCounterpartyImpact(
                        currentUid: currentUid,
                        entry: entry,
                        resolution: CounterpartyResolution.walletApplied,
                        targetWalletId: 'wallet_cash',
                      ),
                  child: Text('+ $amountStr Hand Cash'),
                ),
                FilledButton.tonal(
                  onPressed: () => ref
                      .read(loanRepositoryProvider)
                      .resolveCounterpartyImpact(
                        currentUid: currentUid,
                        entry: entry,
                        resolution: CounterpartyResolution.expenseLogged,
                        expenseCategoryId: 'tong_snacks',
                      ),
                  child: const Text('Paid Bill For Me (Log Expense)'),
                ),
                TextButton(
                  onPressed: () => ref
                      .read(loanRepositoryProvider)
                      .resolveCounterpartyImpact(
                        currentUid: currentUid,
                        entry: entry,
                        resolution: CounterpartyResolution.dismissed,
                      ),
                  child: const Text('Debt Only'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
