import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/default_categories.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/contact_person.dart';
import '../../../../domain/models/loan_entry.dart';
import '../../../../domain/models/wallet.dart';

/// Interactive 1-tap resolution card shown when a synced roommate logs a
/// `/shared_loans` entry and the viewer (`currentUid`) has not yet chosen
/// how that entry affects their personal wallets or monthly budget.
class CounterpartyResolutionCard extends ConsumerStatefulWidget {
  const CounterpartyResolutionCard({
    super.key,
    required this.entry,
    required this.currentUid,
    this.contact,
  });

  final LoanEntry entry;
  final String currentUid;
  final ContactPerson? contact;

  @override
  ConsumerState<CounterpartyResolutionCard> createState() =>
      _CounterpartyResolutionCardState();
}

class _CounterpartyResolutionCardState
    extends ConsumerState<CounterpartyResolutionCard> {
  String _selectedWalletId = 'wallet_cash';
  String _selectedCategoryId = 'tong_snacks';
  bool _isSubmitting = false;

  bool get _viewerReceivedMoney => switch (widget.entry.entryType) {
        LoanEntryType.loan => widget.entry.borrowerId == widget.currentUid,
        LoanEntryType.repayment ||
        LoanEntryType.settlement =>
          widget.entry.lenderId == widget.currentUid,
      };

  ContactPerson? _resolveContact(List<ContactPerson> contacts) {
    if (widget.contact != null) return widget.contact;
    for (final c in contacts) {
      if (widget.entry.connectionId != null &&
          c.connectionId == widget.entry.connectionId) {
        return c;
      }
      if (c.id == widget.entry.contactId) {
        return c;
      }
    }
    return null;
  }

  Future<void> _submit({
    required CounterpartyResolution resolution,
    String? targetWalletId,
    String? expenseCategoryId,
  }) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(loanRepositoryProvider).resolveCounterpartyImpact(
            currentUid: widget.currentUid,
            entry: widget.entry,
            resolution: resolution,
            targetWalletId: targetWalletId,
            expenseCategoryId: expenseCategoryId,
          );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };
    final contacts = switch (ref.watch(contactsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final contact = _resolveContact(contacts);

    final effectiveWalletId = wallets.any((w) => w.id == _selectedWalletId)
        ? _selectedWalletId
        : (wallets.isNotEmpty ? wallets.first.id : null);

    final selectedWallet = wallets
        .where((w) => w.id == effectiveWalletId)
        .firstOrNull;

    final effectiveCategoryId = DefaultCategories.all
            .any((c) => c.id == _selectedCategoryId)
        ? _selectedCategoryId
        : DefaultCategories.all.first.id;

    final amountStr = Money.format(widget.entry.amountPaisa);
    final senderName = contact?.displayName ?? 'Roommate';
    final noteText = widget.entry.note.trim().isEmpty
        ? widget.entry.entryType.label
        : widget.entry.note.trim();

    final walletActionLabel = selectedWallet == null
        ? 'Apply to Wallet'
        : (_viewerReceivedMoney
            ? '+ $amountStr to ${selectedWallet.name}'
            : '- $amountStr from ${selectedWallet.name}');

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      color: AppColors.warningAmber.withAlpha(isDark ? 26 : 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: AppColors.warningAmber.withAlpha(isDark ? 105 : 130),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.warningAmber.withAlpha(isDark ? 42 : 34),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.sync_problem_rounded,
                    color: AppColors.warningAmber,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Synced from $senderName: $amountStr ($noteText)',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Debt updated! Choose how this affects YOUR personal wallet or monthly budget:',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 400;

                Widget buildWalletRow() {
                  final dropdown = DropdownButtonFormField<String>(
                    key: ValueKey('wallet_${effectiveWalletId ?? 'none'}'),
                    initialValue: effectiveWalletId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Wallet',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      for (final w in wallets)
                        DropdownMenuItem<String>(
                          value: w.id,
                          child: Text(
                            '${w.name} (${Money.format(w.balancePaisa)})',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedWalletId = val);
                            }
                          },
                  );

                  final button = FilledButton.tonal(
                    onPressed: (_isSubmitting || effectiveWalletId == null)
                        ? null
                        : () => _submit(
                              resolution: CounterpartyResolution.walletApplied,
                              targetWalletId: effectiveWalletId,
                            ),
                    child: Text(
                      walletActionLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        dropdown,
                        const SizedBox(height: 8),
                        button,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: dropdown),
                      const SizedBox(width: 8),
                      button,
                    ],
                  );
                }

                Widget buildCategoryRow() {
                  final dropdown = DropdownButtonFormField<String>(
                    key: ValueKey('cat_$effectiveCategoryId'),
                    initialValue: effectiveCategoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Expense Category',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      for (final cat in DefaultCategories.all)
                        DropdownMenuItem<String>(
                          value: cat.id,
                          child: Row(
                            children: [
                              Icon(cat.icon, size: 16, color: cat.color),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  cat.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (val) {
                            if (val != null) {
                              setState(() => _selectedCategoryId = val);
                            }
                          },
                  );

                  final button = FilledButton.tonal(
                    onPressed: _isSubmitting
                        ? null
                        : () => _submit(
                              resolution: CounterpartyResolution.expenseLogged,
                              expenseCategoryId: effectiveCategoryId,
                            ),
                    child: const Text('Log Expense'),
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        dropdown,
                        const SizedBox(height: 8),
                        button,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: dropdown),
                      const SizedBox(width: 8),
                      button,
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wallets.isNotEmpty) ...[
                      buildWalletRow(),
                      const SizedBox(height: 10),
                    ],
                    buildCategoryRow(),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () => _submit(
                          resolution: CounterpartyResolution.dismissed,
                        ),
                child: const Text('Debt Only (Keep Wallets Untouched)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
