import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/default_categories.dart';
import '../../core/constants/quick_presets.dart';
import '../../core/utils/money.dart';
import '../../data/providers/repository_providers.dart';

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

/// Functional baseline Quick-Log bottom sheet (expanded in TASK_02 by Carbon/Neon).
class _QuickActionModal extends ConsumerStatefulWidget {
  const _QuickActionModal();

  @override
  ConsumerState<_QuickActionModal> createState() => _QuickActionModalState();
}

class _QuickActionModalState extends ConsumerState<_QuickActionModal> {
  bool _isLoanMode = true;
  bool _iLentMoney = true;
  int _selectedPaisa = QuickPresets.microAmountsPaisa[3]; // Default ৳50
  String? _selectedContactId;
  String _selectedWalletId = 'wallet_cash';
  String _selectedCategoryId = DefaultCategories.all[1].id; // Tong & Snacks
  final _noteCtrl = TextEditingController();
  final _customAmountCtrl = TextEditingController(text: '50');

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
      _ => const [],
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const [],
    };
    if (_selectedContactId == null && contacts.isNotEmpty) {
      _selectedContactId = contacts.first.id;
    }
    if (wallets.isNotEmpty &&
        !wallets.any((w) => w.id == _selectedWalletId)) {
      _selectedWalletId = wallets.first.id;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('1-on-1 Loan'),
                  icon: Icon(Icons.swap_horiz_rounded),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('My Expense'),
                  icon: Icon(Icons.receipt_long_rounded),
                ),
              ],
              selected: {_isLoanMode},
              onSelectionChanged: (s) => setState(() => _isLoanMode = s.first),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in QuickPresets.microAmountsPaisa)
                  ChoiceChip(
                    label: Text(Money.format(preset)),
                    selected: _selectedPaisa == preset,
                    onSelected: (_) {
                      setState(() {
                        _selectedPaisa = preset;
                        _customAmountCtrl.text =
                            (preset ~/ Money.paisaPerTaka).toString();
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _customAmountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (৳ Tk)',
                prefixText: '৳ ',
              ),
              onChanged: (val) {
                final parsed = Money.tryParseInputToPaisa(val);
                if (parsed != null && parsed > 0) {
                  setState(() => _selectedPaisa = parsed);
                }
              },
            ),
            const SizedBox(height: 12),
            if (_isLoanMode) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('I Lent (Pabo)')),
                  ButtonSegment(value: false, label: Text('I Borrowed (Debo)')),
                ],
                selected: {_iLentMoney},
                onSelectionChanged: (s) => setState(() => _iLentMoney = s.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedContactId,
                decoration: const InputDecoration(labelText: 'Hostel Friend / Contact'),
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
              ),
            ] else ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final cat in DefaultCategories.all)
                    DropdownMenuItem(value: cat.id, child: Text(cat.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCategoryId = v);
                },
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: wallets.isEmpty ? null : _selectedWalletId,
              decoration: const InputDecoration(labelText: 'Wallet'),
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
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Short Note (e.g., Tong tea, Rickshaw)',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => _submit(context),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text('Save ${Money.format(_selectedPaisa)}'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(BuildContext context) async {
    final parsed = Money.tryParseInputToPaisa(_customAmountCtrl.text);
    final amountPaisa = (parsed != null && parsed > 0) ? parsed : _selectedPaisa;
    if (amountPaisa <= 0) return;

    final uid = ref.read(activeUidProvider);

    if (_isLoanMode) {
      final contacts = switch (ref.read(contactsStreamProvider)) {
        AsyncData(:final value) => value,
        _ => const [],
      };
      final target = contacts
          .where((c) => c.id == _selectedContactId)
          .firstOrNull;
      if (target == null) return;

      await ref.read(loanRepositoryProvider).recordLoan(
            currentUid: uid,
            contact: target,
            currentUserIsLender: _iLentMoney,
            amountPaisa: amountPaisa,
            walletId: _selectedWalletId,
            note: _noteCtrl.text.trim(),
          );
    } else {
      await ref.read(walletRepositoryProvider).logExpense(
            uid: uid,
            walletId: _selectedWalletId,
            amountPaisa: amountPaisa,
            categoryId: _selectedCategoryId,
            note: _noteCtrl.text.trim(),
          );
    }

    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }
}
