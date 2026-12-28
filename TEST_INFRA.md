# HisabMate — E2E Test Infrastructure & 4-Tier Methodology (`TEST_INFRA.md`)

## 1. Test Philosophy (Opaque-Box, Requirement-Driven, Always Analyzable)

The **HisabMate** E2E suite in `test_e2e/` validates the complete user-facing product defined in `.agents/teamwork/ORIGINAL_REQUEST.md`, `PROJECT.md`, and `AGENTS.md` using a **strictly opaque-box, 4-tier methodology**:

1. **Public Entry Points Only**: Tests boot the real `HisabMateApp` inside a `ProviderScope` (plus pure public domain utilities `Money`, `LedgerCalculator`, `ReceiptFormatter`, `IdGenerator` where appropriate for exact integer `paisa` invariant checks) and interact through user-visible routes (`/dashboard`, `/lending`, `/lending/contact/:id`, `/wallets`, `/budget`, `/profile`, `/profile/scan-qr`, `/settings`, `/auth`, `/setup`, `/setup?rerun=true`), bottom navigation keys (`nav_home`, `nav_khata`, `nav_wallets`, `nav_budget`, `nav_profile`), tooltips, visible copy, form inputs, bottom sheets, and taps/drags.
2. **Zero Internal Coupling**: `test_e2e/` NEVER imports unreleased or private feature internals (such as `SetupWizardScreen`, `NeonSyncStore`, or `NeonAuthClient`) and NEVER writes `implements WalletRepository` (preventing breakage when M2 adds `saveInitialWallets`).
3. **Zero-Warning Static Analysis**: Because `analysis_options.yaml` analyzes `test_e2e/**`, every file in `test_e2e/` MUST pass `flutter analyze` with **0 errors, 0 warnings, and 0 infos** both before and after M2–M4 complete.
4. **Seven Engineering Laws Enforced**:
   - `package:material_ui/material_ui.dart` everywhere (NEVER `package:flutter/material.dart`).
   - Exact integer `paisa` arithmetic (`৳1 = 100 paisa`; zero floating-point money).
   - Smart Wallet Coupling (`loanOut`/`loanIn`/`repaymentIn`/`repaymentOut`/`income`/`transfer` MUST NOT inflate `Monthly Budget Spent`; ONLY `expense`, `transferFee`, and `badDebtWriteOff` count toward budget).
   - Strictly 1-on-1 contacts (synced app friends + offline contacts like Tong Mama; zero group/bill-splitting bloat).
   - Zero codegen; Dart 3 explicit collection types (`const <T>[]`, `const <String, Object>{}`); Riverpod 3.x patterns (no `.valueOrNull`, no `StateProvider`, `(_, _)` wildcards).
   - Zero secrets/credentials in test files or logs; `SharedPreferences.setMockInitialValues(<String, Object>{})` in every `setUp()`.

---

## 2. Feature Inventory Mapped to `ORIGINAL_REQUEST.md` & `PROJECT.md`

Every requirement from the user's original request and production upgrade request is covered across all 6 functional feature areas:

| Feature Area | Spec References | Core Contracts & Invariants Tested |
|---|---|---|
| **A. 5-Tab Navigation & Profile Settings Hub** | `ORIGINAL_REQUEST.md` ("in the nav bar a + profile, for all settings"); `PROJECT.md` Features #7, #8 & Contract §4 | 5-tab floating pill nav (`nav_home`, `nav_khata`, `nav_wallets`, `nav_budget`, `nav_profile` with tooltips `Home`, `Khata`, `Wallets`, `Budget`, `Profile`); `/profile` in-shell unified settings hub (Hostel ID/QR, Edit Profile & Payment Numbers, persisted Theme Mode `SegmentedButton`, Default Wallet selector, Budget & Cycle shortcut, Nightly Reminder toggle/time, Neon Sync Status / Demo CTA, Re-run Setup Wizard, Sign Out confirmation); `/settings` -> `/profile` & `/settings/scan-qr` -> `/profile/scan-qr` redirects; zero overflow at `320x640`, `360x800`, `840x900` Light & Dark. |
| **B. First-Time Setup Wizard & Onboarding Routing** | `ORIGINAL_REQUEST.md` ("First time setup wizard"); `PROJECT.md` Features #4, #9 & Contracts §3, §4 | 4-step Material 3 wizard at `/setup`: Step 1 Profile & Hostel Code -> Step 2 Wallets & Opening Balances (`paisa`, allowing `৳0`, optional custom wallet, default wallet) -> Step 3 Monthly Budget, Cycle Start Day & Nightly Reminder -> Step 4 Summary & Start Tracking (atomic setup); live un-onboarded user redirects to `/setup`; returning onboarded user skips `/setup` -> `/dashboard`; Demo Mode bypasses `/setup`; `?rerun=true` allows re-entry from Profile; `PopScope` back guard; `onboardingCompleted` persistence. |
| **C. Wallets, Cash-Out & Multi-Wallet Coupling** | `ORIGINAL_REQUEST.md` ("available money", "bkash / hand cash", "custom wallets & Cash-Out/Transfer support"); `PROJECT.md` Features #6, #10 | Pre-built `Hand Cash`, `bKash`, `Nagad` + custom wallet creation; `+ Allowance` (`countsTowardBudget: false`) & `+ Expense` (`countsTowardBudget: true`); `WalletSwapModule` & `WalletTransferSheet` with `1.85%` bKash / `1.25%` Nagad / `৳0 Fee` toggles, `MAX` odd-paisa math, exact debit `amount + fee` & credit `amount`, fee auto-logged in `fees_charges` (`countsTowardBudget: true`); `৳0` wallet initial no-overdraft guard; ledger filters. |
| **D. 1-on-1 Lending Khata & Smart Wallet Coupling** | `ORIGINAL_REQUEST.md` ("50/40 tk ... 10 small amount = 500tk", "who lended me money and vice versa", "2-Tap Quick-Log", "WhatsApp receipt"); `PROJECT.md` Features #6, #10 | `Pabo` / `Debo` / `Net Position` aggregation; 5 filter pills (`All`, `Pabo`, `Debo`, `Synced`, `Offline`), live search, pin/unpin; 2-Tap Instant Lend (`৳20`/`৳40`/`৳50`/`৳100`) + `UNDO` reversal; `QuickLogSheet` Loan/Repayment/Expense modes + empty-contact guard; adding synced friends (code/phone/QR) & offline contacts (`Tong Mama`); partial & full Settle-Up into any wallet; 3-way Counterparty Resolution (`walletApplied`, `expenseLogged`, `dismissed`); Dispute flagging & soft-delete; WhatsApp/Messenger itemized receipt copy. |
| **E. Monthly Budget & Daily Safe-to-Spend** | `ORIGINAL_REQUEST.md` ("budget", "where i used how much money", "Daily Safe-to-Spend", "Optional Category Limits"); `PROJECT.md` Features #6, #10 | `BudgetAnalyticsHeroCard` (`Cycle Spent`, `Monthly Cap`, `Remaining`, `'Loans excluded'`), `SafeToSpendGauge` (`Safe Today` integer division), `WeeklyCapsuleBarChart` (`weekly_bar_0..6`), 8 hostel `Category Spending Mix` cards (`category_card_*`), `BudgetPlanEditorSheet` (monthly cap, cycle reset day 1–28, optional category sub-limits, clear sub-limit), over-budget / over-pace indicators, loans strictly excluded from budget spent, loading/error/empty-budget CTA states. |
| **F. Auth, Demo/Live Mode Switching & Neon Readiness** | `ORIGINAL_REQUEST.md` ("make the app production ready", "Connect db, auth, etc (neon)"); `PROJECT.md` Features #5, #6, #8, #10 | Unauthenticated live mode redirects `/dashboard` -> `/auth`; Email/Password Sign In & Register form validation; live sign-up -> onboarding flow; `Try Instant Hostel Demo Mode` switch with `DEMO` badge (`env.isDemoMode || demoOverride`); `AuthScreen` Neon production copy (no stale Firebase Spark claims in M3+); Sign Out confirmation & return to `/auth` in live mode; `QrScanScreen` self-QR rejection & directory linking. |

---

## 3. Test Architecture & Runner Commands

### Directory Layout
```text
test_e2e/
├── helpers/
│   └── e2e_test_harness.dart             # Opaque-box app bootstrap, viewport/error capture, nav & scroll helpers
├── tier1_feature_coverage_test.dart      # Tier 1: Isolated happy-path feature coverage (>= 5 tests per feature area)
├── tier2_boundary_corner_test.dart       # Tier 2: Boundary, negative, layout overflow & routing guard tests (>= 5 per area)
├── tier3_cross_feature_test.dart         # Tier 3: Pairwise cross-feature interaction & invariant tests
└── tier4_real_world_scenarios_test.dart  # Tier 4: Full multi-step hostel student lifecycle workloads (>= 6 scenarios)
```

### Runner Commands
- **Static Analysis (MUST exit 0 with 0 issues at all times)**:
  ```bash
  flutter analyze
  flutter analyze test_e2e/
  ```
- **Run Complete E2E Suite (executed in Final Milestone M5 after M1–M4 land)**:
  ```bash
  flutter test test_e2e/
  ```
- **Run Individual Tiers**:
  ```bash
  flutter test test_e2e/tier1_feature_coverage_test.dart
  flutter test test_e2e/tier2_boundary_corner_test.dart
  flutter test test_e2e/tier3_cross_feature_test.dart
  flutter test test_e2e/tier4_real_world_scenarios_test.dart
  ```
- **Pre-M2–M4 Parallel Execution Note**: While the Implementation Track builds M1–M4 in parallel, E2E tests covering already-implemented features pass immediately, whereas E2E tests verifying not-yet-implemented M2–M4 contracts (e.g., 5th `nav_profile` tab, `/settings` -> `/profile` redirect, `/setup` wizard, persisted theme, `৳0` swap no-initial-overdraft, `QuickLogSheet` empty-contact guard, `DEMO` badge with `demoOverride`, Neon copy) fail cleanly on real behavioral assertions while compiling with **0 analyzer issues**. Zero tests are skipped, disabled, or placeholder.

---

## 4. Tier 4 Real-World Hostel Student Lifecycle Scenarios

`test_e2e/tier4_real_world_scenarios_test.dart` exercises **6 comprehensive end-to-end hostel student workloads**:

1. **Scenario 1 — New Hostel Student Onboarding to First Day Ledger**: Sign up in live mode -> complete all 4 steps of First-Time Setup Wizard (custom profile, opening balances for Cash/bKash/Nagad + optional custom wallet, monthly budget & cycle day, nightly reminder) -> verify Dashboard, Wallets, Budget, and Profile reflect setup data -> persist across simulated restart without re-showing wizard.
2. **Scenario 2 — The "10 Small Loans = ৳500" Hostel Roommate Journey**: Starting from a fresh or linked roommate ledger, log repeated `৳40`/`৳50`/`৳60` micro-loans via 2-Tap Instant Lend & Quick Log across `Hand Cash` and `bKash` -> verify exact net `Pabo` accumulation (`৳500`), zero Monthly Budget inflation, generate WhatsApp itemized receipt containing `HisabMate Ledger Summary` & sender's bKash number, and copy receipt cleanly.
3. **Scenario 3 — Cross-Wallet Partial Settle-Up, bKash Cash-Out Fee & Counterparty Resolution**: Receive partial repayment from Rakib into `Hand Cash` (for loans lent via `bKash`), execute a `bKash -> Hand Cash` Cash-Out with `1.85%` fee, resolve Tanvir's pending `৳50` Tong tea loan via `expenseLogged`, and verify exact integer `paisa` reconciliation across every wallet, `Pabo`/`Debo` balance, and `Monthly Budget Spent` (only fee + logged expense count!).
4. **Scenario 4 — Monthly Hostel Budget Management Across Categories & Cycle Reset**: Update monthly cap & category sub-limits in `BudgetPlanEditorSheet`, log expenses across `Meal & Dining`, `Tea & Snacks (Tong)`, and `Rickshaw & Transport`, inspect `Safe Today` allowance & `WeeklyCapsuleBarChart` bars, trigger category overspend badge, and verify loans remain strictly excluded.
5. **Scenario 5 — Unified Profile Hub Customization, Re-Run Setup Wizard & Persistence**: Switch theme via Profile's persisted Theme Mode `SegmentedButton`, change Default Wallet to `bKash`, edit display name & receipt numbers, toggle Nightly 10 PM Reminder, launch `Re-run Setup Wizard` (`/setup?rerun=true`) to revise budget & balances, and verify changes propagate to Dashboard, Quick Log, and Wallets.
6. **Scenario 6 — Ultra-Narrow (`320x640`) Dark-Mode Multi-Tab & Auth/Demo Stress Tour**: Under `320x640` narrow screen and Dark theme, run live unauthenticated redirect -> enter Demo Mode (verifying `DEMO` badge) -> traverse all 5 bottom navigation tabs (`Home`, `Khata`, `Wallets`, `Budget`, `Profile`), open & close `QuickLogSheet`, add an offline contact (`Tong Mama` / canteen) + log & dispute/soft-delete an entry -> Sign Out back to `/auth`, asserting **0 `FlutterError` / `RenderFlex` overflows** throughout.

---

## 5. Coverage Thresholds & Quality Bar

| Tier | File | Minimum Target | Enforcement |
|---|---|---:|---|
| **Tier 1** | `test_e2e/tier1_feature_coverage_test.dart` | >= 30 tests (>= 5 per each of 6 feature areas) | Isolated happy paths, deterministic setup, exact integer `paisa` & UI assertions |
| **Tier 2** | `test_e2e/tier2_boundary_corner_test.dart` | >= 30 tests (>= 5 per each of 6 feature areas) | Narrow viewports (`320x640`, `360x800`), `৳0`/negative/invalid inputs, empty states, routing guards, rounding |
| **Tier 3** | `test_e2e/tier3_cross_feature_test.dart` | >= 12 tests | Pairwise feature coupling: Setup<->Tabs, Profile<->QuickLog/Dashboard, Loans<->Wallets<->Budget, Counterparty 3-way resolution, Re-run Setup, Demo<->Auth |
| **Tier 4** | `test_e2e/tier4_real_world_scenarios_test.dart` | >= 6 scenarios | Full end-to-end multi-screen hostel lifecycle journeys |
| **Total** | `test_e2e/` | **>= 78 opaque-box E2E tests** | **0 skipped**, **0 placeholders**, **0 `flutter analyze` issues**, **100% deterministic** |
