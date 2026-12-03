# TASK 02 — Sub-3-Second 2-Tap Quick-Log & Home Dashboard Polish

- **Recommended Agent**: **Carbon** (high-speed interactive UI, micro-animations, & ergonomic hostel UX)
- **Owned Write Paths**:
  - `lib/features/dashboard/**`
  - `lib/features/shell/app_shell_screen.dart`
  - `test/features/dashboard_test.dart`
- **Forbidden Paths**: `lib/domain/**`, `lib/data/**`, and any other `lib/features/*` folder.

---

## Objective
Upgrade the Home Dashboard & Quick-Log Bottom Sheet so logging a `৳40` tea loan or `৳50` rickshaw expense takes **under 3 seconds (2 taps)** in a dark hostel room or bright outdoor tea stall.

## Must-Follow Rules
- Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`).
- Consume `totalAvailableBalanceProvider`, `walletsStreamProvider`, `debtSummaryProvider`, `budgetStatusProvider`, `pinnedContactsProvider`, and `transactionsStreamProvider` from `lib/data/providers/repository_providers.dart`.
- Use `Money` (`lib/core/utils/money.dart`) for all formatting and parsing.

## Deliverables Checklist
1. **Effective Net Worth vs Cash-on-Hand Hero Widget** (`lib/features/dashboard/presentation/widgets/net_worth_hero_card.dart`):
   - Prominently display **Available Now** (`Cash + bKash + Nagad`), horizontal mini-pills for each individual wallet's balance & brand color (`AppColors.bkashPink`, `AppColors.nagadOrange`, `AppColors.handCashEmerald`), AND **Effective Money** (`Available + Pabo - Debo`).
2. **2-Tap Quick-Log Bar on Home** (`lib/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart`):
   - Top row of selectable preset amount chips (`৳20`, `৳30`, `৳40`, `৳50`, `৳100` from `QuickPresets.microAmountsPaisa`, defaulting to `৳50`) + quick wallet pill toggle (`Hand Cash` vs `bKash`).
   - Tapping a pinned roommate's avatar card immediately logs `"Lent <selectedPreset> to <Roommate>"` from the selected wallet and shows a `SnackBar` with an **UNDO** action (calling `loanRepository.softDeleteEntry` if tapped within 4 seconds!).
3. **Polished Quick-Log Modal Sheet** (`lib/features/shell/app_shell_screen.dart`):
   - Support 3 clean modes: `1-on-1 Loan`, `My Expense`, and `Repayment`.
   - Include quick hostel note chips (`"Tong tea"`, `"Rickshaw"`, `"Photocopy"`, `"Meal"`, `"Recharge"`) so the user doesn't even have to type!
4. **Unified Recent Hostel Activity Feed**:
   - Show the latest 8 combined personal expenses & 1-on-1 loans on the bottom of `DashboardScreen` with semantic badges.
5. **Widget Tests**:
   - Create `test/features/dashboard_test.dart` testing 2-tap roommate lending (`৳50` increases Rakib's `Pabo` from `৳500` to `৳550`!) and Undo behavior.
   - Verify `flutter analyze && flutter test` exits `0`.
