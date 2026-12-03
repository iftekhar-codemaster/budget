# TASK 05 — Monthly Hostel Budget, Cycle Day & Category Analytics

- **Recommended Agent**: **Carbon** (data visualization via `CustomPainter`, progress gauges, & category limit editors)
- **Owned Write Paths**:
  - `lib/features/budget/**`
  - `test/features/budget_test.dart`
- **Forbidden Paths**: `lib/domain/**`, `lib/data/**`, and any other `lib/features/*` folder.

---

## Objective
Build a motivating, crystal-clear hostel student budget planner in `lib/features/budget/` centered on **"How much can I safely spend today without running broke before month-end?"**

## Must-Follow Rules
- Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`).
- Do **NOT** add third-party chart packages — build a crisp, lightweight `CustomPainter` donut/bar visualization using zero external dependencies.
- Consume `budgetStatusProvider`, `activeBudgetStreamProvider`, `budgetRepositoryProvider`, `authRepositoryProvider`, and `DefaultCategories`.

## Deliverables Checklist
1. **Daily Safe-to-Spend Hero Gauge (`widgets/safe_to_spend_gauge.dart`)**:
   - Circular/arc `CustomPainter` gauge displaying:
     - `Safe Today`: `Money.format(status.safeToSpendTodayPaisa)`
     - `Spent Today`: `Money.format(status.spentTodayPaisa)` (turn amber/coral if `spentToday > safeToSpendToday`!)
     - `Remaining Cycle Allowance` & `Remaining Days`.
2. **Budget Cycle & Category Sub-Limit Editor Sheet (`widgets/budget_plan_editor_sheet.dart`)**:
   - Edit overall monthly cap (`totalLimitPaisa`).
   - Edit `budgetCycleStartDay` (`1..28`, e.g., `5`th of month when allowance comes from home — updates user profile via `authRepository.updateProfile` and recalculates `LedgerCalculator.activeCycleWindow`).
   - Set or clear optional per-category sub-limits (`Meal & Dining`, `Tea & Snacks`, `Rickshaw`, `Mobile & Internet`, `Study & Photocopy`, etc.).
3. **Category Breakdown & Visual Donut/Bar Chart**:
   - Proportionate visual breakdown of where money went this cycle (`status.categorySpentPaisa`) + progress bars for categories with sub-limits (highlighting overspent categories in `AppColors.deboCoral`).
4. **Widget Tests**:
   - Create `test/features/budget_test.dart` testing monthly cap updates, category sub-limit progress warnings, and verifying loans never appear in category spending.
   - Verify `flutter analyze && flutter test` exits `0`.
