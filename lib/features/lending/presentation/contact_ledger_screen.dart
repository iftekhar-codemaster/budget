import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/receipt_formatter.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/services/ledger_calculator.dart';
import 'widgets/counterparty_resolution_card.dart';

enum _EntryMenuAction {
  dispute,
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
    final isDark = theme.brightness == Brightness.dark;
    final hairline = theme.colorScheme.outlineVariant.withAlpha(isDark ? 48 : 105);
    final heroAccent = netPaisa == 0
        ? theme.colorScheme.outline
        : (netPaisa > 0 ? AppColors.paboGreen : AppColors.deboCoral);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(contact.displayName),
        actions: [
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
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: netPaisa == 0
                          ? hairline
                          : heroAccent.withAlpha(isDark ? 90 : 85),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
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
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      Money.format(netPaisa.abs()),
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                            color: netPaisa == 0
                                                ? null
                                                : heroAccent,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (netPaisa != 0) ...[
                              const SizedBox(width: 12),
                              FilledButton.tonalIcon(
                                onPressed: () => _showSettleUpSheet(
                                  context: context,
                                  ref: ref,
                                  uid: uid,
                                  contact: contact,
                                  netPaisa: netPaisa,
                                  wallets: wallets,
                                ),
                                icon: const Icon(Icons.done_all_rounded),
                                label: const Text('Settle Up'),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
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
                              color: contact.isSyncedAppUser
                                  ? AppColors.accentTeal
                                  : theme.colorScheme.outline,
                            ),
                            if (contact.shortCode != null)
                              _MetaBadge(
                                icon: Icons.tag_rounded,
                                label: contact.shortCode!,
                                color: theme.colorScheme.primary,
                              ),
                            _MetaBadge(
                              icon: Icons.receipt_long_rounded,
                              label: '${entries.length} entries',
                              color: theme.colorScheme.secondary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: Text('No active entries yet.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        itemCount: entries.length + pendingForContact.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          if (index < pendingForContact.length) {
                            return CounterpartyResolutionCard(
                              key: ValueKey(
                                'contact_pending_${pendingForContact[index].id}',
                              ),
                              entry: pendingForContact[index],
                              currentUid: uid,
                              contact: contact,
                            );
                          }

                          final entry =
                              entries[index - pendingForContact.length];
                          final delta = entry.signedDeltaForViewer(uid);
                          final isPositive = delta > 0;
                          final walletName = entry.creatorWalletId != null
                              ? walletById[entry.creatorWalletId!]?.name
                              : null;

                          return Card(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: BorderSide(
                                color: entry.isDisputed
                                    ? AppColors.deboCoral.withAlpha(140)
                                    : hairline,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onLongPress: () => _showEntryActionMenu(
                                context: context,
                                ref: ref,
                                uid: uid,
                                entry: entry,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  12,
                                  6,
                                  12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                entry.note.trim().isEmpty
                                                    ? entry.entryType.label
                                                    : entry.note.trim(),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                dateFmt.format(
                                                  entry.occurredAt,
                                                ),
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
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
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                                color: isPositive
                                                    ? AppColors.paboGreen
                                                    : AppColors.deboCoral,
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
                                                    color: AppColors.deboCoral,
                                                  ),
                                                  SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text('Delete Entry'),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (walletName != null)
                                          _MetaBadge(
                                            icon: Icons
                                                .account_balance_wallet_outlined,
                                            label: walletName,
                                            color: theme.colorScheme.primary,
                                          ),
                                        _MetaBadge(
                                          icon: entry.isSharedSynced
                                              ? Icons.cloud_done_outlined
                                              : Icons.smartphone_rounded,
                                          label: entry.isSharedSynced
                                              ? 'Synced'
                                              : 'Local',
                                          color: entry.isSharedSynced
                                              ? AppColors.accentTeal
                                              : theme.colorScheme.outline,
                                        ),
                                        if (entry.entryType.wireValue != 'loan')
                                          _MetaBadge(
                                            icon: Icons.payments_outlined,
                                            label: entry.entryType.label,
                                            color: AppColors.paboGreen,
                                          ),
                                        if (entry.isDisputed)
                                          const _MetaBadge(
                                            icon: Icons.warning_amber_rounded,
                                            label: 'Disputed',
                                            color: AppColors.deboCoral,
                                          ),
                                      ],
                                    ),
                                    if (entry.isDisputed &&
                                        entry.disputeReason != null &&
                                        entry.disputeReason!
                                            .trim()
                                            .isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.deboCoral.withAlpha(
                                            24,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: AppColors.deboCoral
                                                .withAlpha(90),
                                          ),
                                        ),
                                        child: Text(
                                          'Dispute reason: ${entry.disputeReason!.trim()}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.deboCoral,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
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
                color: AppColors.deboCoral,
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
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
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
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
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
              backgroundColor: AppColors.deboCoral,
            ),
            onPressed: () async {
              await ref.read(loanRepositoryProvider).softDeleteEntry(
                    currentUid: uid,
                    entry: entry,
                  );
              if (ctx.mounted) Navigator.of(ctx).pop();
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
      isScrollControlled: true,
      useSafeArea: true,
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.viewInsetsOf(sheetCtx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                        const Icon(
                          Icons.receipt_long_rounded,
                          color: AppColors.accentTeal,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'WhatsApp / Messenger Receipt',
                            style: Theme.of(sheetCtx).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: Card(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: SelectableText(
                            receiptText,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () async {
                        await SharePlus.instance.share(
                          ShareParams(text: receiptText),
                        );
                      },
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Share via WhatsApp / Apps'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: receiptText),
                        );
                        if (sheetCtx.mounted) {
                          Navigator.of(sheetCtx).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Receipt copied to clipboard'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copy Text'),
                    ),
                  ],
                ),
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
  String? _errorText;
  bool _isSaving = false;

  int get _maxPaisa => widget.netPaisa.abs();
  bool get _viewerOwes => widget.netPaisa < 0;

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

    final isFull = parsed == _maxPaisa;
    try {
      await ref.read(loanRepositoryProvider).recordRepayment(
            currentUid: widget.uid,
            contact: widget.contact,
            currentUserPaidBack: _viewerOwes,
            amountPaisa: parsed,
            walletId: _selectedWalletId.isEmpty ? null : _selectedWalletId,
            isFullSettlement: isFull,
            note: _noteCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveWallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => widget.wallets,
    };

    final effectiveWalletId = liveWallets.any((w) => w.id == _selectedWalletId)
        ? _selectedWalletId
        : (liveWallets.isNotEmpty ? liveWallets.first.id : null);

    final parsedPreview = Money.tryParseInputToPaisa(_amountCtrl.text) ?? 0;
    final isValidPreview = parsedPreview > 0 && parsedPreview <= _maxPaisa;
    final remainingAfter = (_maxPaisa - parsedPreview).clamp(0, _maxPaisa);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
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
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Outstanding balance: ${Money.format(_maxPaisa)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() => _errorText = null),
                decoration: InputDecoration(
                  labelText: 'Settlement Amount (BDT ৳)',
                  prefixText: '৳ ',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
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
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional, e.g. Partial cash back)',
                ),
              ),
              const SizedBox(height: 10),
              if (isValidPreview)
                Text(
                  parsedPreview == _maxPaisa
                      ? 'Full settlement — clears khata balance to ৳0'
                      : 'Partial repayment — remaining balance: ${Money.format(remainingAfter)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: parsedPreview == _maxPaisa
                        ? AppColors.paboGreen
                        : AppColors.warningAmber,
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _isSaving ? null : _confirmSettleUp,
                icon: const Icon(Icons.done_all_rounded),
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
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
