import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/quick_log_sheet.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';
import 'widgets/wallet_brand_card.dart';
import 'widgets/wallet_swap_module.dart';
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
/// Connected Notched Cash-Out / Swap Module + Filterable Wallet Ledger (`R4`).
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
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final cardSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final hairline = AppColors.hairlineFor(brightness);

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
            tooltip: 'Quick Log',
            icon: const Icon(Icons.bolt_rounded),
            onPressed: () => QuickLogSheet.show(context),
          ),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 116),
            children: [
              _TotalBalanceBanner(
                totalAvailablePaisa: totalAvailablePaisa,
                activeWalletCount: activeWallets.length,
                onTransfer: () => WalletTransferSheet.show(context),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 600 && activeWallets.length > 1) {
                    final rows = <Widget>[];
                    for (var i = 0; i < activeWallets.length; i += 2) {
                      final left = activeWallets[i];
                      final right = i + 1 < activeWallets.length
                          ? activeWallets[i + 1]
                          : null;
                      rows.add(
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: WalletBrandCard(
                                    wallet: left,
                                    onAddExpense: () => _showExpenseSheet(
                                      context,
                                      activeWallets,
                                      left.id,
                                    ),
                                    onAddIncome: () => _showIncomeSheet(
                                      context,
                                      activeWallets,
                                      left.id,
                                    ),
                                    onTransfer: () => WalletTransferSheet.show(
                                      context,
                                      initialFromWalletId: left.id,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: right != null
                                      ? WalletBrandCard(
                                          wallet: right,
                                          onAddExpense: () => _showExpenseSheet(
                                            context,
                                            activeWallets,
                                            right.id,
                                          ),
                                          onAddIncome: () => _showIncomeSheet(
                                            context,
                                            activeWallets,
                                            right.id,
                                          ),
                                          onTransfer: () =>
                                              WalletTransferSheet.show(
                                                context,
                                                initialFromWalletId: right.id,
                                              ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    return Column(children: rows);
                  }

                  return Column(
                    children: [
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
                    ],
                  );
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => _showCreateCustomWalletSheet(context),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: cardSurface,
                    side: BorderSide(color: hairline),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                  ),
                  icon: const Icon(Icons.savings_outlined, size: 18),
                  label: const Text('+ Create Custom Wallet'),
                ),
              ),
              const SizedBox(height: 16),

              // Connected Notched Cash-Out & Swap Module
              const WalletSwapModule(),

              const SizedBox(height: 22),
              Text(
                'Recent Wallet Activity',
                style: AppTheme.textStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _WalletFilterPillChip(
                      selected: _selectedWalletIdFilter == null,
                      label: 'All Wallets',
                      onSelected: () {
                        setState(() => _selectedWalletIdFilter = null);
                      },
                    ),
                    for (final w in activeWallets) ...[
                      const SizedBox(width: 8),
                      _WalletFilterPillChip(
                        selected: _selectedWalletIdFilter == w.id,
                        label: _walletFilterChipLabel(w),
                        onSelected: () {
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
                      _WalletFilterPillChip(
                        selected: _selectedTxGroup == group,
                        label: group.label,
                        onSelected: () {
                          setState(() => _selectedTxGroup = group);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: AppMotion.durationFor(context, AppMotion.state),
                switchInCurve: AppMotion.decelerate,
                switchOutCurve: AppMotion.exit,
                layoutBuilder: (currentChild, previousChildren) {
                  return Stack(
                    alignment: Alignment.topCenter,
                    children: <Widget>[
                      ...previousChildren,
                      ?currentChild,
                    ],
                  );
                },
                child: filteredTxs.isEmpty
                    ? Container(
                        key: ValueKey<String>(
                          'tx_empty_${_selectedWalletIdFilter ?? 'all'}_${_selectedTxGroup.name}',
                        ),
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: cardSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: hairline),
                          boxShadow:
                              isDark ? null : AppColors.lightCardShadow,
                        ),
                        padding: const EdgeInsets.all(24),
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
                              style: AppTheme.textStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Container(
                        key: ValueKey<String>(
                          'tx_list_${_selectedWalletIdFilter ?? 'all'}_${_selectedTxGroup.name}',
                        ),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: cardSurface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: hairline),
                          boxShadow:
                              isDark ? null : AppColors.lightCardShadow,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0;
                                i < filteredTxs.take(25).length;
                                i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  thickness: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: hairline,
                                ),
                              _WalletTransactionTile(
                                tx: filteredTxs[i],
                                walletById: walletById,
                                filteredWalletId: _selectedWalletIdFilter,
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCreateCustomWalletSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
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
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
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
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (ctx) => _WalletIncomeSheet(
        wallets: wallets,
        initialWalletId: initialWalletId,
      ),
    );
  }
}

class _WalletFilterPillChip extends StatelessWidget {
  const _WalletFilterPillChip({
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final bool selected;
  final String label;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final selectedBg = isDark ? AppColors.indigoStart : AppColors.obsidian;
    final unselectedBg = isDark
        ? AppColors.darkCard
        : AppColors.lightSurface;

    return FilterChip(
      showCheckmark: false,
      selected: selected,
      backgroundColor: unselectedBg,
      selectedColor: selectedBg,
      side: BorderSide(
        color: selected ? selectedBg : AppColors.hairlineFor(brightness),
      ),
      shape: const StadiumBorder(),
      label: Text(
        label,
        style: AppTheme.textStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? Colors.white : theme.colorScheme.onSurface,
        ),
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _TotalBalanceBanner extends StatelessWidget {
  const _TotalBalanceBanner({
    required this.totalAvailablePaisa,
    required this.activeWalletCount,
    required this.onTransfer,
  });

  final int totalAvailablePaisa;
  final int activeWalletCount;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.heroIndigoGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x287B72F7),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Total Available Balance',
                      style: AppTheme.textStyle(
                        color: Colors.white.withAlpha(225),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(34),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$activeWalletCount active',
                        style: AppTheme.textStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedPaisaText(
                    paisa: totalAvailablePaisa,
                    style: AppTheme.textStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      height: 1.1,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: onTransfer,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.obsidian,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            ),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Transfer'),
          ),
        ],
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

    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final accentColor = AppColors.accentFor(brightness);
    final warningColor = AppColors.warningFor(brightness);

    final amountColor = isInflow ? paboColor : theme.colorScheme.onSurface;

    final IconData leadingIcon;
    final Color leadingBg;
    final Color leadingFg;
    if (tx.type == TransactionType.transfer) {
      leadingIcon = Icons.currency_exchange_rounded;
      leadingBg = AppColors.tertiaryContainerFor(brightness);
      leadingFg = AppColors.onTertiaryContainerFor(brightness);
    } else if (tx.type == TransactionType.income) {
      leadingIcon = Icons.add_card_rounded;
      leadingBg = AppColors.primaryContainerFor(brightness);
      leadingFg = AppColors.onPrimaryContainerFor(brightness);
    } else if (tx.type == TransactionType.loanOut ||
        tx.type == TransactionType.loanIn ||
        tx.type == TransactionType.repaymentIn ||
        tx.type == TransactionType.repaymentOut) {
      leadingIcon = Icons.people_outline_rounded;
      leadingBg = AppColors.secondaryContainerFor(brightness);
      leadingFg = AppColors.onSecondaryContainerFor(brightness);
    } else if (tx.type == TransactionType.transferFee) {
      leadingIcon = Icons.percent_rounded;
      leadingBg = AppColors.secondaryContainerFor(brightness);
      leadingFg = warningColor;
    } else {
      leadingIcon = category.icon;
      leadingBg = AppColors.surfaceContainerFor(brightness);
      leadingFg = isOutflow ? theme.colorScheme.onSurface : accentColor;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: leadingBg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(leadingIcon, color: leadingFg, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.note.isEmpty ? tx.type.label : tx.note,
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
                  subtitleText,
                  maxLines: 2,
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
                amountText,
                style: AppTheme.textStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  fontFeatures: AppColors.tabularFigures,
                  color: tx.type == TransactionType.transferFee
                      ? deboColor
                      : amountColor,
                ),
              ),
            ),
          ),
        ],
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
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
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
                    style: AppTheme.textStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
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
              decoration: InputDecoration(
                labelText: 'Initial Balance (৳)',
                prefixText: '৳ ',
                hintText: '0',
                helperText:
                    'Balance in this wallet as of today (${DateFormat('d MMM yyyy').format(DateTime.now())})',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Pocket Color',
              style: AppTheme.textStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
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
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.indigoStart : AppColors.obsidian,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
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
    if (_isSaving) return;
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
    final messenger = ScaffoldMessenger.maybeOf(context);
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
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: 'Created wallet "$name" (${Money.format(initialPaisa)})',
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: _friendlyWalletError(
            e,
            fallback: 'Could not create wallet. Please try again.',
          ),
          isError: true,
        );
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
  String? _amountError;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Log Wallet Expense',
              style: AppTheme.textStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('exp_wallet_$_walletId'),
              initialValue: _walletId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Pay From Wallet'),
              items: [
                for (final w in widget.wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Text(
                      '${w.name} (${Money.format(w.balancePaisa)})',
                      overflow: TextOverflow.ellipsis,
                    ),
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
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final cat in DefaultCategories.all)
                  DropdownMenuItem(
                    value: cat.id,
                    child: Text(
                      cat.label,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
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
              decoration: InputDecoration(
                labelText: 'Expense Amount (৳)',
                prefixText: '৳ ',
                errorText: _amountError,
              ),
              onChanged: (_) {
                if (_amountError != null) {
                  setState(() => _amountError = null);
                }
              },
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
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.indigoStart : AppColors.obsidian,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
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
    if (_isSaving) return;
    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    if (amountPaisa <= 0) {
      setState(() => _amountError = 'Enter an amount greater than ৳0');
      return;
    }

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(walletRepositoryProvider).logExpense(
            uid: ref.read(activeUidProvider),
            walletId: _walletId,
            amountPaisa: amountPaisa,
            categoryId: _categoryId,
            note: _noteCtrl.text.trim(),
          );
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: 'Logged ${Money.format(amountPaisa)} expense',
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: _friendlyWalletError(
            e,
            fallback: 'Could not save expense. Please try again.',
          ),
          isError: true,
        );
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
  String? _amountError;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add Income / Allowance',
              style: AppTheme.textStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('inc_wallet_$_walletId'),
              initialValue: _walletId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Deposit Into Wallet',
              ),
              items: [
                for (final w in widget.wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Text(
                      '${w.name} (${Money.format(w.balancePaisa)})',
                      overflow: TextOverflow.ellipsis,
                    ),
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
              decoration: InputDecoration(
                labelText: 'Amount (৳)',
                prefixText: '৳ ',
                errorText: _amountError,
              ),
              onChanged: (_) {
                if (_amountError != null) {
                  setState(() => _amountError = null);
                }
              },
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
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.indigoStart : AppColors.obsidian,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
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
    if (_isSaving) return;
    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    if (amountPaisa <= 0) {
      setState(() => _amountError = 'Enter an amount greater than ৳0');
      return;
    }

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(walletRepositoryProvider).logIncome(
            uid: ref.read(activeUidProvider),
            walletId: _walletId,
            amountPaisa: amountPaisa,
            note: _noteCtrl.text.trim(),
          );
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: 'Added ${Money.format(amountPaisa)} allowance / income',
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: _friendlyWalletError(
            e,
            fallback: 'Could not save allowance. Please try again.',
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

String _friendlyWalletError(Object error, {required String fallback}) {
  return switch (error) {
    ArgumentError(:final message)
        when message is String &&
            message.trim().isNotEmpty &&
            !message.toLowerCase().contains('http') &&
            !message.toLowerCase().contains('neon') =>
      message.trim(),
    _ => fallback,
  };
}
