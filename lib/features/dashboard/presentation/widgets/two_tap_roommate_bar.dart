import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/contact_person.dart';
import '../../../../domain/models/wallet.dart';

/// Sub-3-second 2-tap roommate micro-lending card styled in calm Material You
/// surfaces: flat segmented wallet toggle, clean preset pills, circular
/// roommate quick-tap targets, and 4-second UNDO SnackBar.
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

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '2-Tap Instant Lend',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: _WalletQuickToggle(
                    cashLabel: cashWallet?.name ?? 'Hand Cash',
                    bkashLabel: bkashWallet?.name ?? 'bKash',
                    isCashSelected: _selectedWalletId == cashId,
                    onSelectCash: () =>
                        setState(() => _selectedWalletId = cashId),
                    onSelectBkash: () =>
                        setState(() => _selectedWalletId = bkashId),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0;
                      i < QuickPresets.microAmountsPaisa.length;
                      i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Builder(
                      builder: (context) {
                        final preset = QuickPresets.microAmountsPaisa[i];
                        final isSelected = _selectedPaisa == preset;
                        return InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _selectedPaisa = preset),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.primarySeed
                                  : surfaceContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              Money.format(preset),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontFeatures: AppColors.tabularFigures,
                                color: isSelected
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (pinnedContacts.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Pin roommates in Khata to enable 2-tap instant lending.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < pinnedContacts.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Builder(
                        builder: (context) {
                          final friend = pinnedContacts[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _isSubmitting
                                ? null
                                : () => _handleQuickLend(
                                      context: context,
                                      uid: uid,
                                      friend: friend,
                                    ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: surfaceContainer,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: primaryContainer,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      friend.initials,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        friend.displayName,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        'Lent ${Money.format(_selectedPaisa)}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 10.5,
                                              fontFeatures:
                                                  AppColors.tabularFigures,
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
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
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerFor(brightness),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: _TogglePill(
              label: cashLabel,
              selected: isCashSelected,
              onTap: onSelectCash,
            ),
          ),
          const SizedBox(width: 2),
          Flexible(
            child: _TogglePill(
              label: bkashLabel,
              selected: !isCashSelected,
              onTap: onSelectBkash,
            ),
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
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppColors.darkCard : AppColors.lightSurface)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
