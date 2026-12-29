import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/contact_person.dart';
import '../../../../domain/models/wallet.dart';

/// R2 2-Tap Instant Lend Card:
/// - `#FFFFFF` `24px` card (`1px` `#E6E8EF` border in light mode)
/// - `'2-Tap Instant Lend'` header + wallet selector pill (`Hand Cash` / `bKash` / active wallets)
/// - 4 quick-amount preset pill chips (`৳20`, `৳40`, `৳50`, `৳100`; active `#141519` fill)
/// - Horizontal pinned-roommate avatar strip with synced mint / local apricot status dot
/// - 1 tap records loan (`countsTowardBudget: false`) and shows `AppToast` with `'UNDO'`
class TwoTapRoommateBar extends ConsumerStatefulWidget {
  const TwoTapRoommateBar({super.key});

  @override
  ConsumerState<TwoTapRoommateBar> createState() => _TwoTapRoommateBarState();
}

class _TwoTapRoommateBarState extends ConsumerState<TwoTapRoommateBar> {
  int _selectedPaisa = QuickPresets.instantLendPresetsPaisa[2]; // Default ৳50
  String _selectedWalletId = 'wallet_cash';
  bool _walletManuallyChosen = false;
  bool _isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    final pinnedContacts = ref.watch(pinnedContactsProvider);
    final uid = ref.watch(activeUidProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };

    if (!_walletManuallyChosen && currentUser != null) {
      final preferred = currentUser.defaultWalletId;
      if (wallets.any((w) => w.id == preferred)) {
        _selectedWalletId = preferred;
      }
    }

    final cashWallet = _findWallet(wallets, WalletType.handCash, 'wallet_cash');
    final bkashWallet = _findWallet(wallets, WalletType.bkash, 'wallet_bkash');

    final cashId = cashWallet?.id ?? 'wallet_cash';
    final bkashId = bkashWallet?.id ?? 'wallet_bkash';

    final hasSelected = wallets.any((w) => w.id == _selectedWalletId);
    if (!hasSelected &&
        _selectedWalletId != cashId &&
        _selectedWalletId != bkashId) {
      _selectedWalletId = wallets.isNotEmpty ? wallets.first.id : cashId;
    }

    final extraWallets = wallets
        .where((w) => w.id != cashId && w.id != bkashId)
        .toList();
    final selectedExtraWallet =
        extraWallets.where((w) => w.id == _selectedWalletId).firstOrNull;

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final hairline = AppColors.hairlineFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: hairline, width: 1),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Wallet Selector Pill
          Row(
            children: [
              Expanded(
                child: Text(
                  '2-Tap Instant Lend',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: _WalletQuickSelector(
                  cashLabel: cashWallet?.name ?? 'Hand Cash',
                  bkashLabel: bkashWallet?.name ?? 'bKash',
                  selectedWalletId: _selectedWalletId,
                  cashId: cashId,
                  bkashId: bkashId,
                  extraWallets: extraWallets,
                  selectedExtraWallet: selectedExtraWallet,
                  onSelectWallet: (walletId) => setState(() {
                    _walletManuallyChosen = true;
                    _selectedWalletId = walletId;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4 Quick-Amount Preset Pill Chips (৳20, ৳40, ৳50, ৳100)
          Row(
            children: [
              for (var i = 0;
                  i < QuickPresets.instantLendPresetsPaisa.length;
                  i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _AmountPresetPill(
                    amountPaisa: QuickPresets.instantLendPresetsPaisa[i],
                    isSelected:
                        _selectedPaisa == QuickPresets.instantLendPresetsPaisa[i],
                    onTap: () => setState(
                      () => _selectedPaisa =
                          QuickPresets.instantLendPresetsPaisa[i],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Horizontal Pinned-Roommate Avatar Strip
          if (pinnedContacts.isEmpty)
            Material(
              color: surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => context.go('/lending'),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Pin roommates in Khata to enable 2-tap instant lending.',
                          style: AppTheme.textStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < pinnedContacts.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _RoommateQuickChip(
                      contact: pinnedContacts[i],
                      selectedPaisa: _selectedPaisa,
                      avatarBg: primaryContainer,
                      avatarFg: onPrimaryContainer,
                      cardBg: surfaceContainer,
                      hairline: hairline,
                      enabled: !_isSubmitting,
                      onTap: () => _handleQuickLend(
                        context: context,
                        uid: uid,
                        friend: pinnedContacts[i],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Wallet? _findWallet(
    List<Wallet> wallets,
    WalletType type,
    String fallbackId,
  ) {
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
      AppToast.show(
        context,
        message: 'Lent ${Money.format(amount)} to ${friend.displayName}',
        undoLabel: 'UNDO',
        onUndo: () {
          unawaited(
            loanRepo.softDeleteEntry(
              currentUid: uid,
              entry: created,
            ),
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}

class _AmountPresetPill extends StatelessWidget {
  const _AmountPresetPill({
    required this.amountPaisa,
    required this.isSelected,
    required this.onTap,
  });

  final int amountPaisa;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final activeBg = isDark ? AppColors.indigoStart : AppColors.obsidian;
    final inactiveBg = AppColors.surfaceContainerFor(brightness);

    return PressScale(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            curve: AppMotion.decelerate,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: isSelected ? activeBg : inactiveBg,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                Money.format(amountPaisa),
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  fontFeatures: AppColors.tabularFigures,
                  color:
                      isSelected ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoommateQuickChip extends StatelessWidget {
  const _RoommateQuickChip({
    required this.contact,
    required this.selectedPaisa,
    required this.avatarBg,
    required this.avatarFg,
    required this.cardBg,
    required this.hairline,
    required this.enabled,
    required this.onTap,
  });

  final ContactPerson contact;
  final int selectedPaisa;
  final Color avatarBg;
  final Color avatarFg;
  final Color cardBg;
  final Color hairline;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusDotColor =
        contact.isSyncedAppUser ? AppColors.paboGreen : AppColors.apricot;

    return PressScale(
      enabled: enabled,
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: avatarBg,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      contact.initials,
                      style: AppTheme.textStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: avatarFg,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: statusDotColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: cardBg,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 9),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    'Tap · +${Money.format(selectedPaisa)}',
                    style: AppTheme.textStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppColors.tabularFigures,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _WalletQuickSelector extends StatelessWidget {
  const _WalletQuickSelector({
    required this.cashLabel,
    required this.bkashLabel,
    required this.selectedWalletId,
    required this.cashId,
    required this.bkashId,
    required this.extraWallets,
    required this.selectedExtraWallet,
    required this.onSelectWallet,
  });

  final String cashLabel;
  final String bkashLabel;
  final String selectedWalletId;
  final String cashId;
  final String bkashId;
  final List<Wallet> extraWallets;
  final Wallet? selectedExtraWallet;
  final ValueChanged<String> onSelectWallet;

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
              selected: selectedWalletId == cashId,
              onTap: () => onSelectWallet(cashId),
            ),
          ),
          const SizedBox(width: 2),
          Flexible(
            child: _TogglePill(
              label: bkashLabel,
              selected: selectedWalletId == bkashId,
              onTap: () => onSelectWallet(bkashId),
            ),
          ),
          if (extraWallets.isNotEmpty) ...[
            const SizedBox(width: 2),
            PopupMenuButton<String>(
              tooltip: 'More wallets',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onSelected: onSelectWallet,
              itemBuilder: (context) => [
                for (final w in extraWallets)
                  PopupMenuItem<String>(
                    value: w.id,
                    child: Row(
                      children: [
                        Icon(w.type.icon, size: 16, color: w.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${w.name} (${Money.format(w.balancePaisa)})',
                            style: const TextStyle(
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                        if (w.id == selectedWalletId)
                          const Icon(Icons.check_rounded, size: 16),
                      ],
                    ),
                  ),
              ],
              child: AnimatedContainer(
                duration: AppMotion.durationFor(context, AppMotion.snappy),
                curve: AppMotion.decelerate,
                padding: EdgeInsets.symmetric(
                  horizontal: selectedExtraWallet != null ? 8 : 5,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selectedExtraWallet != null
                      ? (brightness == Brightness.dark
                          ? AppColors.indigoStart
                          : AppColors.obsidian)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selectedExtraWallet != null) ...[
                      Text(
                        selectedExtraWallet!.name,
                        style: AppTheme.textStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 2),
                    ],
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: selectedExtraWallet != null
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ],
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
        duration: AppMotion.durationFor(context, AppMotion.snappy),
        curve: AppMotion.decelerate,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppColors.indigoStart : AppColors.obsidian)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.textStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? Colors.white
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
