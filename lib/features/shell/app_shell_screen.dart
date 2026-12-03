import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/default_categories.dart';
import '../../core/constants/quick_presets.dart';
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

    return Scaffold(
      body: navigationShell,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showQuickEntrySheet(context, ref),
        icon: const Icon(Icons.bolt_rounded),
        label: const Text('Quick Log'),
      ),
      bottomNavigationBar: NavigationBar(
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
    );
  }

  void _showQuickEntrySheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => const _QuickActionModal(),
    );
  }
}

/// 3-Mode Quick-Log Bottom Sheet (`1-on-1 Loan`, `My Expense`, `Repayment`)
/// with 1-tap hostel note chips.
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

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<_QuickLogMode>(
              segments: const [
                ButtonSegment(
                  value: _QuickLogMode.loan,
                  label: Text('1-on-1 Loan'),
                  icon: Icon(Icons.swap_horiz_rounded),
                ),
                ButtonSegment(
                  value: _QuickLogMode.expense,
                  label: Text('My Expense'),
                  icon: Icon(Icons.receipt_long_rounded),
                ),
                ButtonSegment(
                  value: _QuickLogMode.repayment,
                  label: Text('Repayment'),
                  icon: Icon(Icons.handshake_outlined),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in QuickPresets.microAmountsPaisa)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(Money.format(preset)),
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
            TextField(
              controller: _customAmountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
            const SizedBox(height: 10),
            if (_mode == _QuickLogMode.loan) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('I Lent (Pabo)')),
                  ButtonSegment(value: false, label: Text('I Borrowed (Debo)')),
                ],
                selected: {_iLentMoney},
                onSelectionChanged: (s) => setState(() => _iLentMoney = s.first),
              ),
              const SizedBox(height: 10),
              _buildContactDropdown(contacts),
            ] else if (_mode == _QuickLogMode.repayment) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('I Paid Back')),
                  ButtonSegment(value: false, label: Text('Friend Paid Me')),
                ],
                selected: {_iPaidBack},
                onSelectionChanged: (s) => setState(() => _iPaidBack = s.first),
              ),
              const SizedBox(height: 10),
              _buildContactDropdown(contacts),
            ] else ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  isDense: true,
                ),
                items: [
                  for (final cat in DefaultCategories.all)
                    DropdownMenuItem(value: cat.id, child: Text(cat.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCategoryId = v);
                },
              ),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: wallets.isEmpty ? null : _selectedWalletId,
              decoration: const InputDecoration(
                labelText: 'Wallet',
                isDense: true,
              ),
              items: [
                for (final w in wallets)
                  DropdownMenuItem(
                    value: w.id,
                    child: Text('${w.name} (${Money.format(w.balancePaisa)})'),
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
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: validAmountPaisa == null ? null : () => _submit(context),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                validAmountPaisa == null
                    ? 'Enter valid amount'
                    : 'Save ${Money.format(validAmountPaisa)}',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactDropdown(List<ContactPerson> contacts) {
    return DropdownButtonFormField<String>(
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
