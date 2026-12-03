# Multi-Agent Orchestration Guide (Carbon & Neon)

This repository is pre-scaffolded with a compiled, unit-tested domain core (`Money`, `LedgerCalculator`, `ReceiptFormatter`, all 5 repository contracts, `InMemoryHostelStore` with 6-roommate seed data, Material 3 themes, and `GoRouter`).

Every feature slice is isolated so you can dispatch **Carbon** and **Neon** in parallel **with zero Git merge conflicts**.

---

## 1. Execution Dependency Graph & Wave Schedule

```text
                 [Foundation Core — ALREADY COMPLETE & TESTED]
                  lib/core/ + lib/domain/ + lib/data/mock/
                                      │
        ┌───────────────────┬─────────┴─────────┬───────────────────┐
        ▼                   ▼                   ▼                   ▼
   [TASK_01]           [TASK_02]           [TASK_03]           [TASK_04]
 Firebase Live      2-Tap Quick-Log     1-on-1 Khata &      Wallets & bKash
  Repositories       & Home Polish      Settle-Up Flow      Cash-Out Engine
  (Best: Neon)      (Best: Carbon)       (Best: Neon)       (Best: Carbon)
        │
        ├───────────────────┐
        ▼                   ▼
   [TASK_05]           [TASK_06]
Monthly Budget &    Auth Gate, QR Scan
Category Charts    & 10 PM Notification
 (Best: Carbon)       (Best: Neon)
```

### Recommended Agent Assignment
- **Neon** (strongest on multi-step state flows, async streams, & platform SDKs):
  - **`TASK_01`**: Live Firestore + Auth repositories (`lib/data/firebase/`)
  - **`TASK_03`**: 1-on-1 Lending Khata, Counterparty Wallet/Expense resolution modal, Partial Settle-Up, Dispute & WhatsApp Receipt card (`lib/features/lending/`)
  - **`TASK_06`**: Auth Onboarding Gate, Camera QR Scanner + ShortCode linking, & `flutter_local_notifications` 10:00 PM scheduler (`lib/features/auth/` + `lib/core/notifications/`)
- **Carbon** (fast, crisp UI components, forms, calculators, & charts):
  - **`TASK_02`**: Sub-3-second 2-Tap Quick-Log Bar/Sheet + Home Dashboard Hero & Undo Toast (`lib/features/dashboard/` + `lib/features/shell/`)
  - **`TASK_04`**: Branded Wallets (`Hand Cash`, `bKash`, `Nagad`, Custom) + Interactive Cash-Out Fee Calculator & Ledger Filters (`lib/features/wallets/`)
  - **`TASK_05`**: Monthly Budget Planner, Custom Cycle Start Day, Safe-to-Spend Gauge & CustomPainter Category Chart (`lib/features/budget/`)

---

## 2. File Ownership Matrix (Conflict-Free Guarantee)

| Task | Owned Write Paths | Forbidden Paths | Dedicated Test Path |
|---|---|---|---|
| **`TASK_01`** | `lib/data/firebase/**`, `lib/data/providers/repository_providers.dart` | `lib/features/**`, `lib/domain/**` | `test/data/firebase_mapping_test.dart` |
| **`TASK_02`** | `lib/features/dashboard/**`, `lib/features/shell/app_shell_screen.dart` | Other `lib/features/**`, `lib/domain/**`, `lib/data/**` | `test/features/dashboard_test.dart` |
| **`TASK_03`** | `lib/features/lending/**` | Other `lib/features/**`, `lib/domain/**`, `lib/data/**` | `test/features/lending_test.dart` |
| **`TASK_04`** | `lib/features/wallets/**` | Other `lib/features/**`, `lib/domain/**`, `lib/data/**` | `test/features/wallets_test.dart` |
| **`TASK_05`** | `lib/features/budget/**` | Other `lib/features/**`, `lib/domain/**`, `lib/data/**` | `test/features/budget_test.dart` |
| **`TASK_06`** | `lib/features/auth/**`, `lib/core/notifications/**`, `lib/core/router/app_router.dart` | Other `lib/features/**`, `lib/domain/**` | `test/features/auth_settings_test.dart` |

---

## 3. Ready-to-Paste Agent Dispatch Prompt Template

Copy and paste the prompt below into **Carbon** or **Neon**, replacing `<TASK_FILE>` with one of `TASK_01` through `TASK_06`:

```text
Read `AGENTS.md`, `docs/ARCHITECTURE.md`, and `docs/tasks/<TASK_FILE>.md` first.
Implement every requirement in `docs/tasks/<TASK_FILE>.md` strictly within your Owned Write Paths.
Follow all 7 laws in `AGENTS.md` (zero build_runner, integer paisa via `Money`, Smart Wallet Coupling via `LedgerCalculator` and existing repository contracts, Riverpod 3 pattern matching).
Write widget/unit tests in your assigned test file, then run `flutter analyze && flutter test` until there are 0 analyzer issues and 100% passing tests.
```
