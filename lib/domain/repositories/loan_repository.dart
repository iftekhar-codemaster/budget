import '../enums/ledger_enums.dart';
import '../models/contact_person.dart';
import '../models/loan_entry.dart';

abstract class LoanRepository {
  /// Streams merged active & historical `LoanEntry` items across BOTH:
  /// - `/shared_loans` (where `participantIds` contains `uid`)
  /// - `/users/{uid}/local_loans` (offline contacts)
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid);

  /// Logs a 1-on-1 loan (e.g., ৳50 tea/rickshaw loan) and applies Smart Wallet Coupling:
  /// - Updates `currentUid`'s `walletId` (`-amountPaisa` if lending, `+amountPaisa` if borrowing)
  ///   with `countsTowardBudget = false`.
  /// - If `contact.isSyncedAppUser`, writes to `/shared_loans` with
  ///   `counterpartyResolution = pending` so the linked friend gets a 1-tap wallet/expense prompt.
  Future<LoanEntry> recordLoan({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserIsLender,
    required int amountPaisa,
    String? walletId,
    String note = '',
    DateTime? occurredAt,
  });

  /// Logs a partial repayment or full 1-tap settlement in ANY wallet
  /// (e.g., lent via bKash, repaid into Hand Cash).
  Future<LoanEntry> recordRepayment({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserPaidBack,
    required int amountPaisa,
    String? walletId,
    bool isFullSettlement = false,
    String note = '',
    DateTime? occurredAt,
  });

  /// Executed on the linked friend's device when they resolve a `pending` synced entry:
  /// - `walletApplied`: adjusts their `targetWalletId` (`countsTowardBudget: false`)
  /// - `expenseLogged`: logs an expense (`countsTowardBudget: true`) when the friend paid a bill on their behalf
  /// - `dismissed`: leaves personal wallets & budget untouched
  Future<void> resolveCounterpartyImpact({
    required String currentUid,
    required LoanEntry entry,
    required CounterpartyResolution resolution,
    String? targetWalletId,
    String? expenseCategoryId,
  });

  Future<void> flagDispute({
    required String currentUid,
    required LoanEntry entry,
    required String reason,
  });

  Future<void> softDeleteEntry({
    required String currentUid,
    required LoanEntry entry,
  });
}
