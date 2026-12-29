import 'package:cloud_firestore/cloud_firestore.dart';
import '../enums/ledger_enums.dart';

/// Personal wallet ledger record stored in `/users/{uid}/transactions/{txId}`.
///
/// Tracks every Taka entering or leaving a wallet:
/// - Personal Expenses (`countsTowardBudget == true`)
/// - Cash-Out / Transfer Fees (`countsTowardBudget == true`, category `fees_charges`)
/// - Wallet-to-Wallet Transfers (`countsTowardBudget == false`)
/// - Income / Home Allowance Top-Ups (`countsTowardBudget == false`)
/// - Loan Out / Loan In / Repayment In / Repayment Out (`countsTowardBudget == false`)
class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.amountPaisa,
    required this.walletId,
    required this.countsTowardBudget,
    required this.occurredAt,
    required this.createdAt,
    this.toWalletId,
    this.categoryId,
    this.note = '',
    this.linkedLoanEntryId,
    this.contactNameSnapshot,
  });

  final String id;
  final TransactionType type;

  /// Always positive integer paisa (`> 0`). Direction is determined by `type`.
  final int amountPaisa;
  final String walletId;

  /// Populated when `type == TransactionType.transfer` (destination wallet).
  final String? toWalletId;

  /// Populated for `expense`, `transferFee`, or `badDebtWriteOff`.
  final String? categoryId;
  final String note;

  /// Links back to a `LoanEntry.id` when triggered by lending/borrowing/repayment.
  final String? linkedLoanEntryId;
  final String? contactNameSnapshot;

  /// Explicit invariant flag: ONLY personal spending, cash-out fees, or forgiven bad debt
  /// reduce the user's monthly spending budget. Lending ৳50 reduces wallet cash, NOT budget!
  final bool countsTowardBudget;
  final DateTime occurredAt;
  final DateTime createdAt;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': type.wireValue,
      'amountPaisa': amountPaisa,
      'walletId': walletId,
      'toWalletId': toWalletId,
      'categoryId': categoryId,
      'note': note,
      'linkedLoanEntryId': linkedLoanEntryId,
      'contactNameSnapshot': contactNameSnapshot,
      'countsTowardBudget': countsTowardBudget,
      'occurredAt': Timestamp.fromDate(occurredAt),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory WalletTransaction.fromMap(Map<String, dynamic> map) {
    final txType = TransactionType.fromWire(map['type'] as String?);
    return WalletTransaction(
      id: map['id'] as String,
      type: txType,
      amountPaisa: (map['amountPaisa'] as num?)?.toInt() ?? 0,
      walletId: (map['walletId'] as String?) ?? 'wallet_cash',
      toWalletId: map['toWalletId'] as String?,
      categoryId: map['categoryId'] as String?,
      note: (map['note'] as String?) ?? '',
      linkedLoanEntryId: map['linkedLoanEntryId'] as String?,
      contactNameSnapshot: map['contactNameSnapshot'] as String?,
      countsTowardBudget:
          (map['countsTowardBudget'] as bool?) ?? txType.defaultCountsTowardBudget,
      occurredAt: _parseDateTime(map['occurredAt']),
      createdAt: _parseDateTime(map['createdAt']),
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
