import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/receipt_formatter.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/counterparty_resolution_card.dart';
import '../../../core/widgets/quick_log_sheet.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/contact_editor_sheet.dart';

enum _EntryMenuAction {
  dispute,
  delete,
}

enum _ContactHeaderAction {
  edit,
  togglePin,
  delete,
}

/// Itemized 1-on-1 ledger timeline showing every ৳40 / ৳50 micro-loan,
/// Counterparty Resolution prompts, Partial/Full Settle-Up in any wallet,
/// Dispute / Soft-Delete actions, and WhatsApp/Messenger Receipt Preview.
class ContactLedgerScreen extends ConsumerWidget {
  const ContactLedgerScreen({super.key, required this.contactId});

  final String contactId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(activeUidProvider);
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) when value != null => value,
      _ => HostelSeedData.demoUser,
    };
    final contacts = switch (ref.watch(contactsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final contact = contacts.where((c) => c.id == contactId).firstOrNull;
    if (contact == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ledger')),
        body: const Center(child: Text('Contact not found.')),
      );
    }

    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final walletById = <String, Wallet>{
      for (final w in wallets) w.id: w,
    };

    final allEntries = switch (ref.watch(allLoanEntriesStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <LoanEntry>[],
    };
    final entries = allEntries
        .where(
          (e) =>
              !e.isDeleted && LedgerCalculator.entryBelongsToContact(e, contact),
        )
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    final pendingForContact = entries
        .where((e) => e.needsWalletResolutionFor(uid))
        .toList();

    var netPaisa = 0;
    for (final e in entries) {
      netPaisa += e.signedDeltaForViewer(uid);
    }

    final dateFmt = DateFormat('d MMM, h:mm a');
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final hairline = AppColors.hairlineFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);

    final heroAccent = netPaisa == 0
        ? theme.colorScheme.onSurfaceVariant
        : (netPaisa > 0 ? paboColor : deboColor);

    final syncBg = contact.isSyncedAppUser
        ? AppColors.primaryContainerFor(brightness)
        : AppColors.secondaryContainerFor(brightness);
    final syncFg = contact.isSyncedAppUser
        ? AppColors.onPrimaryContainerFor(brightness)
        : AppColors.onSecondaryContainerFor(brightness);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(contact.displayName),
        actions: [
          IconButton(
            tooltip: 'Quick Log',
            onPressed: () => QuickLogSheet.show(
              context,
              initialContactId: contact.id,
            ),
            icon: const Icon(Icons.bolt_rounded),
          ),
          IconButton(
            tooltip: 'WhatsApp / Messenger Receipt Preview',
            onPressed: () => _showReceiptPreviewModal(
              context: context,
              receiptText: ReceiptFormatter.buildContactLedgerMessage(
                sender: currentUser,
                contact: contact,
                entries: entries,
                netBalancePaisa: netPaisa,
              ),
            ),
            icon: const Icon(Icons.share_rounded),
          ),
          PopupMenuButton<_ContactHeaderAction>(
            tooltip: 'Contact options',
            onSelected: (action) async {
              switch (action) {
                case _ContactHeaderAction.edit:
                  await ContactEditorSheet.show(
                    context,
                    uid: uid,
                    contact: contact,
                    clearFloatingNav: false,
                  );
                case _ContactHeaderAction.togglePin:
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final nextPinned = !contact.isPinned;
                  await ref.read(contactRepositoryProvider).togglePin(
                        uid: uid,
                        contactId: contact.id,
                        isPinned: nextPinned,
                      );
                  if (messenger != null) {
                    AppToast.showWithMessenger(
                      messenger,
                      message: nextPinned
                          ? 'Pinned ${contact.displayName} to Home'
                          : 'Unpinned ${contact.displayName}',
                      clearFloatingNav: false,
                    );
                  }
                case _ContactHeaderAction.delete:
                  await showDeleteContactDialog(
                    context,
                    ref,
                    uid: uid,
                    contact: contact,
                    netBalancePaisa: netPaisa,
                    activeEntryCount: entries.length,
                    pendingResolutionCount: pendingForContact.length,
                    popRouteOnSuccess: true,
                    clearFloatingNav: false,
                    onSettleShortcut: netPaisa != 0
                        ? () => _showSettleUpSheet(
                              context: context,
                              ref: ref,
                              uid: uid,
                              contact: contact,
                              netPaisa: netPaisa,
                              wallets: wallets,
                            )
                        : null,
                    settleShortcutLabel: 'Settle Up',
                  );
              }
            },
            itemBuilder: (menuContext) => [
              const PopupMenuItem<_ContactHeaderAction>(
                value: _ContactHeaderAction.edit,
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Edit Contact',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<_ContactHeaderAction>(
                value: _ContactHeaderAction.togglePin,
                child: Row(
                  children: [
                    Icon(
                      contact.isPinned
                          ? Icons.star_outline_rounded
                          : Icons.star_rounded,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        contact.isPinned ? 'Unpin Contact' : 'Pin Contact',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<_ContactHeaderAction>(
                value: _ContactHeaderAction.delete,
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: deboColor,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Delete Contact',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.textStyle(
                          fontWeight: FontWeight.w600,
                          color: deboColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: AnimatedContainer(
                  duration: AppMotion.durationFor(context, AppMotion.state),
                  curve: AppMotion.decelerate,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkCard : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: netPaisa == 0
                          ? hairline
                          : heroAccent.withAlpha(isDark ? 95 : 85),
                    ),
                    boxShadow: isDark ? null : AppColors.lightCardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  netPaisa == 0
                                      ? 'All Settled Up'
                                      : (netPaisa > 0
                                          ? '${contact.displayName} owes you (Pabo)'
                                          : 'You owe ${contact.displayName} (Debo)'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.textStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedPaisaText(
                                    paisa: netPaisa.abs(),
                                    style: AppTheme.textStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.6,
                                      fontFeatures: AppColors.tabularFigures,
                                      color: netPaisa == 0
                                          ? theme.colorScheme.onSurface
                                          : heroAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Flexible(
                            child: SmoothSizeSwitcher(
                              alignment: Alignment.centerRight,
                              child: netPaisa == 0
                                  ? const SizedBox.shrink(
                                      key: ValueKey<String>('settle_up_hidden'),
                                    )
                                  : Padding(
                                      key: const ValueKey<String>(
                                        'settle_up_visible',
                                      ),
                                      padding: const EdgeInsets.only(left: 12),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: PressScale(
                                          child: FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: isDark
                                                  ? AppColors.indigoStart
                                                  : AppColors.obsidian,
                                              foregroundColor: Colors.white,
                                              shape: const StadiumBorder(),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 12,
                                              ),
                                            ),
                                            onPressed: () => _showSettleUpSheet(
                                              context: context,
                                              ref: ref,
                                              uid: uid,
                                              contact: contact,
                                              netPaisa: netPaisa,
                                              wallets: wallets,
                                            ),
                                            icon: const Icon(
                                              Icons.done_all_rounded,
                                              size: 18,
                                            ),
                                            label: const Text('Settle Up'),
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _MetaBadge(
                            icon: contact.isSyncedAppUser
                                ? Icons.cloud_done_rounded
                                : Icons.smartphone_rounded,
                            label: contact.isSyncedAppUser
                                ? 'Synced Friend'
                                : 'Local Contact',
                            backgroundColor: syncBg,
                            foregroundColor: syncFg,
                          ),
                          if (contact.roleTag != null &&
                              contact.roleTag!.trim().isNotEmpty)
                            _MetaBadge(
                              icon: Icons.label_outline_rounded,
                              label: contact.roleTag!,
                              backgroundColor:
                                  AppColors.surfaceContainerFor(brightness),
                              foregroundColor: theme.colorScheme.onSurface,
                            ),
                          if (contact.shortCode != null)
                            _MetaBadge(
                              icon: Icons.tag_rounded,
                              label: contact.shortCode!,
                              backgroundColor:
                                  AppColors.surfaceContainerFor(brightness),
                              foregroundColor: theme.colorScheme.onSurface,
                            ),
                          if (contact.phoneNormalized != null &&
                              contact.phoneNormalized!.isNotEmpty)
                            _MetaBadge(
                              icon: Icons.phone_outlined,
                              label: contact.phoneNormalized!,
                              backgroundColor:
                                  AppColors.surfaceContainerFor(brightness),
                              foregroundColor:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                          if (contact.bkashNumber != null &&
                              contact.bkashNumber!.isNotEmpty)
                            _MetaBadge(
                              icon: Icons.account_balance_wallet_outlined,
                              label: 'bKash: ${contact.bkashNumber!}',
                              backgroundColor:
                                  AppColors.surfaceContainerFor(brightness),
                              foregroundColor:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                          if (contact.nagadNumber != null &&
                              contact.nagadNumber!.isNotEmpty)
                            _MetaBadge(
                              icon: Icons.payments_outlined,
                              label: 'Nagad: ${contact.nagadNumber!}',
                              backgroundColor:
                                  AppColors.surfaceContainerFor(brightness),
                              foregroundColor:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                          _MetaBadge(
                            icon: Icons.receipt_long_rounded,
                            label: '${entries.length} entries',
                            backgroundColor:
                                AppColors.surfaceContainerFor(brightness),
                            foregroundColor:
                                theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Text(
                          'No active entries yet.',
                          style: AppTheme.textStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 36),
                        itemCount: entries.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return SmoothSizeSwitcher(
                              child: pendingForContact.isEmpty
                                  ? const SizedBox.shrink(
                                      key: ValueKey<String>(
                                        'contact_pending_empty',
                                      ),
                                    )
                                  : Column(
                                      key: ValueKey<String>(
                                        'contact_pending_${pendingForContact.map((e) => e.id).join('_')}',
                                      ),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (final pending
                                            in pendingForContact)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            child: CounterpartyResolutionCard(
                                              key: ValueKey(
                                                'contact_pending_${pending.id}',
                                              ),
                                              entry: pending,
                                              currentUid: uid,
                                              contact: contact,
                                              clearFloatingNav: false,
                                            ),
                                          ),
                                      ],
                                    ),
                            );
                          }

                          final entry = entries[index - 1];
                          final delta = entry.signedDeltaForViewer(uid);
                          final isPositive = delta > 0;
                          final walletName = entry.creatorWalletId != null
                              ? walletById[entry.creatorWalletId!]?.name
                              : null;

                          final deltaColor = isPositive ? paboColor : deboColor;
                          final deltaBg = isPositive
                              ? (isDark
                                  ? AppColors.paboGreen.withAlpha(32)
                                  : AppColors.mintSoft)
                              : (isDark
                                  ? AppColors.coralNegative.withAlpha(32)
                                  : AppColors.coralSoft);

                          return Container(
                            margin: EdgeInsets.only(
                              bottom: index < entries.length ? 10 : 0,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkCard
                                  : AppColors.lightSurface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: entry.isDisputed
                                    ? AppColors.coralNegative.withAlpha(160)
                                    : hairline,
                              ),
                              boxShadow:
                                  isDark ? null : AppColors.lightCardShadow,
                            ),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(24),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(24),
                                onLongPress: () => _showEntryActionMenu(
                                  context: context,
                                  ref: ref,
                                  uid: uid,
                                  entry: entry,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    14,
                                    6,
                                    14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: deltaBg,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              isPositive
                                                  ? Icons.south_west_rounded
                                                  : Icons.north_east_rounded,
                                              size: 18,
                                              color: deltaColor,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  entry.note.trim().isEmpty
                                                      ? entry.entryType.label
                                                      : entry.note.trim(),
                                                  style: AppTheme.textStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14.5,
                                                    color: theme
                                                        .colorScheme
                                                        .onSurface,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  dateFmt.format(
                                                    entry.occurredAt,
                                                  ),
                                                  style: AppTheme.textStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 110,
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerRight,
                                              child: Text(
                                                Money.format(
                                                  delta,
                                                  showPlusSign: true,
                                                ),
                                                style: AppTheme.textStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15.5,
                                                  fontFeatures:
                                                      AppColors.tabularFigures,
                                                  color: deltaColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                          PopupMenuButton<_EntryMenuAction>(
                                            tooltip: 'Entry actions',
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(
                                              minWidth: 36,
                                              minHeight: 36,
                                            ),
                                            onSelected: (action) {
                                              switch (action) {
                                                case _EntryMenuAction.dispute:
                                                  _showDisputeDialog(
                                                    context: context,
                                                    ref: ref,
                                                    uid: uid,
                                                    entry: entry,
                                                  );
                                                case _EntryMenuAction.delete:
                                                  _showDeleteDialog(
                                                    context: context,
                                                    ref: ref,
                                                    uid: uid,
                                                    entry: entry,
                                                  );
                                              }
                                            },
                                            itemBuilder: (_) => const [
                                              PopupMenuItem<_EntryMenuAction>(
                                                value: _EntryMenuAction.dispute,
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.flag_outlined,
                                                      size: 18,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        'Flag Mistake / Dispute',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem<_EntryMenuAction>(
                                                value: _EntryMenuAction.delete,
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .delete_outline_rounded,
                                                      size: 18,
                                                      color: AppColors
                                                          .coralNegative,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        'Delete Entry',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (walletName != null)
                                            _MetaBadge(
                                              icon: Icons
                                                  .account_balance_wallet_outlined,
                                              label: walletName,
                                              backgroundColor: AppColors
                                                  .surfaceContainerFor(
                                                    brightness,
                                                  ),
                                              foregroundColor: theme
                                                  .colorScheme
                                                  .onSurface,
                                            )
                                          else if (entry.createdByUid == uid)
                                            _MetaBadge(
                                              icon: Icons.history_rounded,
                                              label: 'Pre-wallet (Khata only)',
                                              backgroundColor: AppColors
                                                  .surfaceContainerFor(
                                                    brightness,
                                                  ),
                                              foregroundColor: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          _MetaBadge(
                                            icon: entry.isSharedSynced
                                                ? Icons.cloud_done_outlined
                                                : Icons.smartphone_rounded,
                                            label: entry.isSharedSynced
                                                ? 'Synced'
                                                : 'Local',
                                            backgroundColor:
                                                entry.isSharedSynced
                                                    ? AppColors
                                                        .primaryContainerFor(
                                                          brightness,
                                                        )
                                                    : AppColors
                                                        .secondaryContainerFor(
                                                          brightness,
                                                        ),
                                            foregroundColor:
                                                entry.isSharedSynced
                                                    ? AppColors
                                                        .onPrimaryContainerFor(
                                                          brightness,
                                                        )
                                                    : AppColors
                                                        .onSecondaryContainerFor(
                                                          brightness,
                                                        ),
                                          ),
                                          if (entry.entryType.wireValue !=
                                              'loan')
                                            _MetaBadge(
                                              icon: Icons.payments_outlined,
                                              label: entry.entryType.label,
                                              backgroundColor: isDark
                                                  ? AppColors.paboGreen
                                                      .withAlpha(32)
                                                  : AppColors.mintSoft,
                                              foregroundColor: paboColor,
                                            ),
                                          if (entry.isDisputed)
                                            _MetaBadge(
                                              icon: Icons.warning_amber_rounded,
                                              label: 'Disputed',
                                              backgroundColor: isDark
                                                  ? AppColors.coralNegative
                                                      .withAlpha(32)
                                                  : AppColors.coralSoft,
                                              foregroundColor: deboColor,
                                            ),
                                        ],
                                      ),
                                      SmoothSizeSwitcher(
                                        child: (entry.isDisputed &&
                                                entry.disputeReason != null &&
                                                entry.disputeReason!
                                                    .trim()
                                                    .isNotEmpty)
                                            ? Padding(
                                                key: ValueKey<String>(
                                                  'dispute_banner_${entry.id}',
                                                ),
                                                padding: const EdgeInsets.only(
                                                  top: 10,
                                                ),
                                                child: Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isDark
                                                        ? AppColors
                                                            .coralNegative
                                                            .withAlpha(28)
                                                        : AppColors.coralSoft,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      14,
                                                    ),
                                                    border: Border.all(
                                                      color: AppColors
                                                          .coralNegative
                                                          .withAlpha(90),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'Dispute reason: ${entry.disputeReason!.trim()}',
                                                    style: AppTheme.textStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: deboColor,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : SizedBox.shrink(
                                                key: ValueKey<String>(
                                                  'no_dispute_${entry.id}',
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEntryActionMenu({
    required BuildContext context,
    required WidgetRef ref,
    required String uid,
    required LoanEntry entry,
  }) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Flag Mistake / Dispute'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _showDisputeDialog(
                  context: context,
                  ref: ref,
                  uid: uid,
                  entry: entry,
                );
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.coralNegative,
              ),
              title: const Text('Delete Entry'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _showDeleteDialog(
                  context: context,
                  ref: ref,
                  uid: uid,
                  entry: entry,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDisputeDialog({
    required BuildContext context,
    required WidgetRef ref,
    required String uid,
    required LoanEntry entry,
  }) {
    final reasonCtrl = TextEditingController(text: entry.disputeReason ?? '');
    final messenger = ScaffoldMessenger.maybeOf(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Flag Mistake / Dispute'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Reason (e.g. Wrong amount, already paid)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              await ref.read(loanRepositoryProvider).flagDispute(
                    currentUid: uid,
                    entry: entry,
                    reason: reason.isEmpty ? 'Flagged for review' : reason,
                  );
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (messenger != null) {
                AppToast.showWithMessenger(
                  messenger,
                  message: 'Entry flagged for review',
                  clearFloatingNav: false,
                );
              }
            },
            child: const Text('Flag Dispute'),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog({
    required BuildContext context,
    required WidgetRef ref,
    required String uid,
    required LoanEntry entry,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete Entry?'),
        content: Text(
          'Remove "${entry.note.isEmpty ? entry.entryType.label : entry.note}" (${Money.format(entry.amountPaisa)}) from this khata?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.coralNegative,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await ref.read(loanRepositoryProvider).softDeleteEntry(
                    currentUid: uid,
                    entry: entry,
                  );
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (messenger != null) {
                AppToast.showWithMessenger(
                  messenger,
                  message: 'Removed entry from khata',
                  clearFloatingNav: false,
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showSettleUpSheet({
    required BuildContext context,
    required WidgetRef ref,
    required String uid,
    required ContactPerson contact,
    required int netPaisa,
    required List<Wallet> wallets,
  }) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) => _SettleUpSheet(
        uid: uid,
        contact: contact,
        netPaisa: netPaisa,
        wallets: wallets.where((w) => !w.isArchived).toList(),
      ),
    );
  }

  void _showReceiptPreviewModal({
    required BuildContext context,
    required String receiptText,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) => _ReceiptPreviewSheet(
        receiptText: receiptText,
        messenger: messenger,
      ),
    );
  }
}

class _ReceiptPreviewSheet extends StatelessWidget {
  const _ReceiptPreviewSheet({
    required this.receiptText,
    required this.messenger,
  });

  final String receiptText;
  final ScaffoldMessengerState? messenger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.paboGreen.withAlpha(32)
                          : AppColors.mintSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.receipt_long_rounded,
                      size: 18,
                      color: AppColors.paboFor(theme.brightness),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'WhatsApp / Messenger Receipt',
                      style: AppTheme.textStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close receipt preview',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkCard
                        : AppColors.lightCanvas,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: AppColors.hairlineFor(theme.brightness),
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      receiptText,
                      style: AppTheme.textStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: theme.colorScheme.onSurface,
                        fontFeatures: AppColors.tabularFigures,
                      ).copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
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
                onPressed: () async {
                  await SharePlus.instance.share(
                    ShareParams(text: receiptText),
                  );
                },
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share via WhatsApp / Apps'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: () {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: receiptText)),
                  );
                  Navigator.of(context).pop();
                  if (messenger != null) {
                    AppToast.showWithMessenger(
                      messenger!,
                      message: 'Receipt copied to clipboard',
                      clearFloatingNav: false,
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy Text'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettleUpSheet extends ConsumerStatefulWidget {
  const _SettleUpSheet({
    required this.uid,
    required this.contact,
    required this.netPaisa,
    required this.wallets,
  });

  final String uid;
  final ContactPerson contact;
  final int netPaisa;
  final List<Wallet> wallets;

  @override
  ConsumerState<_SettleUpSheet> createState() => _SettleUpSheetState();
}

class _SettleUpSheetState extends ConsumerState<_SettleUpSheet> {
  late final TextEditingController _amountCtrl;
  final TextEditingController _noteCtrl = TextEditingController();
  late String _selectedWalletId;
  DateTime? _customOccurredAt;
  String? _errorText;
  bool _isSaving = false;

  int get _maxPaisa => widget.netPaisa.abs();
  bool get _viewerOwes => widget.netPaisa < 0;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _customOccurredAt ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    var combined = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current.hour,
      current.minute,
    );
    if (combined.isAfter(now)) combined = now;
    setState(() => _customOccurredAt = combined);
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final current = _customOccurredAt ?? now;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) return;
    var combined = DateTime(
      current.year,
      current.month,
      current.day,
      picked.hour,
      picked.minute,
    );
    if (combined.isAfter(now)) combined = now;
    setState(() => _customOccurredAt = combined);
  }

  @override
  void initState() {
    super.initState();
    final remainder = _maxPaisa % 100;
    final initialText = remainder == 0
        ? (_maxPaisa ~/ 100).toString()
        : Money.toDecimalTaka(_maxPaisa).toStringAsFixed(2);
    _amountCtrl = TextEditingController(text: initialText);
    _selectedWalletId = widget.wallets.any((w) => w.id == 'wallet_cash')
        ? 'wallet_cash'
        : (widget.wallets.isNotEmpty ? widget.wallets.first.id : '');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmSettleUp() async {
    if (_isSaving) return;
    final parsed = Money.tryParseInputToPaisa(_amountCtrl.text);
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = 'Enter a valid amount greater than ৳0.');
      return;
    }
    if (parsed > _maxPaisa) {
      setState(
        () => _errorText =
            'Amount cannot exceed ${Money.format(_maxPaisa)}.',
      );
      return;
    }

    setState(() {
      _errorText = null;
      _isSaving = true;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final loanRepo = ref.read(loanRepositoryProvider);
    final uid = widget.uid;
    final isFull = parsed == _maxPaisa;
    final liveWallets = switch (ref.read(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => widget.wallets,
    };
    final effectiveWalletId = liveWallets.any((w) => w.id == _selectedWalletId)
        ? _selectedWalletId
        : (liveWallets.isNotEmpty ? liveWallets.first.id : '');
    final selectedWallet =
        liveWallets.where((w) => w.id == effectiveWalletId).firstOrNull;
    final effectiveOccurredAt = _customOccurredAt ?? DateTime.now();
    final skipWalletCoupling = _customOccurredAt != null &&
        selectedWallet != null &&
        effectiveOccurredAt.isBefore(selectedWallet.createdAt);
    final coupledWalletId = skipWalletCoupling || effectiveWalletId.isEmpty
        ? null
        : effectiveWalletId;

    try {
      final entry = await loanRepo.recordRepayment(
        currentUid: uid,
        contact: widget.contact,
        currentUserPaidBack: _viewerOwes,
        amountPaisa: parsed,
        walletId: coupledWalletId,
        isFullSettlement: isFull,
        note: _noteCtrl.text.trim(),
        occurredAt: effectiveOccurredAt,
      );
      if (messenger != null) {
        final baseMsg = _viewerOwes
            ? 'Paid ${Money.format(parsed)} to ${widget.contact.displayName}'
            : 'Received ${Money.format(parsed)} from ${widget.contact.displayName}';
        final msg = skipWalletCoupling
            ? '$baseMsg (${selectedWallet.name} unchanged)'
            : baseMsg;
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          undoLabel: 'UNDO',
          clearFloatingNav: false,
          onUndo: () {
            unawaited(
              loanRepo.softDeleteEntry(currentUid: uid, entry: entry),
            );
          },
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
          _ => 'Could not settle entry. Please try again.',
        };
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          isError: true,
          clearFloatingNav: false,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final liveWallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => widget.wallets,
    };

    final effectiveWalletId = liveWallets.any((w) => w.id == _selectedWalletId)
        ? _selectedWalletId
        : (liveWallets.isNotEmpty ? liveWallets.first.id : null);
    final selectedWallet =
        liveWallets.where((w) => w.id == effectiveWalletId).firstOrNull;
    final now = DateTime.now();
    final isBeforeWalletSetup = _customOccurredAt != null &&
        selectedWallet != null &&
        _customOccurredAt!.isBefore(selectedWallet.createdAt);

    final parsedPreview = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    final isValidPreview = parsedPreview > 0 && parsedPreview <= _maxPaisa;
    final remainingAfter = (_maxPaisa - parsedPreview).clamp(0, _maxPaisa);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _viewerOwes
                    ? 'Pay Back ${widget.contact.displayName}'
                    : 'Receive Repayment from ${widget.contact.displayName}',
                style: AppTheme.textStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Outstanding balance: ${Money.format(_maxPaisa)}',
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: AppColors.tabularFigures,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: AppTheme.textStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: AppColors.tabularFigures,
                ),
                onChanged: (_) => setState(() => _errorText = null),
                decoration: InputDecoration(
                  labelText: 'Settlement Amount (BDT ৳)',
                  prefixText: '৳ ',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: Text('Full (${Money.format(_maxPaisa)})'),
                    onPressed: () {
                      final rem = _maxPaisa % 100;
                      _amountCtrl.text = rem == 0
                          ? (_maxPaisa ~/ 100).toString()
                          : Money.toDecimalTaka(_maxPaisa).toStringAsFixed(2);
                      setState(() => _errorText = null);
                    },
                  ),
                  if (_maxPaisa >= 200)
                    ActionChip(
                      label: Text('Half (${Money.format(_maxPaisa ~/ 2)})'),
                      onPressed: () {
                        final half = _maxPaisa ~/ 2;
                        final rem = half % 100;
                        _amountCtrl.text = rem == 0
                            ? (half ~/ 100).toString()
                            : Money.toDecimalTaka(half).toStringAsFixed(2);
                        setState(() => _errorText = null);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (liveWallets.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey('settle_wallet_${effectiveWalletId ?? 'none'}'),
                  initialValue: effectiveWalletId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _viewerOwes
                        ? 'Pay From Wallet'
                        : 'Receive Into Wallet',
                  ),
                  items: [
                    for (final w in liveWallets)
                      DropdownMenuItem<String>(
                        value: w.id,
                        child: Text(
                          '${w.name} (${Money.format(w.balancePaisa)})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedWalletId = val);
                    }
                  },
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('settle_date_button'),
                      onPressed: _isSaving ? null : _pickDate,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(
                        Icons.calendar_today_rounded,
                        size: 15,
                      ),
                      label: Text(
                        (_customOccurredAt == null ||
                                _isSameDay(_customOccurredAt!, now))
                            ? 'Today (${DateFormat('d MMM').format(now)})'
                            : DateFormat('d MMM yyyy')
                                .format(_customOccurredAt!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('settle_time_button'),
                      onPressed: _isSaving ? null : _pickTime,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(
                        Icons.schedule_rounded,
                        size: 15,
                      ),
                      label: Text(
                        _customOccurredAt == null
                            ? 'Now'
                            : DateFormat('h:mm a').format(_customOccurredAt!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_customOccurredAt != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      key: const Key('settle_reset_datetime_button'),
                      tooltip: 'Reset to now',
                      visualDensity: VisualDensity.compact,
                      onPressed: _isSaving
                          ? null
                          : () => setState(() => _customOccurredAt = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ],
              ),
              if (isBeforeWalletSetup) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('settle_pre_wallet_notice'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryContainerFor(brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 16,
                        color: AppColors.onSecondaryContainerFor(brightness),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Before ${selectedWallet.name} was set up — updates Khata only so current ${selectedWallet.name} (${Money.format(selectedWallet.balancePaisa)}) stays unchanged.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.onSecondaryContainerFor(
                              brightness,
                            ),
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional, e.g. Partial cash back)',
                ),
              ),
              const SizedBox(height: 10),
              if (isValidPreview)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: parsedPreview == _maxPaisa
                        ? (isDark
                            ? AppColors.paboGreen.withAlpha(24)
                            : AppColors.mintSoft)
                        : AppColors.secondaryContainerFor(brightness),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    parsedPreview == _maxPaisa
                        ? 'Full settlement — clears khata balance to ৳0'
                        : 'Partial repayment — remaining balance: ${Money.format(remainingAfter)}',
                    style: AppTheme.textStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppColors.tabularFigures,
                      color: parsedPreview == _maxPaisa
                          ? AppColors.paboFor(brightness)
                          : AppColors.onSecondaryContainerFor(brightness),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.indigoStart
                      : AppColors.obsidian,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _isSaving ? null : _confirmSettleUp,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.done_all_rounded),
                label: Text(
                  parsedPreview == _maxPaisa
                      ? 'Confirm Full Settlement'
                      : 'Confirm Partial Repayment',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foregroundColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.textStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
