# TASK 03 — 1-on-1 Khata, Counterparty Wallet Prompt, Partial Settle-Up & WhatsApp Receipt

- **Recommended Agent**: **Neon** (stateful 2-way ledger flows, partial/cross-wallet settlement, & dispute workflows)
- **Owned Write Paths**:
  - `lib/features/lending/**`
  - `test/features/lending_test.dart`
- **Forbidden Paths**: `lib/domain/**`, `lib/data/**`, and any other `lib/features/*` folder.

---

## Objective
Build the complete 1-on-1 Hostel Debt Khata (`lib/features/lending/`) solving the *"10 small ৳50 loans = ৳500"* problem with zero awkwardness between roommates.

## Must-Follow Rules
- Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`).
- Strictly **1-on-1 contacts only** (synced app roommates + offline contacts like Tong Mama). Do NOT add group rooms or bill-splitting.
- Use `LedgerCalculator`, `ReceiptFormatter`, `Money`, `loanRepositoryProvider`, `contactRepositoryProvider`, and `walletsStreamProvider`.

## Deliverables Checklist
1. **Filterable Khata Overview (`lending_screen.dart`)**:
   - Summary header bar showing `Total Pabo`, `Total Debo`, and `Net Position`.
   - Filter chips: `All`, `Pabo (Owes Me)`, `Debo (I Owe)`, `Synced Friends`, `Offline Contacts` + live search bar by contact name/code.
   - Pin/Unpin star toggle (`contactRepository.togglePin`) right on each contact tile.
2. **Interactive Counterparty Resolution Sheet (`widgets/counterparty_resolution_card.dart`)**:
   - Upgrade the pending synced entry prompt so the user can pick **which exact wallet** (`Hand Cash`, `bKash`, `Nagad`, etc.) received/paid the money OR **which exact expense category** (`Tea & Snacks`, `Meal & Dining`, `Rickshaw`, etc.) to log when a roommate paid a bill on their behalf!
3. **Rich `ContactLedgerScreen` (`contact_ledger_screen.dart`)**:
   - Itemized chronological timeline showing every `৳40` / `৳50` entry, wallet badge, sync status (`Synced` vs `Local`), and `Disputed` warning badge if `entry.isDisputed`.
   - **Partial OR Full Settle-Up Bottom Sheet**:
     - Pre-fills the exact `abs(netBalancePaisa)` for 1-tap full settlement, OR allows typing any partial amount (e.g., paying `৳200` out of `৳500`) into **ANY chosen wallet** (e.g., lent via `bKash`, settled in `Hand Cash`!).
   - **Long-Press / Overflow Actions per Entry**:
     - `Flag Mistake / Dispute` (`loanRepository.flagDispute` with short reason)
     - `Delete Entry` (`loanRepository.softDeleteEntry` with confirmation)
   - **WhatsApp / Messenger Receipt Preview Modal**:
     - Preview the exact itemized string from `ReceiptFormatter.buildContactLedgerMessage(...)` in a clean receipt card with `Copy Text` and `Share via WhatsApp / Apps` (`SharePlus.instance.share`) buttons!
4. **Widget Tests**:
   - Create `test/features/lending_test.dart` covering partial repayment (`৳500 -> ৳300`), Counterparty Resolution wallet/category selection, and dispute flagging.
   - Verify `flutter analyze && flutter test` exits `0`.
