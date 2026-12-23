import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/money.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/wallet.dart';

/// Smart Cash-Out & Wallet-to-Wallet Transfer Bottom Sheet.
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
      isScrollControlled: true,
      useSafeArea: true,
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
    final isDark = theme.brightness == Brightness.dark;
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
              children: [
                    const Icon(
                      Icons.currency_exchange_rounded,
                      color: AppColors.accentTeal,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Cash-Out & Wallet Transfer',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (suggestedRate > 0) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningAmber.withAlpha(
                            isDark ? 36 : 28,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${(suggestedRate * 100).toStringAsFixed(2)}% fee tracked',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.warningAmber,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (wallets.length < 2)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Create at least two active wallets to transfer money between them.',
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
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 16,
                              ),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                color: AppColors.accentTeal,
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
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _feeCtrl,
                          enabled: !_zeroFee,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Cash-Out / Transfer Fee (৳)',
                            prefixText: '৳ ',
                            errorText: hasInvalidFee
                                ? 'Enter a valid non-negative fee'
                                : null,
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
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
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
                        color: theme.colorScheme.surfaceContainerHighest
                            .withAlpha(isDark ? 95 : 130),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant.withAlpha(
                            isDark ? 60 : 115,
                          ),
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
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: theme.colorScheme.outlineVariant
                                        .withAlpha(110),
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
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: AppColors.deboCoral,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add to ${toWallet.name}: +${Money.format(amountPaisa)}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: AppColors.paboGreen,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Logged in Budget (Fees): ${Money.format(feePaisa)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: feePaisa > 0
                                  ? AppColors.warningAmber
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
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
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}
