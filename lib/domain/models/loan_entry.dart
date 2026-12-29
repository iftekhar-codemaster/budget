import 'package:cloud_firestore/cloud_firestore.dart';
import '../enums/ledger_enums.dart';

/// Unified 1-on-1 debt/repayment record used for BOTH:
/// 1. `/shared_loans/{loanId}` (instant 2-way synced between linked app users)
/// 2. `/users/{uid}/local_loans/{loanId}` (offline contacts like Tong Mama)
///
/// HOW DIRECTION WORKS:
/// - `entryType == loan`:       `lenderId` gave value to `borrowerId` -> `borrowerId` owes `lenderId` `+amountPaisa`.
/// - `entryType == repayment`:  `borrowerId` paid back `lenderId` -> reduces what `borrowerId` owes `lenderId` by `amountPaisa`.
/// - `entryType == settlement`: `borrowerId` paid `lenderId` `amountPaisa` to clear net balance to `0`.
class LoanEntry {
  const LoanEntry({
    required this.id,
    required this.contactId,
    required this.lenderId,
    required this.borrowerId,
    required this.createdByUid,
    required this.entryType,
    required this.amountPaisa,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.connectionId,
    this.participantIds = const [],
    this.note = '',
    this.creatorWalletId,
    this.counterpartyUid,
    this.counterpartyResolution = CounterpartyResolution.notApplicable,
    this.isSharedSynced = false,
    this.isDisputed = false,
    this.disputeReason,
    this.isDeleted = false,
  });

  final String id;

  /// Local contact ID when offline, or resolved ContactPerson.id for UI grouping.
  final String contactId;

  /// Deterministic `uidA_uidB` when `isSharedSynced == true`.
  final String? connectionId;

  /// Sorted `[uidA, uidB]` for Firestore `arrayContains` queries & Security Rules.
  final List<String> participantIds;

  /// UID (or `'local:<contactId>'` for offline contacts) of the person who GAVE money / paid bill.
  final String lenderId;

  /// UID (or `'local:<contactId>'` for offline contacts) of the person who RECEIVED money / owes it.
  final String borrowerId;

  final String createdByUid;
  final LoanEntryType entryType;

  /// Positive integer paisa (`> 0`).
  final int amountPaisa;
  final String note;
  final String? creatorWalletId;

  /// UID of the linked roommate who did NOT create this entry (for 1-tap wallet/expense prompt).
  final String? counterpartyUid;
  final CounterpartyResolution counterpartyResolution;

  final bool isSharedSynced;
  final bool isDisputed;
  final String? disputeReason;
  final bool isDeleted;
  final DateTime occurredAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Returns `true` if `viewerUid` is the linked counterparty who still has a
  /// 1-tap choice to apply this synced entry to their wallet or expense log.
  bool needsWalletResolutionFor(String viewerUid) {
    return isSharedSynced &&
        !isDeleted &&
        counterpartyUid == viewerUid &&
        counterpartyResolution == CounterpartyResolution.pending;
  }

  /// Signed delta from `viewerUid`'s perspective:
  /// - Positive (`> 0`) => increases `Pabo` (friend owes viewer more, or viewer owes friend less).
  /// - Negative (`< 0`) => increases `Debo` (viewer owes friend more, or friend owes viewer less).
  int signedDeltaForViewer(String viewerUid) {
    if (isDeleted) return 0;
    switch (entryType) {
      case LoanEntryType.loan:
        // Lender gave money -> positive Pabo for lender, negative Debo for borrower.
        if (lenderId == viewerUid) return amountPaisa;
        if (borrowerId == viewerUid) return -amountPaisa;
        return 0;
      case LoanEntryType.repayment:
      case LoanEntryType.settlement:
        // Borrower paid back lender -> reduces lender's Pabo (-amount), reduces borrower's Debo (+amount).
        if (lenderId == viewerUid) return -amountPaisa;
        if (borrowerId == viewerUid) return amountPaisa;
        return 0;
    }
  }

  LoanEntry copyWith({
    String? contactId,
    int? amountPaisa,
    String? note,
    CounterpartyResolution? counterpartyResolution,
    bool? isDisputed,
    String? disputeReason,
    bool? isDeleted,
    DateTime? updatedAt,
  }) {
    return LoanEntry(
      id: id,
      contactId: contactId ?? this.contactId,
      connectionId: connectionId,
      participantIds: participantIds,
      lenderId: lenderId,
      borrowerId: borrowerId,
      createdByUid: createdByUid,
      entryType: entryType,
      amountPaisa: amountPaisa ?? this.amountPaisa,
      note: note ?? this.note,
      creatorWalletId: creatorWalletId,
      counterpartyUid: counterpartyUid,
      counterpartyResolution:
          counterpartyResolution ?? this.counterpartyResolution,
      isSharedSynced: isSharedSynced,
      isDisputed: isDisputed ?? this.isDisputed,
      disputeReason: disputeReason ?? this.disputeReason,
      isDeleted: isDeleted ?? this.isDeleted,
      occurredAt: occurredAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'contactId': contactId,
      'connectionId': connectionId,
      'participantIds': participantIds,
      // Firestore rules check `lenderUid` & `borrowerUid` on `/shared_loans`.
      'lenderUid': lenderId,
      'borrowerUid': borrowerId,
      'createdByUid': createdByUid,
      'entryType': entryType.wireValue,
      'amountPaisa': amountPaisa,
      'note': note,
      'creatorWalletId': creatorWalletId,
      'counterpartyUid': counterpartyUid,
      'counterpartyResolution': counterpartyResolution.wireValue,
      'isSharedSynced': isSharedSynced,
      'isDisputed': isDisputed,
      'disputeReason': disputeReason,
      'isDeleted': isDeleted,
      'occurredAt': Timestamp.fromDate(occurredAt),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory LoanEntry.fromMap(Map<String, dynamic> map) {
    final rawParticipants = map['participantIds'];
    final participants = rawParticipants is List
        ? rawParticipants.map((e) => e.toString()).toList()
        : const <String>[];

    return LoanEntry(
      id: map['id'] as String,
      contactId: (map['contactId'] as String?) ?? '',
      connectionId: map['connectionId'] as String?,
      participantIds: participants,
      lenderId: (map['lenderUid'] as String?) ?? (map['lenderId'] as String?) ?? '',
      borrowerId:
          (map['borrowerUid'] as String?) ?? (map['borrowerId'] as String?) ?? '',
      createdByUid: (map['createdByUid'] as String?) ?? '',
      entryType: LoanEntryType.fromWire(map['entryType'] as String?),
      amountPaisa: (map['amountPaisa'] as num?)?.toInt() ?? 0,
      note: (map['note'] as String?) ?? '',
      creatorWalletId: map['creatorWalletId'] as String?,
      counterpartyUid: map['counterpartyUid'] as String?,
      counterpartyResolution: CounterpartyResolution.fromWire(
        map['counterpartyResolution'] as String?,
      ),
      isSharedSynced: (map['isSharedSynced'] as bool?) ?? false,
      isDisputed: (map['isDisputed'] as bool?) ?? false,
      disputeReason: map['disputeReason'] as String?,
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      occurredAt: _parseDateTime(map['occurredAt']),
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }

  static DateTime _parseDateTime(Object? raw) {
    if (raw is Timestamp) return raw.toDate().toLocal();
    if (raw is DateTime) return raw.isUtc ? raw.toLocal() : raw;
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      return parsed != null
          ? (parsed.isUtc ? parsed.toLocal() : parsed)
          : DateTime.now();
    }
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return DateTime.now();
  }
}
