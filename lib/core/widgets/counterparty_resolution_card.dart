import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/models/wallet.dart';
import '../constants/default_categories.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import 'app_toast.dart';

/// Interactive 1-tap resolution card shown when a synced roommate logs a
/// `/shared_loans` entry and the viewer (`currentUid`) has not yet chosen
/// how that entry affects their personal wallets or monthly budget.
class CounterpartyResolutionCard extends ConsumerStatefulWidget {
  const CounterpartyResolutionCard({
    super.key,
    required this.entry,
    required this.currentUid,
    this.contact,
    this.clearFloatingNav = true,
  });

  final LoanEntry entry;
  final String currentUid;
  final ContactPerson? contact;
  final bool clearFloatingNav;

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
    required String feedbackMessage,
  }) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(loanRepositoryProvider).resolveCounterpartyImpact(
            currentUid: widget.currentUid,
            entry: widget.entry,
            resolution: resolution,
            targetWalletId: targetWalletId,
            expenseCategoryId: expenseCategoryId,
          );
      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: feedbackMessage,
          clearFloatingNav: widget.clearFloatingNav,
        );
      }
    } catch (e) {
      if (messenger != null) {
        final msg = switch (e) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') &&
                  !message.toLowerCase().contains('postgres') =>
            message.trim(),
          _ => 'Could not update resolution. Please try again.',
        };
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          isError: true,
          clearFloatingNav: widget.clearFloatingNav,
        );
      }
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

    final selectedWallet =
        wallets.where((w) => w.id == effectiveWalletId).firstOrNull;

    final effectiveCategoryId =
        DefaultCategories.all.any((c) => c.id == _selectedCategoryId)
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
    final cardSurface =
        isDark ? AppColors.apricot.withAlpha(22) : AppColors.apricotSoft;
    final borderColor =
        isDark ? AppColors.apricot.withAlpha(115) : AppColors.apricot;
    final iconBg =
        isDark ? AppColors.apricot.withAlpha(42) : AppColors.apricot.withAlpha(80);
    final titleColor = isDark ? Colors.white : AppColors.obsidian;
    final subtitleColor = isDark ? const Color(0xFFD1D5DB) : AppColors.apricotInk;
    final inputFill = isDark ? AppColors.darkCard : AppColors.lightSurface;

    return Container(
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.sync_problem_rounded,
                  color: isDark ? AppColors.apricot : AppColors.apricotInk,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Synced from $senderName: $amountStr ($noteText)',
                  style: AppTheme.textStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                    fontFeatures: AppColors.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Debt updated! Choose how this affects YOUR personal wallet or monthly budget:',
            style: AppTheme.textStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: subtitleColor,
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
                  decoration: InputDecoration(
                    labelText: 'Wallet',
                    isDense: true,
                    fillColor: inputFill,
                    contentPadding: const EdgeInsets.symmetric(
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
                            fontFeatures: AppColors.tabularFigures,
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

                final button = FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.apricot
                        : AppColors.obsidian,
                    foregroundColor: isDark
                        ? AppColors.obsidian
                        : Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: (_isSubmitting || effectiveWalletId == null)
                      ? null
                      : () => _submit(
                            resolution: CounterpartyResolution.walletApplied,
                            targetWalletId: effectiveWalletId,
                            feedbackMessage:
                                'Applied $amountStr to ${selectedWallet?.name ?? 'wallet'}',
                          ),
                  child: Text(
                    walletActionLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.obsidian : Colors.white,
                      fontFeatures: AppColors.tabularFigures,
                    ),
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
                    Expanded(flex: 3, child: dropdown),
                    const SizedBox(width: 8),
                    Flexible(flex: 2, child: button),
                  ],
                );
              }

              Widget buildCategoryRow() {
                final dropdown = DropdownButtonFormField<String>(
                  key: ValueKey('cat_$effectiveCategoryId'),
                  initialValue: effectiveCategoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Expense Category',
                    isDense: true,
                    fillColor: inputFill,
                    contentPadding: const EdgeInsets.symmetric(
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
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.darkSurfaceContainerHigh
                        : AppColors.lightSurface,
                    foregroundColor:
                        isDark ? Colors.white : AppColors.obsidian,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: _isSubmitting
                      ? null
                      : () => _submit(
                            resolution: CounterpartyResolution.expenseLogged,
                            expenseCategoryId: effectiveCategoryId,
                            feedbackMessage:
                                'Logged $amountStr expense (${DefaultCategories.byId(effectiveCategoryId).label})',
                          ),
                  child: Text(
                    'Log Expense',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.textStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : AppColors.obsidian,
                    ),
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
                    Expanded(flex: 3, child: dropdown),
                    const SizedBox(width: 8),
                    Flexible(flex: 2, child: button),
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
                        feedbackMessage:
                            'Kept debt record only (wallets untouched)',
                      ),
              child: Text(
                'Debt Only (Keep Wallets Untouched)',
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: subtitleColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
