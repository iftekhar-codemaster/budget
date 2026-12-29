import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/wallet.dart';

/// Smart Cash-Out & Wallet-to-Wallet Transfer Bottom Sheet (`R1`/`R4` styled).
///
/// Supports transferring between ANY two distinct wallets, auto-suggests
/// bKash (`1.85%`) and Nagad (`1.25%`) Cash-Out fees when moving to `Hand Cash`,
/// supports a `৳0` fee toggle or custom fee edit, and previews exact balance &
/// budget impact before confirming.
class WalletTransferSheet extends ConsumerStatefulWidget {
  const WalletTransferSheet({
    super.key,
    this.initialFromWalletId,
    this.initialToWalletId,
  });

  final String? initialFromWalletId;
  final String? initialToWalletId;

  static Future<void> show(
    BuildContext context, {
    String? initialFromWalletId,
    String? initialToWalletId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => WalletTransferSheet(
        initialFromWalletId: initialFromWalletId,
        initialToWalletId: initialToWalletId,
      ),
    );
  }

  @override
  ConsumerState<WalletTransferSheet> createState() =>
      _WalletTransferSheetState();
}

class _WalletTransferSheetState extends ConsumerState<WalletTransferSheet> {
  final _amountCtrl = TextEditingController(text: '1000');
  final _feeCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();

  String? _fromWalletId;
  String? _toWalletId;
  bool _zeroFee = false;
  bool _feeManuallyEdited = false;
  bool _initialized = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double _suggestedRate(Wallet? from, Wallet? to) {
    if (from == null || to == null) return 0;
    if (to.type != WalletType.handCash) return 0;
    return switch (from.type) {
      WalletType.bkash => QuickPresets.suggestedBkashCashOutRate,
      WalletType.nagad => QuickPresets.suggestedNagadCashOutRate,
      _ => 0,
    };
  }

  int _suggestedFeePaisa(int amountPaisa, Wallet? from, Wallet? to) {
    final rate = _suggestedRate(from, to);
    if (rate <= 0 || amountPaisa <= 0) return 0;
    return (amountPaisa * rate).round();
  }

  String _formatFeeInput(int feePaisa) {
    if (feePaisa <= 0) return '0';
    if (feePaisa % Money.paisaPerTaka == 0) {
      return (feePaisa ~/ Money.paisaPerTaka).toString();
    }
    return Money.toDecimalTaka(feePaisa).toStringAsFixed(2);
  }

  void _syncSuggestedFee(List<Wallet> wallets) {
    if (_zeroFee) {
      _feeCtrl.text = '0';
      return;
    }
    if (_feeManuallyEdited) return;
    final from = _findWallet(wallets, _fromWalletId);
    final to = _findWallet(wallets, _toWalletId);
    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    final suggested = _suggestedFeePaisa(amountPaisa, from, to);
    _feeCtrl.text = _formatFeeInput(suggested);
  }

  Wallet? _findWallet(List<Wallet> wallets, String? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  void _ensureSelections(List<Wallet> wallets) {
    if (wallets.isEmpty) return;

    if (!_initialized) {
      _initialized = true;
      final preferredFrom = widget.initialFromWalletId;
      if (preferredFrom != null &&
          wallets.any((w) => w.id == preferredFrom)) {
        _fromWalletId = preferredFrom;
      } else if (wallets.any((w) => w.type == WalletType.bkash)) {
        _fromWalletId =
            wallets.firstWhere((w) => w.type == WalletType.bkash).id;
      } else {
        _fromWalletId = wallets.first.id;
      }

      final preferredTo = widget.initialToWalletId;
      if (preferredTo != null &&
          preferredTo != _fromWalletId &&
          wallets.any((w) => w.id == preferredTo)) {
        _toWalletId = preferredTo;
      } else {
        final cash = wallets
            .where((w) => w.id != _fromWalletId && w.type == WalletType.handCash)
            .firstOrNull;
        final fallback =
            wallets.where((w) => w.id != _fromWalletId).firstOrNull;
        _toWalletId = cash?.id ?? fallback?.id;
      }

      _syncSuggestedFee(wallets);
      return;
    }

    if (_fromWalletId == null || !wallets.any((w) => w.id == _fromWalletId)) {
      _fromWalletId = wallets.first.id;
    }
    if (_toWalletId == null ||
        _toWalletId == _fromWalletId ||
        !wallets.any((w) => w.id == _toWalletId)) {
      _toWalletId = wallets.where((w) => w.id != _fromWalletId).firstOrNull?.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);

    final allWallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final wallets = allWallets.where((w) => !w.isArchived).toList();
    _ensureSelections(wallets);

    final fromWallet = _findWallet(wallets, _fromWalletId);
    final toWallet = _findWallet(wallets, _toWalletId);
    final destinationOptions =
        wallets.where((w) => w.id != _fromWalletId).toList();

    final amountPaisa = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    final rawFee = _feeCtrl.text.trim();
    final parsedFee = _zeroFee
        ? 0
        : (rawFee.isEmpty ? 0 : Money.tryParseInputToPaisa(rawFee));
    final hasInvalidFee = !_zeroFee && rawFee.isNotEmpty && parsedFee == null;
    final feePaisa = parsedFee ?? 0;
    final suggestedRate = _suggestedRate(fromWallet, toWallet);

    final canSubmit = !_isSubmitting &&
        wallets.length >= 2 &&
        fromWallet != null &&
        toWallet != null &&
        fromWallet.id != toWallet.id &&
        amountPaisa > 0 &&
        !hasInvalidFee &&
        feePaisa >= 0;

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainerFor(brightness),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.currency_exchange_rounded,
                    size: 18,
                    color: AppColors.onPrimaryContainerFor(brightness),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cash-Out & Wallet Transfer',
                        style: AppTheme.textStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (suggestedRate > 0) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.secondaryContainerDark
                                : AppColors.apricotSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${(suggestedRate * 100).toStringAsFixed(2)}% fee tracked',
                            style: AppTheme.textStyle(
                              fontSize: 11,
                              color: isDark
                                  ? AppColors.apricot
                                  : AppColors.apricotInk,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (wallets.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Create at least two active wallets to transfer money between them.',
                  style: AppTheme.textStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final fromField = DropdownButtonFormField<String>(
                    key: ValueKey('from_$_fromWalletId'),
                    initialValue: _fromWalletId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'From Wallet',
                    ),
                    items: [
                      for (final w in wallets)
                        DropdownMenuItem(
                          value: w.id,
                          child: Text(
                            '${w.name} (${Money.format(w.balancePaisa)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      if (val == null || val == _fromWalletId) return;
                      setState(() {
                        final previousFrom = _fromWalletId;
                        _fromWalletId = val;
                        if (_toWalletId == val) {
                          _toWalletId = (previousFrom != null &&
                                  previousFrom != val)
                              ? previousFrom
                              : wallets
                                  .where((w) => w.id != val)
                                  .firstOrNull
                                  ?.id;
                        }
                        _feeManuallyEdited = false;
                        _syncSuggestedFee(wallets);
                      });
                    },
                  );

                  final toField = DropdownButtonFormField<String>(
                    key: ValueKey('to_$_toWalletId'),
                    initialValue: _toWalletId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'To Wallet',
                    ),
                    items: [
                      for (final w in destinationOptions)
                        DropdownMenuItem(
                          value: w.id,
                          child: Text(
                            '${w.name} (${Money.format(w.balancePaisa)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      if (val == null || val == _fromWalletId) return;
                      setState(() {
                        _toWalletId = val;
                        _feeManuallyEdited = false;
                        _syncSuggestedFee(wallets);
                      });
                    },
                  );

                  if (constraints.maxWidth >= 460) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: fromField),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 16,
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: AppColors.accentFor(brightness),
                          ),
                        ),
                        Expanded(child: toField),
                      ],
                    );
                  }

                  return Column(
                    children: [
                      fromField,
                      const SizedBox(height: 12),
                      toField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: AppTheme.textStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: AppColors.tabularFigures,
                ),
                decoration: const InputDecoration(
                  labelText: 'Transfer / Cash-Out Amount (৳)',
                  prefixText: '৳ ',
                ),
                onChanged: (_) {
                  setState(() {
                    _syncSuggestedFee(wallets);
                  });
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _feeCtrl,
                enabled: !_zeroFee,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: AppTheme.textStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: AppColors.tabularFigures,
                ),
                decoration: InputDecoration(
                  labelText: 'Cash-Out / Transfer Fee (৳)',
                  prefixText: '৳ ',
                  errorText:
                      hasInvalidFee ? 'Enter a valid non-negative fee' : null,
                  helperText: suggestedRate > 0 && !_zeroFee
                      ? 'Suggested rate: ${(suggestedRate * 100).toStringAsFixed(2)}% (editable)'
                      : 'Fee is logged in Monthly Budget',
                ),
                onChanged: (_) {
                  setState(() {
                    _feeManuallyEdited = true;
                  });
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilterChip(
                    showCheckmark: false,
                    selected: _zeroFee,
                    label: const Text('৳0 Fee (Free / Send Money)'),
                    onSelected: (selected) {
                      setState(() {
                        _zeroFee = selected;
                        if (_zeroFee) {
                          _feeCtrl.text = '0';
                        } else {
                          _feeManuallyEdited = false;
                          _syncSuggestedFee(wallets);
                        }
                      });
                    },
                  ),
                  if (suggestedRate > 0 && (_zeroFee || _feeManuallyEdited))
                    ActionChip(
                      label: Text(
                        'Use ${(suggestedRate * 100).toStringAsFixed(2)}% Fee',
                      ),
                      onPressed: () {
                        setState(() {
                          _zeroFee = false;
                          _feeManuallyEdited = false;
                          _syncSuggestedFee(wallets);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: fromWallet != null && toWallet != null
                      ? '${fromWallet.name} -> ${toWallet.name}'
                      : 'Cash-Out / Transfer',
                ),
              ),
              const SizedBox(height: 16),
              if (fromWallet != null && toWallet != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerFor(brightness),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.hairlineFor(brightness),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Live Impact Summary',
                              style: AppTheme.textStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkCard
                                  : AppColors.lightSurface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.hairlineFor(brightness),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: fromWallet.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 12,
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: toWallet.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Deduct from ${fromWallet.name}: ${Money.format(amountPaisa + feePaisa)}',
                        style: AppTheme.textStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppColors.tabularFigures,
                          color: deboColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Add to ${toWallet.name}: +${Money.format(amountPaisa)}',
                        style: AppTheme.textStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppColors.tabularFigures,
                          color: paboColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Logged in Budget (Fees): ${Money.format(feePaisa)}',
                        style: AppTheme.textStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppColors.tabularFigures,
                          color: feePaisa > 0
                              ? warningColor
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.indigoStart
                      : AppColors.obsidian,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: canSubmit
                    ? () => _submit(
                          wallets: wallets,
                          fromWallet: fromWallet,
                          toWallet: toWallet,
                          amountPaisa: amountPaisa,
                          feePaisa: feePaisa,
                        )
                    : null,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  amountPaisa > 0
                      ? 'Confirm Transfer (${Money.format(amountPaisa)})'
                      : 'Enter Valid Amount',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _submit({
    required List<Wallet> wallets,
    required Wallet fromWallet,
    required Wallet toWallet,
    required int amountPaisa,
    required int feePaisa,
  }) async {
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final uid = ref.read(activeUidProvider);
      final noteText = _noteCtrl.text.trim();
      final effectiveNote = noteText.isNotEmpty
          ? noteText
          : (feePaisa > 0 && toWallet.type == WalletType.handCash
              ? '${fromWallet.name} Cash-Out'
              : '${fromWallet.name} -> ${toWallet.name}');

      await ref.read(walletRepositoryProvider).transferBetweenWallets(
            uid: uid,
            fromWalletId: fromWallet.id,
            toWalletId: toWallet.id,
            transferAmountPaisa: amountPaisa,
            feePaisa: feePaisa,
            note: effectiveNote,
          );
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message:
              'Transferred ${Money.format(amountPaisa)} (${fromWallet.name} -> ${toWallet.name})',
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        final msg = switch (e) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') =>
            message.trim(),
          _ => 'Transfer failed. Please try again.',
        };
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}
