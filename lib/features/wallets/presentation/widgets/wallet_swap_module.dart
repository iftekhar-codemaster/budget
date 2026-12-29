import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/quick_presets.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/animated_primitives.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/enums/ledger_enums.dart';
import '../../../../domain/models/wallet.dart';

/// Connected Notched Cash-Out & Instant Swap Module (`R4`).
///
/// Renders directly on [WalletsScreen] with:
/// - Source `#FFFFFF` `24px` card (`From`, selector, balance, amount input, `MAX` pill)
/// - Center `#141519` circular swap button overlapping the notched join
/// - Destination `#FFFFFF` `24px` card (`To`, selector, `+৳...` preview, projected balance)
/// - Live Cash-Out fee (`1.85%` bKash -> Hand Cash, `1.25%` Nagad -> Hand Cash),
///   editable fee input, and `Track fee in budget` vs `৳0 Fee` toggle
/// - Slide / tap-to-confirm obsidian pill with overdraft & double-submit guards
class WalletSwapModule extends ConsumerStatefulWidget {
  const WalletSwapModule({super.key});

  @override
  ConsumerState<WalletSwapModule> createState() => _WalletSwapModuleState();
}

class _WalletSwapModuleState extends ConsumerState<WalletSwapModule> {
  final TextEditingController _amountCtrl = TextEditingController(text: '1000');
  final TextEditingController _feeCtrl = TextEditingController(text: '0');

  String? _fromWalletId;
  String? _toWalletId;
  bool _zeroFee = false;
  bool _feeManuallyEdited = false;
  bool _initialized = false;
  bool _isSubmitting = false;
  bool _showValidationErrors = true;
  double _swapTurns = 0.0;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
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

  String _formatPaisaForInput(int paisa) {
    if (paisa <= 0) return '0';
    if (paisa % Money.paisaPerTaka == 0) {
      return (paisa ~/ Money.paisaPerTaka).toString();
    }
    return Money.toDecimalTaka(paisa).toStringAsFixed(2);
  }

  int _computeMaxPrincipalPaisa({
    required int balancePaisa,
    required double suggestedRate,
    required bool zeroFee,
  }) {
    if (balancePaisa <= 0) return 0;
    if (zeroFee || suggestedRate <= 0) return balancePaisa;
    final basisPoints = (suggestedRate * 10000).round();
    var principal = (balancePaisa * 10000) ~/ (10000 + basisPoints);
    while (principal > 0 &&
        principal + (principal * suggestedRate).round() > balancePaisa) {
      principal--;
    }
    return principal;
  }

  Wallet? _findWallet(List<Wallet> wallets, String? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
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
    _feeCtrl.text = _formatPaisaForInput(suggested);
  }

  void _ensureSelections(List<Wallet> wallets) {
    if (wallets.isEmpty) return;
    if (!_initialized) {
      _initialized = true;
      final bkash = wallets
          .where((w) => w.type == WalletType.bkash)
          .firstOrNull;
      _fromWalletId = bkash?.id ?? wallets.first.id;
      final cash = wallets
          .where((w) => w.id != _fromWalletId && w.type == WalletType.handCash)
          .firstOrNull;
      final fallback = wallets
          .where((w) => w.id != _fromWalletId)
          .firstOrNull;
      _toWalletId = cash?.id ?? fallback?.id;
      final fromWallet = _findWallet(wallets, _fromWalletId);
      if (fromWallet != null && fromWallet.balancePaisa <= 0) {
        _showValidationErrors = false;
        _amountCtrl.text = '';
        _feeCtrl.text = '0';
      } else {
        _syncSuggestedFee(wallets);
      }
      return;
    }

    if (_fromWalletId == null || !wallets.any((w) => w.id == _fromWalletId)) {
      _fromWalletId = wallets.first.id;
      _feeManuallyEdited = false;
    }
    if (_toWalletId == null ||
        _toWalletId == _fromWalletId ||
        !wallets.any((w) => w.id == _toWalletId)) {
      _toWalletId = wallets.where((w) => w.id != _fromWalletId).firstOrNull?.id;
      _feeManuallyEdited = false;
    }
  }

  void _swapDirection(List<Wallet> wallets) {
    if (_fromWalletId == null || _toWalletId == null || _isSubmitting) return;
    setState(() {
      final oldFrom = _fromWalletId;
      _fromWalletId = _toWalletId;
      _toWalletId = oldFrom;
      _swapTurns += 0.5;
      _feeManuallyEdited = false;
      _showValidationErrors = true;
      _syncSuggestedFee(wallets);
    });
  }

  void _applyMaxAmount(List<Wallet> wallets, Wallet fromWallet, Wallet? toWallet) {
    if (_isSubmitting) return;
    final rate = _suggestedRate(fromWallet, toWallet);
    final maxPrincipal = _computeMaxPrincipalPaisa(
      balancePaisa: fromWallet.balancePaisa,
      suggestedRate: rate,
      zeroFee: _zeroFee,
    );
    setState(() {
      _showValidationErrors = true;
      _feeManuallyEdited = false;
      _amountCtrl.text = _formatPaisaForInput(maxPrincipal);
      _syncSuggestedFee(wallets);
    });
  }

  Future<void> _pickWallet({
    required BuildContext context,
    required String title,
    required List<Wallet> options,
    required String? selectedId,
    required String keyPrefix,
    required ValueChanged<String> onSelected,
  }) async {
    if (_isSubmitting || options.isEmpty) return;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: AppTheme.textStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            for (final w in options)
              ListTile(
                key: ValueKey<String>('${keyPrefix}_${w.id}'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                selected: w.id == selectedId,
                selectedTileColor: AppColors.primaryContainerFor(brightness),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: w.color.withAlpha(28),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(w.type.icon, color: w.color, size: 19),
                ),
                title: Text(
                  w.name,
                  style: AppTheme.textStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                trailing: Text(
                  Money.format(w.balancePaisa),
                  style: AppTheme.textStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onSelected(w.id);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final cardSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final hairline = AppColors.hairlineFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);

    final allWallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final wallets = allWallets.where((w) => !w.isArchived).toList();
    _ensureSelections(wallets);

    if (wallets.length < 2) {
      return Container(
        key: const ValueKey<String>('wallet_swap_module'),
        decoration: BoxDecoration(
          color: cardSurface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: hairline),
          boxShadow: isDark ? null : AppColors.lightCardShadow,
        ),
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: surfaceContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.swap_vert_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cash-Out & Instant Swap',
                    style: AppTheme.textStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Add at least two active wallets to cash out or swap between them.',
                    style: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final fromWallet = _findWallet(wallets, _fromWalletId)!;
    final toWallet = _findWallet(wallets, _toWalletId)!;
    final destinationOptions =
        wallets.where((w) => w.id != fromWallet.id).toList();

    final rawAmount = _amountCtrl.text.trim();
    final parsedAmount =
        rawAmount.isEmpty ? null : Money.tryParseInputToPaisa(rawAmount);
    final amountPaisa = parsedAmount ?? 0;

    final rawFee = _feeCtrl.text.trim();
    final parsedFee = _zeroFee
        ? 0
        : (rawFee.isEmpty ? 0 : Money.tryParseInputToPaisa(rawFee));
    final hasInvalidFee = !_zeroFee && rawFee.isNotEmpty && parsedFee == null;
    final feePaisa = parsedFee ?? 0;
    final totalDeductPaisa = amountPaisa + feePaisa;
    final suggestedRate = _suggestedRate(fromWallet, toWallet);

    final bool hasZeroOrInvalidAmount =
        parsedAmount == null || parsedAmount <= 0;
    final bool isOverdraft =
        !hasZeroOrInvalidAmount &&
        !hasInvalidFee &&
        totalDeductPaisa > fromWallet.balancePaisa;

    String? inlineError;
    if (_showValidationErrors) {
      if (hasZeroOrInvalidAmount) {
        inlineError = 'Enter an amount greater than ৳0';
      } else if (hasInvalidFee) {
        inlineError = 'Enter a valid non-negative fee';
      } else if (isOverdraft) {
        inlineError =
            'Exceeds ${fromWallet.name} balance (${Money.format(fromWallet.balancePaisa)})';
      }
    }

    final bool canSubmit =
        !_isSubmitting &&
        !hasZeroOrInvalidAmount &&
        !hasInvalidFee &&
        !isOverdraft &&
        fromWallet.id != toWallet.id;

    final projectedFromPaisa = fromWallet.balancePaisa - totalDeductPaisa;
    final projectedToPaisa = toWallet.balancePaisa + amountPaisa;

    return Container(
      key: const ValueKey<String>('wallet_swap_module'),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurfaceContainer,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: hairline),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.obsidian,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.currency_exchange_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Cash-Out & Instant Swap',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              SingleChildFade(
                duration: AppMotion.snappy,
                child: (suggestedRate > 0 && !_zeroFee)
                    ? Container(
                        key: ValueKey<String>(
                          'cashout_badge_${suggestedRate.toStringAsFixed(4)}',
                        ),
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
                          '${(suggestedRate * 100).toStringAsFixed(2)}% Cash-Out',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.textStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.apricot
                                : AppColors.apricotInk,
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('cashout_badge_empty'),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Connected Source & Destination Cards + Overlapping Obsidian Swap Button
          Stack(
            alignment: Alignment.center,
            children: [
              Column(
                children: [
                  // Source Card
                  Container(
                    decoration: BoxDecoration(
                      color: cardSurface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: hairline),
                      boxShadow: isDark ? null : AppColors.lightCardShadow,
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'From',
                                  style: AppTheme.textStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: _WalletSelectorPill(
                                    key: const ValueKey<String>(
                                      'swap_from_selector',
                                    ),
                                    wallet: fromWallet,
                                    onTap: () => _pickWallet(
                                      context: context,
                                      title: 'Select Source Wallet',
                                      options: wallets,
                                      selectedId: fromWallet.id,
                                      keyPrefix: 'swap_from_option',
                                      onSelected: (val) {
                                        if (val == _fromWalletId) return;
                                        setState(() {
                                          final prevFrom = _fromWalletId;
                                          _fromWalletId = val;
                                          if (_toWalletId == val) {
                                            _toWalletId =
                                                (prevFrom != null &&
                                                    prevFrom != val)
                                                ? prevFrom
                                                : wallets
                                                      .where((w) => w.id != val)
                                                      .firstOrNull
                                                      ?.id;
                                          }
                                          _feeManuallyEdited = false;
                                          _showValidationErrors = true;
                                          _syncSuggestedFee(wallets);
                                        });
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Bal: ${Money.format(fromWallet.balancePaisa)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.textStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurfaceVariant,
                                fontFeatures: AppColors.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey<String>('swap_amount_field'),
                                controller: _amountCtrl,
                                enabled: !_isSubmitting,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                style: AppTheme.textStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.onSurface,
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  prefixText: '৳ ',
                                  hintText: '0',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  fillColor: isDark
                                      ? AppColors.darkSurfaceContainer
                                      : AppColors.lightCanvas,
                                ),
                                onChanged: (_) {
                                  setState(() {
                                    _showValidationErrors = true;
                                    _syncSuggestedFee(wallets);
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Material(
                              color: isDark
                                  ? AppColors.indigoStart
                                  : AppColors.obsidian,
                              borderRadius: BorderRadius.circular(999),
                              child: InkWell(
                                key: const ValueKey<String>('swap_max_btn'),
                                onTap: _isSubmitting
                                    ? null
                                    : () => _applyMaxAmount(
                                        wallets,
                                        fromWallet,
                                        toWallet,
                                      ),
                                borderRadius: BorderRadius.circular(999),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Text(
                                    'MAX',
                                    style: AppTheme.textStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Destination Card
                  Container(
                    decoration: BoxDecoration(
                      color: cardSurface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: hairline),
                      boxShadow: isDark ? null : AppColors.lightCardShadow,
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'To',
                                  style: AppTheme.textStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: _WalletSelectorPill(
                                    key: const ValueKey<String>(
                                      'swap_to_selector',
                                    ),
                                    wallet: toWallet,
                                    onTap: () => _pickWallet(
                                      context: context,
                                      title: 'Select Destination Wallet',
                                      options: destinationOptions,
                                      selectedId: toWallet.id,
                                      keyPrefix: 'swap_to_option',
                                      onSelected: (val) {
                                        if (val == _toWalletId ||
                                            val == _fromWalletId) {
                                          return;
                                        }
                                        setState(() {
                                          _toWalletId = val;
                                          _feeManuallyEdited = false;
                                          _syncSuggestedFee(wallets);
                                        });
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            AnimatedPaisaText(
                              paisa: projectedToPaisa,
                              prefix: 'New: ',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.textStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: paboColor,
                                fontFeatures: AppColors.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 46,
                          child: Row(
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedPaisaText(
                                    paisa: amountPaisa > 0 ? amountPaisa : 0,
                                    prefix: '+',
                                    style: AppTheme.textStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: amountPaisa > 0
                                          ? paboColor
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: AppColors.tabularFigures,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: AnimatedPaisaText(
                                  paisa: projectedFromPaisa,
                                  prefix: '${fromWallet.name} after: ',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.textStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: projectedFromPaisa < 0
                                        ? deboColor
                                        : theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: AppColors.tabularFigures,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Center Overlapping Notched Circular Swap Button
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.obsidian,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkSurface
                        : AppColors.lightSurfaceContainer,
                    width: 4,
                  ),
                  boxShadow: AppColors.floatingPillShadow,
                ),
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    key: const ValueKey<String>('swap_toggle_btn'),
                    onTap: _isSubmitting ? null : () => _swapDirection(wallets),
                    customBorder: const CircleBorder(),
                    child: Tooltip(
                      message: 'Swap Source & Destination',
                      child: AnimatedRotation(
                        turns: _swapTurns,
                        duration: AppMotion.durationFor(
                          context,
                          const Duration(milliseconds: 260),
                        ),
                        curve: AppMotion.decelerate,
                        child: const Icon(
                          Icons.swap_vert_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          SmoothSizeSwitcher(
            child: inlineError == null
                ? const SizedBox.shrink(
                    key: ValueKey<String>('swap_no_error'),
                  )
                : Padding(
                    key: ValueKey<String>('swap_error_$inlineError'),
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.coralNegative.withAlpha(32)
                            : AppColors.coralSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.coralNegative.withAlpha(90),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 16,
                            color: AppColors.coralNegative,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              inlineError,
                              style: AppTheme.textStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: deboColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),

          const SizedBox(height: 12),

          // Fee Row + Fee-Split / ৳0 Fee Toggle
          Container(
            decoration: BoxDecoration(
              color: cardSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: hairline),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        key: const ValueKey<String>('swap_fee_field'),
                        controller: _feeCtrl,
                        enabled: !_zeroFee && !_isSubmitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTheme.textStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Cash-Out / Transfer Fee (৳)',
                          prefixText: '৳ ',
                          fillColor: isDark
                              ? AppColors.darkSurfaceContainer
                              : AppColors.lightCanvas,
                        ),
                        onChanged: (_) {
                          setState(() {
                            _showValidationErrors = true;
                            _feeManuallyEdited = true;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Total Deducted',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.textStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: AnimatedPaisaText(
                              paisa: totalDeductPaisa,
                              maxLines: 1,
                              style: AppTheme.textStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: isOverdraft
                                    ? deboColor
                                    : theme.colorScheme.onSurface,
                                fontFeatures: AppColors.tabularFigures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const ValueKey<String>('swap_track_fee_btn'),
                      showCheckmark: false,
                      selected: !_zeroFee,
                      label: const Text('Track fee in budget'),
                      onSelected: _isSubmitting
                          ? null
                          : (_) {
                              setState(() {
                                _zeroFee = false;
                                _feeManuallyEdited = false;
                                _syncSuggestedFee(wallets);
                              });
                            },
                    ),
                    ChoiceChip(
                      key: const ValueKey<String>('swap_zero_fee_btn'),
                      showCheckmark: false,
                      selected: _zeroFee,
                      label: const Text('৳0 Fee'),
                      onSelected: _isSubmitting
                          ? null
                          : (_) {
                              setState(() {
                                _zeroFee = true;
                                _feeCtrl.text = '0';
                              });
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _zeroFee || feePaisa == 0
                      ? 'Wallet transfer only • ৳0 logged in Monthly Budget'
                      : 'Principal (${Money.format(amountPaisa)}) stays non-budget • Fee (${Money.format(feePaisa)}) counts in Monthly Budget',
                  style: AppTheme.textStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: feePaisa > 0 && !_zeroFee
                        ? warningColor
                        : theme.colorScheme.onSurfaceVariant,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Slide / Tap-to-Confirm Obsidian Pill
          _SlideOrTapConfirmPill(
            key: const ValueKey<String>('swap_confirm_pill'),
            enabled: canSubmit,
            isSubmitting: _isSubmitting,
            label: _isSubmitting
                ? 'Processing Transfer...'
                : (canSubmit
                      ? 'Slide or Tap to Confirm · ${Money.format(amountPaisa)}'
                      : (isOverdraft
                            ? 'Insufficient ${fromWallet.name} Balance'
                            : 'Enter Valid Amount')),
            onConfirm: () {
              if (!canSubmit) {
                setState(() => _showValidationErrors = true);
                return;
              }
              _submit(
                wallets: wallets,
                fromWallet: fromWallet,
                toWallet: toWallet,
                amountPaisa: amountPaisa,
                feePaisa: feePaisa,
              );
            },
          ),
        ],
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
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final uid = ref.read(activeUidProvider);
      final effectiveNote = feePaisa > 0 && toWallet.type == WalletType.handCash
          ? '${fromWallet.name} Cash-Out'
          : '${fromWallet.name} -> ${toWallet.name}';

      await ref.read(walletRepositoryProvider).transferBetweenWallets(
        uid: uid,
        fromWalletId: fromWallet.id,
        toWalletId: toWallet.id,
        transferAmountPaisa: amountPaisa,
        feePaisa: feePaisa,
        note: effectiveNote,
      );

      if (mounted) {
        AppToast.show(
          context,
          message:
              'Transferred ${Money.format(amountPaisa)} (${fromWallet.name} -> ${toWallet.name})',
        );
        setState(() {
          _feeManuallyEdited = false;
          _showValidationErrors = false;
          _amountCtrl.clear();
          _feeCtrl.text = '0';
        });
      }
    } catch (e) {
      if (mounted) {
        final msg = switch (e) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') =>
            message.trim(),
          _ => 'Transfer failed. Please try again.',
        };
        AppToast.show(
          context,
          message: msg,
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }
}

class _WalletSelectorPill extends StatelessWidget {
  const _WalletSelectorPill({
    super.key,
    required this.wallet,
    required this.onTap,
  });

  final Wallet wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: isDark
          ? AppColors.darkSurfaceContainer
          : AppColors.lightCanvas,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: AppColors.hairlineFor(theme.brightness),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppMotion.durationFor(context, AppMotion.snappy),
                curve: AppMotion.decelerate,
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: wallet.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: SingleChildFade(
                  duration: AppMotion.snappy,
                  child: Text(
                    wallet.name,
                    key: ValueKey<String>(wallet.id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideOrTapConfirmPill extends StatefulWidget {
  const _SlideOrTapConfirmPill({
    super.key,
    required this.enabled,
    required this.isSubmitting,
    required this.label,
    required this.onConfirm,
  });

  final bool enabled;
  final bool isSubmitting;
  final String label;
  final VoidCallback onConfirm;

  @override
  State<_SlideOrTapConfirmPill> createState() => _SlideOrTapConfirmPillState();
}

class _SlideOrTapConfirmPillState extends State<_SlideOrTapConfirmPill> {
  double _dragOffsetPx = 0;
  bool _isDragging = false;

  @override
  void didUpdateWidget(covariant _SlideOrTapConfirmPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || (!widget.isSubmitting && oldWidget.isSubmitting)) {
      _dragOffsetPx = 0;
      _isDragging = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = widget.enabled
        ? (isDark ? AppColors.indigoStart : AppColors.obsidian)
        : (isDark
              ? AppColors.darkSurfaceContainerHigh
              : AppColors.lightMutedForeground.withAlpha(90));

    return LayoutBuilder(
      builder: (context, constraints) {
        const pillHeight = 54.0;
        const thumbSize = 44.0;
        const pad = 5.0;
        final maxTravel = (constraints.maxWidth - thumbSize - pad * 2)
            .clamp(1.0, double.infinity);
        final clampedOffset = _dragOffsetPx.clamp(0.0, maxTravel);
        final thumbLeft = pad + clampedOffset;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onConfirm,
          onHorizontalDragUpdate: (details) {
            if (!widget.enabled || widget.isSubmitting) return;
            setState(() {
              _isDragging = true;
              _dragOffsetPx = (_dragOffsetPx + details.delta.dx)
                  .clamp(0.0, maxTravel);
            });
          },
          onHorizontalDragEnd: (details) {
            if (!widget.enabled || widget.isSubmitting) {
              setState(() {
                _isDragging = false;
                _dragOffsetPx = 0;
              });
              widget.onConfirm();
              return;
            }
            final currentOffset = _dragOffsetPx.clamp(0.0, maxTravel);
            final progress = currentOffset / maxTravel;
            final velocity = details.primaryVelocity ?? 0;
            final confirmed = progress >= 0.55 ||
                currentOffset >= 150 ||
                (velocity > 450 && progress >= 0.25);
            if (confirmed) {
              setState(() {
                _isDragging = false;
                _dragOffsetPx = maxTravel;
              });
              widget.onConfirm();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !widget.isSubmitting && _dragOffsetPx != 0) {
                  setState(() {
                    _isDragging = false;
                    _dragOffsetPx = 0;
                  });
                }
              });
            } else {
              setState(() {
                _isDragging = false;
                _dragOffsetPx = 0;
              });
            }
          },
          onHorizontalDragCancel: () {
            if (mounted) {
              setState(() {
                _isDragging = false;
                _dragOffsetPx = 0;
              });
            }
          },
          child: AnimatedContainer(
            duration: AppMotion.durationFor(context, AppMotion.snappy),
            curve: AppMotion.decelerate,
            height: pillHeight,
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTheme.textStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      fontFeatures: AppColors.tabularFigures,
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: _isDragging
                      ? Duration.zero
                      : AppMotion.durationFor(
                          context,
                          const Duration(milliseconds: 200),
                        ),
                  curve: AppMotion.decelerate,
                  left: thumbLeft,
                  top: pad,
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      color: widget.enabled
                          ? AppColors.lightSurface
                          : Colors.white.withAlpha(180),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: widget.isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.obsidian,
                            ),
                          )
                        : Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: widget.enabled
                                ? AppColors.obsidian
                                : AppColors.lightInkSecondary,
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
