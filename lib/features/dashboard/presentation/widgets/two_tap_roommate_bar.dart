import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/contact_person.dart';
import '../../../../domain/models/wallet.dart';

/// Sub-3-second 2-tap roommate micro-lending bar with preset amount chips,
/// quick Hand Cash / bKash wallet toggle, and 4-second UNDO SnackBar.
class TwoTapRoommateBar extends ConsumerStatefulWidget {
  const TwoTapRoommateBar({super.key});

  @override
  ConsumerState<TwoTapRoommateBar> createState() => _TwoTapRoommateBarState();
}

class _TwoTapRoommateBarState extends ConsumerState<TwoTapRoommateBar> {
  int _selectedPaisa = QuickPresets.microAmountsPaisa[3]; // Default ৳50
  String _selectedWalletId = 'wallet_cash';
  bool _isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    final pinnedContacts = ref.watch(pinnedContactsProvider);
    final uid = ref.watch(activeUidProvider);
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };

    final cashWallet = _findWallet(wallets, WalletType.handCash, 'wallet_cash');
    final bkashWallet = _findWallet(wallets, WalletType.bkash, 'wallet_bkash');

    final cashId = cashWallet?.id ?? 'wallet_cash';
    final bkashId = bkashWallet?.id ?? 'wallet_bkash';

    if (_selectedWalletId != cashId && _selectedWalletId != bkashId) {
      _selectedWalletId = cashId;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '2-Tap Instant Lend',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            _WalletQuickToggle(
              cashLabel: cashWallet?.name ?? 'Hand Cash',
              bkashLabel: bkashWallet?.name ?? 'bKash',
              isCashSelected: _selectedWalletId == cashId,
              onSelectCash: () => setState(() => _selectedWalletId = cashId),
              onSelectBkash: () => setState(() => _selectedWalletId = bkashId),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: QuickPresets.microAmountsPaisa.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final preset = QuickPresets.microAmountsPaisa[index];
              final isSelected = _selectedPaisa == preset;
              return ChoiceChip(
                label: Text(
                  Money.format(preset),
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                selected: isSelected,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _selectedPaisa = preset),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        if (pinnedContacts.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Pin roommates in Khata to enable 2-tap instant lending.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          )
        else
          SizedBox(
            height: 68,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pinnedContacts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final friend = pinnedContacts[index];
                return ActionChip(
                  avatar: CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.primarySeed.withAlpha(35),
                    child: Text(
                      friend.initials,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          friend.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Lent ${Money.format(_selectedPaisa)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  onPressed: _isSubmitting
                      ? null
                      : () => _handleQuickLend(
                            context: context,
                            uid: uid,
                            friend: friend,
                          ),
                );
              },
            ),
          ),
      ],
    );
  }

  Wallet? _findWallet(List<Wallet> wallets, WalletType type, String fallbackId) {
    for (final w in wallets) {
      if (w.type == type) return w;
    }
    for (final w in wallets) {
      if (w.id == fallbackId) return w;
    }
    return null;
  }

  Future<void> _handleQuickLend({
    required BuildContext context,
    required String uid,
    required ContactPerson friend,
  }) async {
    setState(() => _isSubmitting = true);
    try {
      final loanRepo = ref.read(loanRepositoryProvider);
      final amount = _selectedPaisa;
      final created = await loanRepo.recordLoan(
        currentUid: uid,
        contact: friend,
        currentUserIsLender: true,
        amountPaisa: amount,
        walletId: _selectedWalletId,
        note: 'Quick hostel micro-loan',
      );
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text(
            'Lent ${Money.format(amount)} to ${friend.displayName}',
          ),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () {
              loanRepo.softDeleteEntry(
                currentUid: uid,
                entry: created,
              );
            },
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}

class _WalletQuickToggle extends StatelessWidget {
  const _WalletQuickToggle({
    required this.cashLabel,
    required this.bkashLabel,
    required this.isCashSelected,
    required this.onSelectCash,
    required this.onSelectBkash,
  });

  final String cashLabel;
  final String bkashLabel;
  final bool isCashSelected;
  final VoidCallback onSelectCash;
  final VoidCallback onSelectBkash;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withAlpha(140),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TogglePill(
            label: cashLabel,
            selected: isCashSelected,
            color: AppColors.handCashEmerald,
            onTap: onSelectCash,
          ),
          const SizedBox(width: 2),
          _TogglePill(
            label: bkashLabel,
            selected: !isCashSelected,
            color: AppColors.bkashPink,
            onTap: onSelectBkash,
          ),
        ],
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? color.withAlpha(36) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color.withAlpha(140) : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? color : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
