import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';
import 'widgets/wallet_brand_card.dart';
import 'widgets/wallet_transfer_sheet.dart';

enum _WalletTxGroup {
  all('All Types'),
  expenses('Expenses'),
  income('Income'),
  loans('Loans'),
  transfers('Transfers');

  const _WalletTxGroup(this.label);
  final String label;

  bool matches(TransactionType type) {
    return switch (this) {
      _WalletTxGroup.all => true,
      _WalletTxGroup.expenses =>
        type == TransactionType.expense ||
            type == TransactionType.transferFee ||
            type == TransactionType.badDebtWriteOff,
      _WalletTxGroup.income => type == TransactionType.income,
      _WalletTxGroup.loans =>
        type == TransactionType.loanOut ||
            type == TransactionType.loanIn ||
            type == TransactionType.repaymentIn ||
            type == TransactionType.repaymentOut,
      _WalletTxGroup.transfers =>
        type == TransactionType.transfer ||
            type == TransactionType.transferFee,
    };
  }
}

/// Branded Wallets Overview (`Hand Cash`, `bKash`, `Nagad`, Custom) +
/// Cash-Out Fee Engine + Filterable Wallet Ledger.
class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({super.key});

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  String? _selectedWalletIdFilter;
  _WalletTxGroup _selectedTxGroup = _WalletTxGroup.all;

  String _walletFilterChipLabel(Wallet wallet) {
    return switch (wallet.type) {
      WalletType.handCash when wallet.name == 'Hand Cash' => 'Cash Tx',
      WalletType.bkash when wallet.name == 'bKash' => 'bKash Tx',
      WalletType.nagad when wallet.name == 'Nagad' => 'Nagad Tx',
      _ => '${wallet.name} Tx',
    };
  }

  bool _matchesWalletFilter(WalletTransaction tx, String? walletId) {
    if (walletId == null) return true;
    return tx.walletId == walletId || tx.toWalletId == walletId;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allWallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final activeWallets = allWallets.where((w) => !w.isArchived).toList();
    final txs = switch (ref.watch(transactionsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <WalletTransaction>[],
    };
    final totalAvailablePaisa = ref.watch(totalAvailableBalanceProvider);

    if (_selectedWalletIdFilter != null &&
        !activeWallets.any((w) => w.id == _selectedWalletIdFilter)) {
      _selectedWalletIdFilter = null;
    }

    final walletById = <String, Wallet>{
      for (final w in allWallets) w.id: w,
    };

    final filteredTxs = txs
        .where(
          (tx) =>
              _matchesWalletFilter(tx, _selectedWalletIdFilter) &&
              _selectedTxGroup.matches(tx.type),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wallets (Cash / bKash / Nagad)'),
        actions: [
          IconButton(
            tooltip: 'Create Custom Wallet',
            onPressed: () => _showCreateCustomWalletSheet(context),
            icon: const Icon(Icons.add_rounded),
          ),
          IconButton(
            tooltip: 'Cash-Out / Transfer',
            onPressed: () => WalletTransferSheet.show(context),
            icon: const Icon(Icons.currency_exchange_rounded),
          ),
          IconButton(
            tooltip: 'Add Income / Allowance',
            onPressed: () {
              final defaultWallet = activeWallets
                      .where((w) => w.type == WalletType.bkash)
                      .firstOrNull ??
                  activeWallets.firstOrNull;
              if (defaultWallet != null) {
                _showIncomeSheet(context, activeWallets, defaultWallet.id);
              }
            },
            icon: const Icon(Icons.add_card_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.accentTeal.withAlpha(32),
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: AppColors.accentTeal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Available Balance',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          Money.format(totalAvailablePaisa),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => WalletTransferSheet.show(context),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Transfer'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (final w in activeWallets)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: WalletBrandCard(
                wallet: w,
                onAddExpense: () => _showExpenseSheet(
                  context,
                  activeWallets,
                  w.id,
                ),
                onAddIncome: () => _showIncomeSheet(
                  context,
                  activeWallets,
                  w.id,
                ),
                onTransfer: () => WalletTransferSheet.show(
                  context,
                  initialFromWalletId: w.id,
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => _showCreateCustomWalletSheet(context),
            icon: const Icon(Icons.savings_outlined),
            label: const Text('+ Create Custom Wallet'),
          ),
          const SizedBox(height: 20),
          Text(
            'Recent Wallet Activity',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  selected: _selectedWalletIdFilter == null,
                  label: const Text('All Wallets'),
                  onSelected: (_) {
                    setState(() => _selectedWalletIdFilter = null);
                  },
                ),
                for (final w in activeWallets) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    selected: _selectedWalletIdFilter == w.id,
                    label: Text(_walletFilterChipLabel(w)),
                    onSelected: (_) {
                      setState(() {
                        _selectedWalletIdFilter =
                            _selectedWalletIdFilter == w.id ? null : w.id;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final group in _WalletTxGroup.values) ...[
                  FilterChip(
                    selected: _selectedTxGroup == group,
                    label: Text(group.label),
                    onSelected: (_) {
                      setState(() => _selectedTxGroup = group);
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filteredTxs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 32,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No matching wallet transactions',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final tx in filteredTxs.take(25))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _WalletTransactionTile(
                  tx: tx,
                  walletById: walletById,
                  filteredWalletId: _selectedWalletIdFilter,
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _showCreateCustomWalletSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => const _CreateCustomWalletSheet(),
    );
  }

  Future<void> _showExpenseSheet(
    BuildContext context,
    List<Wallet> wallets,
    String initialWalletId,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _WalletExpenseSheet(
        wallets: wallets,
        initialWalletId: initialWalletId,
      ),
    );
  }

  Future<void> _showIncomeSheet(
    BuildContext context,
    List<Wallet> wallets,
    String initialWalletId,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _WalletIncomeSheet(
        wallets: wallets,
        initialWalletId: initialWalletId,
      ),
    );
  }
}

class _WalletTransactionTile extends StatelessWidget {
  const _WalletTransactionTile({
    required this.tx,
    required this.walletById,
    required this.filteredWalletId,
  });

  final WalletTransaction tx;
  final Map<String, Wallet> walletById;
  final String? filteredWalletId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = DefaultCategories.byId(tx.categoryId);
    final sourceName = walletById[tx.walletId]?.name ?? 'Wallet';
    final destName =
        tx.toWalletId != null ? walletById[tx.toWalletId!]?.name : null;

    final String subtitleText;
    if (tx.type == TransactionType.transfer && destName != null) {
      subtitleText = '$sourceName -> $destName • Non-budget movement';
    } else {
      final budgetLabel =
          tx.countsTowardBudget ? 'Counts in Budget' : 'Non-budget movement';
      subtitleText = '$sourceName • ${tx.type.label} • $budgetLabel';
    }

    final bool isInflow;
    final bool isOutflow;
    if (tx.type == TransactionType.transfer) {
      isInflow =
          filteredWalletId != null && tx.toWalletId == filteredWalletId;
      isOutflow =
          filteredWalletId != null && tx.walletId == filteredWalletId;
    } else {
      isInflow = tx.type == TransactionType.income ||
          tx.type == TransactionType.loanIn ||
          tx.type == TransactionType.repaymentIn;
      isOutflow = !isInflow;
    }

    final amountText = isInflow
        ? Money.format(tx.amountPaisa, showPlusSign: true)
        : (isOutflow
            ? '-${Money.format(tx.amountPaisa)}'
            : Money.format(tx.amountPaisa));

    final amountColor = isInflow
        ? AppColors.paboGreen
        : (isOutflow
            ? AppColors.deboCoral
            : theme.colorScheme.onSurface);

    final IconData leadingIcon;
    final Color leadingColor;
    if (tx.type == TransactionType.transfer) {
      leadingIcon = Icons.currency_exchange_rounded;
      leadingColor = AppColors.accentTeal;
    } else if (tx.type == TransactionType.income) {
      leadingIcon = Icons.add_card_rounded;
      leadingColor = AppColors.paboGreen;
    } else if (tx.type == TransactionType.loanOut ||
        tx.type == TransactionType.loanIn ||
        tx.type == TransactionType.repaymentIn ||
        tx.type == TransactionType.repaymentOut) {
      leadingIcon = Icons.people_outline_rounded;
      leadingColor = AppColors.warningAmber;
    } else {
      leadingIcon = category.icon;
      leadingColor = category.color;
    }

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: leadingColor.withAlpha(28),
          child: Icon(leadingIcon, color: leadingColor, size: 20),
        ),
        title: Text(
          tx.note.isEmpty ? tx.type.label : tx.note,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitleText),
        trailing: Text(
          amountText,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: amountColor,
          ),
        ),
      ),
    );
  }
}

class _CreateCustomWalletSheet extends ConsumerStatefulWidget {
  const _CreateCustomWalletSheet();

  @override
  ConsumerState<_CreateCustomWalletSheet> createState() =>
      _CreateCustomWalletSheetState();
}

class _CreateCustomWalletSheetState
    extends ConsumerState<_CreateCustomWalletSheet> {
  static const List<Color> _palette = [
    AppColors.customWalletIndigo,
    AppColors.accentTeal,
    AppColors.bkashPink,
    AppColors.nagadOrange,
    AppColors.handCashEmerald,
    AppColors.warningAmber,
    Color(0xFF0EA5E9),
    Color(0xFF8B5CF6),
  ];

  final _nameCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  Color _selectedColor = _palette.first;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _accountCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.savings_rounded, color: _selectedColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Create Custom Wallet',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Wallet Name (e.g., Tuition Savings, DBBL)',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _accountCtrl,
              decoration: const InputDecoration(
                labelText: 'Account / Card Number (optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _balanceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Initial Balance (৳)',
                prefixText: '৳ ',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Pocket Color',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final color in _palette)
                  InkWell(
                    onTap: () => setState(() => _selectedColor = color),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: _selectedColor == color
                            ? Border.all(
                                color: theme.colorScheme.onSurface,
                                width: 3,
                              )
                            : null,
                      ),
                      child: _selectedColor == color
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 18,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isSaving ? null : _submit,
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('Save Wallet'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a wallet name');
      return;
    }
    final rawBalance = _balanceCtrl.text.trim();
    final initialPaisa = rawBalance.isEmpty
        ? 0
        : (Money.tryParseInputToPaisa(rawBalance) ?? -1);
    if (initialPaisa < 0) {
      setState(() => _error = 'Enter a valid initial balance');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final uid = ref.read(activeUidProvider);
      final account = _accountCtrl.text.trim();
      await ref.read(walletRepositoryProvider).createCustomWallet(
            uid: uid,
            name: name,
            accountNumber: account.isEmpty ? null : account,
            initialBalancePaisa: initialPaisa,
            customColorValue: _selectedColor.toARGB32(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _WalletExpenseSheet extends ConsumerStatefulWidget {
  const _WalletExpenseSheet({
    required this.wallets,
    required this.initialWalletId,
  });

  final List<Wallet> wallets;
  final String initialWalletId;

  @override
  ConsumerState<_WalletExpenseSheet> createState() =>
      _WalletExpenseSheetState();
}

class _WalletExpenseSheetState extends ConsumerState<_WalletExpenseSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _walletId = widget.initialWalletId;
  String _categoryId = DefaultCategories.all.first.id;
  bool _isSaving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Log Wallet Expense',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('exp_wallet_$_walletId'),
              initialValue: _walletId,
              decoration: const InputDecoration(labelText: 'Pay From Wallet'),
              items: [
                for (final w in widget.wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Text('${w.name} (${Money.format(w.balancePaisa)})'),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _walletId = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('exp_cat_$_categoryId'),
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final cat in DefaultCategories.all)
                  DropdownMenuItem(value: cat.id, child: Text(cat.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _categoryId = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Expense Amount (৳)',
                prefixText: '৳ ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (e.g., Tong tea, Lunch)',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isSaving ? null : _submit,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    if (amountPaisa <= 0) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(walletRepositoryProvider).logExpense(
            uid: ref.read(activeUidProvider),
            walletId: _walletId,
            amountPaisa: amountPaisa,
            categoryId: _categoryId,
            note: _noteCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _WalletIncomeSheet extends ConsumerStatefulWidget {
  const _WalletIncomeSheet({
    required this.wallets,
    required this.initialWalletId,
  });

  final List<Wallet> wallets;
  final String initialWalletId;

  @override
  ConsumerState<_WalletIncomeSheet> createState() => _WalletIncomeSheetState();
}

class _WalletIncomeSheetState extends ConsumerState<_WalletIncomeSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController(text: 'Allowance from home');
  late String _walletId = widget.initialWalletId;
  bool _isSaving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add Income / Allowance',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('inc_wallet_$_walletId'),
              initialValue: _walletId,
              decoration: const InputDecoration(labelText: 'Deposit Into Wallet'),
              items: [
                for (final w in widget.wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Text('${w.name} (${Money.format(w.balancePaisa)})'),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _walletId = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (৳)',
                prefixText: '৳ ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Source / Note',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isSaving ? null : _submit,
              icon: const Icon(Icons.add_card_rounded),
              label: const Text('Save Allowance / Income'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    if (amountPaisa <= 0) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(walletRepositoryProvider).logIncome(
            uid: ref.read(activeUidProvider),
            walletId: _walletId,
            amountPaisa: amountPaisa,
            note: _noteCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}
