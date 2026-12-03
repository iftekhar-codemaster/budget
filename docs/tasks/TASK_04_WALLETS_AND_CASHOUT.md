# TASK 04 — Branded Wallets (`Cash` / `bKash` / `Nagad`) & Cash-Out Fee Engine

- **Recommended Agent**: **Carbon** (fintech wallet cards, reactive fee calculator sheet, & ledger filtering)
- **Owned Write Paths**:
  - `lib/features/wallets/**`
  - `test/features/wallets_test.dart`
- **Forbidden Paths**: `lib/domain/**`, `lib/data/**`, and any other `lib/features/*` folder.

---

## Objective
Turn `lib/features/wallets/` into a sleek fintech wallet manager tailored for Bangladeshi hostel students juggling `Hand Cash`, `bKash`, `Nagad`, and custom savings pockets.

## Must-Follow Rules
- Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`).
- Use `Money`, `QuickPresets.suggestedBkashCashOutRate` (`1.85%`), `QuickPresets.suggestedNagadCashOutRate` (`1.25%`), and `walletRepositoryProvider`.

## Deliverables Checklist
1. **Branded Fintech Wallet Cards (`widgets/wallet_brand_card.dart`)**:
   - Distinct visual styling using `AppColors.bkashPink`, `AppColors.nagadOrange`, `AppColors.handCashEmerald`, and custom colors.
   - Quick action buttons on each card: `+ Expense`, `+ Allowance/Income`, and `Cash-Out / Transfer`.
   - `+ Create Custom Wallet` modal (`walletRepository.createCustomWallet`, e.g., `"Tuition Savings"`, `"DBBL Bank"` with initial balance).
2. **Smart Cash-Out & Wallet Transfer Bottom Sheet (`widgets/wallet_transfer_sheet.dart`)**:
   - Allow choosing **ANY** `From Wallet` and **ANY** `To Wallet` (preventing identical source & destination).
   - When `From Wallet` is `bKash` and `To Wallet` is `Hand Cash`, auto-suggest the `1.85%` Cash-Out fee (`৳18.50` per `৳1,000`); when `Nagad -> Hand Cash`, auto-suggest `1.25%`; allow `৳0` fee toggle (e.g., Send Money / ATM free withdrawal) or custom fee edit.
   - Live summary preview before confirming:
     - `"Deduct from bKash: ৳1,018.50"`
     - `"Add to Hand Cash: +৳1,000"`
     - `"Logged in Budget (Fees): ৳18.50"`
3. **Filterable Wallet Ledger**:
   - Filter recent `WalletTransaction` items by wallet (`All`, `Hand Cash`, `bKash`, `Nagad`) and type (`Expenses`, `Income`, `Loans`, `Transfers`).
4. **Widget Tests**:
   - Create `test/features/wallets_test.dart` verifying custom wallet creation and bKash -> Hand Cash transfer math in the UI.
   - Verify `flutter analyze && flutter test` exits `0`.
