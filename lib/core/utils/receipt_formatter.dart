import 'package:intl/intl.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import 'money.dart';

/// Generates polite, itemized plain-text breakdowns ready to share via
/// WhatsApp / Messenger so asking a roommate for ten ৳50 loans (= ৳500)
/// is effortless and never awkward.
class ReceiptFormatter {
  const ReceiptFormatter._();

  static final DateFormat _shortDateFormat = DateFormat('d MMM');

  static String buildContactLedgerMessage({
    required AppUser sender,
    required ContactPerson contact,
    required List<LoanEntry> entries,
    required int netBalancePaisa,
    int maxItems = 15,
  }) {
    final activeSorted = entries.where((e) => !e.isDeleted).toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

    final visibleEntries = activeSorted.length > maxItems
        ? activeSorted.sublist(activeSorted.length - maxItems)
        : activeSorted;

    final buffer = StringBuffer();
    buffer.writeln('HisabMate Ledger Summary');
    buffer.writeln('${sender.displayName} <-> ${contact.displayName}');
    buffer.writeln('----------------------------');

    if (visibleEntries.isEmpty) {
      buffer.writeln('No active entries (All settled!)');
    } else {
      if (activeSorted.length > maxItems) {
        buffer.writeln(
          '(Showing latest $maxItems of ${activeSorted.length} entries)',
        );
      }
      for (final entry in visibleEntries) {
        final dateStr = _shortDateFormat.format(entry.occurredAt);
        final delta = entry.signedDeltaForViewer(sender.uid);
        final amountStr = Money.format(delta.abs());
        final reason = entry.note.trim().isEmpty
            ? entry.entryType.label
            : entry.note.trim();

        final directionTag = switch (entry.entryType) {
          LoanEntryType.loan =>
            delta > 0 ? 'I paid/lent' : '${contact.displayName} paid/lent',
          LoanEntryType.repayment =>
            delta < 0 ? 'Paid back to me' : 'I paid back',
          LoanEntryType.settlement => 'Settled up',
        };

        buffer.writeln('• $dateStr: $amountStr ($reason — $directionTag)');
      }
    }

    buffer.writeln('----------------------------');
    if (netBalancePaisa > 0) {
      buffer.writeln(
        'Net Receivable (Pabo): ${Money.format(netBalancePaisa)}',
      );
      if (sender.bkashNumber != null && sender.bkashNumber!.trim().isNotEmpty) {
        buffer.writeln('bKash: ${sender.bkashNumber}');
      }
      if (sender.nagadNumber != null && sender.nagadNumber!.trim().isNotEmpty) {
        buffer.writeln('Nagad: ${sender.nagadNumber}');
      }
    } else if (netBalancePaisa < 0) {
      buffer.writeln(
        'Net Payable (Debo): ${Money.format(netBalancePaisa.abs())} (I owe ${contact.displayName})',
      );
    } else {
      buffer.writeln('Net Balance: ৳0 (All Settled!)');
    }

    return buffer.toString().trimRight();
  }
}
