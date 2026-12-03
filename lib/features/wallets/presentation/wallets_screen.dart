import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/constants/quick_presets.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';

/// Wallets Overview (`Hand Cash`, `bKash`, `Nagad`, Custom) + Cash-Out Transfer.
/// (Owned for full expansion by Agent Task `TASK_04`).
class WalletsScreen extends ConsumerWidget {
  const WalletsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const [],
    };
    final txs = switch (ref.watch(transactionsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const [],
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wallets (Cash / bKash / Nagad)'),
        actions: [
          IconButton(
            tooltip: 'Cash-Out / Transfer',
            onPressed: () => _showTransferDialog(context, ref),
            icon: const Icon(Icons.currency_exchange_rounded),
          ),
          IconButton(
            tooltip: 'Add Income / Allowance',
            onPressed: () => _showIncomeDialog(context, ref),
            icon: const Icon(Icons.add_card_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (final w in wallets)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: w.color.withAlpha(32),
                    child: Icon(w.type.icon, color: w.color),
                  ),
                  title: Text(
                    w.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(w.accountNumber ?? 'Personal Wallet'),
                  trailing: Text(
                    Money.format(w.balancePaisa),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Recent Wallet Activity',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final tx in txs.take(15))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(
                    DefaultCategories.byId(tx.categoryId).icon,
                    color: DefaultCategories.byId(tx.categoryId).color,
                  ),
                  title: Text(
                    tx.note.isEmpty ? tx.type.label : tx.note,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tx.countsTowardBudget
                        ? '${tx.type.label} • Counts in Budget'
                        : '${tx.type.label} • Non-budget movement',
                  ),
                  trailing: Text(
                    Money.format(tx.amountPaisa),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showTransferDialog(BuildContext context, WidgetRef ref) {
    final amountCtrl = TextEditingController(text: '1000');
    final feeCtrl = TextEditingController(text: '18.50');

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('bKash -> Hand Cash (Cash-Out)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Cash-Out Amount (৳)',
              ),
              onChanged: (val) {
                final paisa = Money.tryParseInputToPaisa(val) ?? 0;
                final suggestedFee =
                    (paisa * QuickPresets.suggestedBkashCashOutRate).round();
                feeCtrl.text = Money.toDecimalTaka(suggestedFee).toStringAsFixed(2);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: feeCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Cash-Out Fee (৳ — auto-logged as expense)',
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
              final amt = Money.tryParseInputToPaisa(amountCtrl.text) ?? 0;
              final fee = Money.tryParseInputToPaisa(feeCtrl.text) ?? 0;
              if (amt > 0) {
                await ref.read(walletRepositoryProvider).transferBetweenWallets(
                      uid: ref.read(activeUidProvider),
                      fromWalletId: 'wallet_bkash',
                      toWalletId: 'wallet_cash',
                      transferAmountPaisa: amt,
                      feePaisa: fee,
                      note: 'bKash Cash-Out',
                    );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Transfer'),
          ),
        ],
      ),
    );
  }

  void _showIncomeDialog(BuildContext context, WidgetRef ref) {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Allowance from home');

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Income / Allowance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (৳)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Source / Note'),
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
              final amt = Money.tryParseInputToPaisa(amountCtrl.text) ?? 0;
              if (amt > 0) {
                await ref.read(walletRepositoryProvider).logIncome(
                      uid: ref.read(activeUidProvider),
                      walletId: 'wallet_bkash',
                      amountPaisa: amt,
                      note: noteCtrl.text.trim(),
                    );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Add to bKash'),
          ),
        ],
      ),
    );
  }
}
