import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/default_categories.dart';
import '../../core/constants/quick_presets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/wallet.dart';

enum _QuickLogMode { loan, expense, repayment }

class AppShellScreen extends ConsumerWidget {
  const AppShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debtSummary = ref.watch(debtSummaryProvider);
    final pendingCount = debtSummary.pendingResolutionEntries.length;
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      body: navigationShell,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showQuickEntrySheet(context, ref),
        icon: const Icon(Icons.bolt_rounded),
        label: const Text(
          'Quick Log',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.hairlineFor(brightness)),
          ),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.people_outline_rounded),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.people_rounded),
              ),
              label: 'Khata',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Wallets',
            ),
            const NavigationDestination(
              icon: Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: Icon(Icons.pie_chart_rounded),
              label: 'Budget',
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickEntrySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => const _QuickActionModal(),
    );
  }
}

/// 3-Mode Quick-Log Bottom Sheet (`1-on-1 Loan`, `My Expense`, `Repayment`)
/// with live amount readout, bump chips, coupled wallet selector, and 1-tap note chips.
class _QuickActionModal extends ConsumerStatefulWidget {
  const _QuickActionModal();

  @override
  ConsumerState<_QuickActionModal> createState() => _QuickActionModalState();
}

class _QuickActionModalState extends ConsumerState<_QuickActionModal> {
  static const List<String> _noteChips = [
    'Tong tea',
    'Rickshaw',
    'Photocopy',
    'Meal',
    'Recharge',
  ];
  static const List<int> _bumpTakaOptions = [20, 40, 50, 100];

  _QuickLogMode _mode = _QuickLogMode.loan;
  bool _iLentMoney = true;
  bool _iPaidBack = true;
  String? _selectedContactId;
  String _selectedWalletId = 'wallet_cash';
  String _selectedCategoryId = DefaultCategories.all[1].id; // Tong & Snacks
  final _noteCtrl = TextEditingController();
  final _customAmountCtrl = TextEditingController(text: '50');

  int? get _validAmountPaisa {
    final parsed = Money.tryParseInputToPaisa(_customAmountCtrl.text);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  void _bumpAmountBy(int addTaka) {
    final currentPaisa = _validAmountPaisa ?? 0;
    final nextPaisa = currentPaisa + Money.fromTaka(addTaka);
    final wholeTaka = nextPaisa ~/ Money.paisaPerTaka;
    final rem = nextPaisa % Money.paisaPerTaka;
    setState(() {
      _customAmountCtrl.text = rem == 0
          ? '$wholeTaka'
          : (nextPaisa / Money.paisaPerTaka).toStringAsFixed(2);
    });
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _customAmountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contacts = switch (ref.watch(contactsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    if (_selectedContactId == null && contacts.isNotEmpty) {
      _selectedContactId = contacts.first.id;
    }
    if (wallets.isNotEmpty &&
        !wallets.any((w) => w.id == _selectedWalletId)) {
      _selectedWalletId = wallets.first.id;
    }

    final validAmountPaisa = _validAmountPaisa;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    final (modeCaption, modeColor) = switch (_mode) {
      _QuickLogMode.loan => _iLentMoney
          ? ('Lending • Pabo', paboColor)
          : ('Borrowing • Debo', deboColor),
      _QuickLogMode.expense => ('Personal Expense • Budgeted', warningColor),
      _QuickLogMode.repayment => _iPaidBack
          ? ('Paying Back Debt', deboColor)
          : ('Receiving Repayment', paboColor),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 18, color: accentColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        modeCaption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: modeColor,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        setState(() => _customAmountCtrl.clear());
                      },
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SegmentedButton<_QuickLogMode>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: _QuickLogMode.loan,
                      label: Text(
                        '1-on-1 Loan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.swap_horiz_rounded, size: 17),
                    ),
                    ButtonSegment(
                      value: _QuickLogMode.expense,
                      label: Text(
                        'My Expense',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.receipt_long_rounded, size: 17),
                    ),
                    ButtonSegment(
                      value: _QuickLogMode.repayment,
                      label: Text(
                        'Repayment',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.handshake_outlined, size: 17),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: modeColor.withAlpha(
                      brightness == Brightness.light ? 14 : 20,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: modeColor.withAlpha(65),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _customAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount (৳ Tk)',
                          prefixText: '৳ ',
                          isDense: true,
                          errorText: validAmountPaisa == null
                              ? 'Enter an amount greater than ৳0'
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var i = 0;
                              i < _bumpTakaOptions.length;
                              i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  side: BorderSide(
                                    color: AppColors.hairlineFor(brightness),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () =>
                                    _bumpAmountBy(_bumpTakaOptions[i]),
                                child: Text(
                                  '+${_bumpTakaOptions[i]}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: AppColors.tabularFigures,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in QuickPresets.microAmountsPaisa)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          Money.format(preset),
                          style: const TextStyle(
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                        selected: validAmountPaisa == preset,
                        onSelected: (_) {
                          setState(() {
                            _customAmountCtrl.text =
                                (preset ~/ Money.paisaPerTaka).toString();
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_mode == _QuickLogMode.loan) ...[
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text(
                          'I Lent (Pabo)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(
                          'I Borrowed (Debo)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {_iLentMoney},
                    onSelectionChanged: (s) =>
                        setState(() => _iLentMoney = s.first),
                  ),
                  const SizedBox(height: 10),
                  _buildContactDropdown(contacts),
                ] else if (_mode == _QuickLogMode.repayment) ...[
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text(
                          'I Paid Back',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(
                          'Friend Paid Me',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {_iPaidBack},
                    onSelectionChanged: (s) =>
                        setState(() => _iPaidBack = s.first),
                  ),
                  const SizedBox(height: 10),
                  _buildContactDropdown(contacts),
                ] else ...[
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _selectedCategoryId,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      isDense: true,
                    ),
                    items: [
                      for (final cat in DefaultCategories.all)
                        DropdownMenuItem(
                          value: cat.id,
                          child: Row(
                            children: [
                              Icon(cat.icon, size: 17, color: cat.color),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  cat.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedCategoryId = v);
                    },
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: wallets.isEmpty ? null : _selectedWalletId,
                  decoration: const InputDecoration(
                    labelText: 'Wallet',
                    isDense: true,
                  ),
                  items: [
                    for (final w in wallets)
                      DropdownMenuItem(
                        value: w.id,
                        child: Row(
                          children: [
                            Icon(w.type.icon, size: 17, color: w.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${w.name} (${Money.format(w.balancePaisa)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedWalletId = v);
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final notePreset in _noteChips)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(notePreset),
                        onPressed: () {
                          setState(() {
                            _noteCtrl.text = notePreset;
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Short Note (e.g., Tong tea, Rickshaw)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed:
                      validAmountPaisa == null ? null : () => _submit(context),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      validAmountPaisa == null
                          ? 'Enter valid amount'
                          : 'Save ${Money.format(validAmountPaisa)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactDropdown(List<ContactPerson> contacts) {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _selectedContactId,
      decoration: const InputDecoration(
        labelText: 'Hostel Friend / Contact',
        isDense: true,
      ),
      items: [
        for (final c in contacts)
          DropdownMenuItem(
            value: c.id,
            child: Text(
              c.isSyncedAppUser
                  ? '${c.displayName} (Synced)'
                  : '${c.displayName} (Offline)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) => setState(() => _selectedContactId = v),
    );
  }

  Future<void> _submit(BuildContext context) async {
    final amountPaisa = _validAmountPaisa;
    if (amountPaisa == null || amountPaisa <= 0) return;

    final uid = ref.read(activeUidProvider);
    final note = _noteCtrl.text.trim();

    if (_mode == _QuickLogMode.loan || _mode == _QuickLogMode.repayment) {
      final contacts = switch (ref.read(contactsStreamProvider)) {
        AsyncData(:final value) => value,
        _ => const <ContactPerson>[],
      };
      final target = contacts
          .where((c) => c.id == _selectedContactId)
          .firstOrNull;
      if (target == null) return;

      if (_mode == _QuickLogMode.loan) {
        await ref.read(loanRepositoryProvider).recordLoan(
              currentUid: uid,
              contact: target,
              currentUserIsLender: _iLentMoney,
              amountPaisa: amountPaisa,
              walletId: _selectedWalletId,
              note: note,
            );
      } else {
        await ref.read(loanRepositoryProvider).recordRepayment(
              currentUid: uid,
              contact: target,
              currentUserPaidBack: _iPaidBack,
              amountPaisa: amountPaisa,
              walletId: _selectedWalletId,
              note: note,
            );
      }
    } else {
      await ref.read(walletRepositoryProvider).logExpense(
            uid: uid,
            walletId: _selectedWalletId,
            amountPaisa: amountPaisa,
            categoryId: _selectedCategoryId,
            note: note,
          );
    }

    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }
}
