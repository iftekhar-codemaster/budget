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
import '../../../domain/services/ledger_calculator.dart';

/// Itemized 1-on-1 ledger timeline showing every ৳40 / ৳50 micro-loan,
/// WhatsApp/Messenger receipt share, and 1-tap Settle Up.
/// (Owned for full expansion by Agent Task `TASK_03`).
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

    final allEntries = switch (ref.watch(allLoanEntriesStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <LoanEntry>[],
    };
    final entries = allEntries
        .where(
          (e) => !e.isDeleted && LedgerCalculator.entryBelongsToContact(e, contact),
        )
        .toList();

    var netPaisa = 0;
    for (final e in entries) {
      netPaisa += e.signedDeltaForViewer(uid);
    }

    final dateFmt = DateFormat('d MMM, h:mm a');

    return Scaffold(
      appBar: AppBar(
        title: Text(contact.displayName),
        actions: [
          IconButton(
            tooltip: 'Share WhatsApp / Messenger Receipt',
            onPressed: () {
              final text = ReceiptFormatter.buildContactLedgerMessage(
                sender: currentUser,
                contact: contact,
                entries: entries,
                netBalancePaisa: netPaisa,
              );
              SharePlus.instance.share(ShareParams(text: text));
            },
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          netPaisa == 0
                              ? 'All Settled Up'
                              : (netPaisa > 0
                                  ? '${contact.displayName} owes you (Pabo)'
                                  : 'You owe ${contact.displayName} (Debo)'),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          Money.format(netPaisa.abs()),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: netPaisa == 0
                                    ? null
                                    : (netPaisa > 0
                                        ? AppColors.paboGreen
                                        : AppColors.deboCoral),
                              ),
                        ),
                      ],
                    ),
                    if (netPaisa != 0)
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          await ref
                              .read(loanRepositoryProvider)
                              .recordRepayment(
                                currentUid: uid,
                                contact: contact,
                                currentUserPaidBack: netPaisa < 0,
                                amountPaisa: netPaisa.abs(),
                                walletId: 'wallet_cash',
                                isFullSettlement: true,
                              );
                        },
                        icon: const Icon(Icons.done_all_rounded),
                        label: const Text('Settle Up'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final delta = entry.signedDeltaForViewer(uid);
                final isPositive = delta > 0;
                return Card(
                  child: ListTile(
                    title: Text(
                      entry.note.isEmpty ? entry.entryType.label : entry.note,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(dateFmt.format(entry.occurredAt)),
                    trailing: Text(
                      Money.format(delta, showPlusSign: true),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isPositive
                            ? AppColors.paboGreen
                            : AppColors.deboCoral,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
