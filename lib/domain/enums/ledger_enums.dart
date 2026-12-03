import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';

/// Supported wallet types in HisabMate.
enum WalletType {
  handCash('handCash', 'Hand Cash', AppColors.handCashEmerald, Icons.payments_rounded),
  bkash('bkash', 'bKash', AppColors.bkashPink, Icons.account_balance_wallet_rounded),
  nagad('nagad', 'Nagad', AppColors.nagadOrange, Icons.bolt_rounded),
  custom('custom', 'Custom Wallet', AppColors.customWalletIndigo, Icons.savings_rounded);

  const WalletType(this.wireValue, this.defaultLabel, this.brandColor, this.icon);

  final String wireValue;
  final String defaultLabel;
  final Color brandColor;
  final IconData icon;

  static WalletType fromWire(String? value) {
    for (final item in WalletType.values) {
      if (item.wireValue == value) return item;
    }
    return WalletType.custom;
  }
}

/// Personal wallet ledger transaction categories.
///
/// SMART WALLET COUPLING INVARIANT:
/// - `expense` and `transferFee` -> `countsTowardBudget == true`
/// - `loanOut`, `loanIn`, `repaymentIn`, `repaymentOut`, `transfer`, `income` -> `countsTowardBudget == false`
/// - `badDebtWriteOff` -> `countsTowardBudget == true` (only if user explicitly forgives an unrecoverable loan)
enum TransactionType {
  expense('expense', 'Expense', true),
  income('income', 'Income / Allowance', false),
  transfer('transfer', 'Wallet Transfer / Cash-Out', false),
  transferFee('transferFee', 'Cash-Out / Transfer Fee', true),
  loanOut('loanOut', 'Lent to Friend', false),
  loanIn('loanIn', 'Borrowed from Friend', false),
  repaymentIn('repaymentIn', 'Repayment Received', false),
  repaymentOut('repaymentOut', 'Repayment Paid', false),
  badDebtWriteOff('badDebtWriteOff', 'Forgiven Loan', true);

  const TransactionType(this.wireValue, this.label, this.defaultCountsTowardBudget);

  final String wireValue;
  final String label;
  final bool defaultCountsTowardBudget;

  static TransactionType fromWire(String? value) {
    for (final item in TransactionType.values) {
      if (item.wireValue == value) return item;
    }
    return TransactionType.expense;
  }
}

/// Entry type on a 1-on-1 debt ledger (`shared_loans` or `local_loans`).
enum LoanEntryType {
  /// Lender gave money (or paid a bill on behalf of) Borrower.
  loan('loan', 'Loan'),

  /// Borrower paid back money (partial or full) to Lender.
  repayment('repayment', 'Repayment'),

  /// Full 1-tap settlement clearing the current net balance.
  settlement('settlement', 'Settle Up');

  const LoanEntryType(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static LoanEntryType fromWire(String? value) {
    for (final item in LoanEntryType.values) {
      if (item.wireValue == value) return item;
    }
    return LoanEntryType.loan;
  }
}

/// Tracks how the NON-CREATOR participant of a synced 2-way loan handled
/// their own personal wallet/budget impact.
///
/// Example: Iftekhar logs "Lent ৳50 to Rakib".
/// - Iftekhar's chosen wallet (-৳50) updates immediately.
/// - Rakib's debt (`Debo ৳50`) updates immediately, AND `counterpartyResolution`
///   starts as `pending` so Rakib can 1-tap choose:
///   1) `walletApplied` -> "+৳50 into Rakib's Hand Cash / bKash"
///   2) `expenseLogged` -> "৳50 Tea & Snacks expense paid on Rakib's behalf (wallet unchanged, budget +৳50)"
///   3) `dismissed`     -> "Keep debt record only, leave wallets & budget unchanged"
enum CounterpartyResolution {
  notApplicable('not_applicable'),
  pending('pending'),
  walletApplied('wallet_applied'),
  expenseLogged('expense_logged'),
  dismissed('dismissed');

  const CounterpartyResolution(this.wireValue);

  final String wireValue;

  static CounterpartyResolution fromWire(String? value) {
    for (final item in CounterpartyResolution.values) {
      if (item.wireValue == value) return item;
    }
    return CounterpartyResolution.notApplicable;
  }
}
