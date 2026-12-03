## 2026-12-01T15:42:40Z

You are `explorer_survey_2` (`teamwork_preview_explorer`), dispatched by Project Orchestrator (`fa925a189d507c4361e9038e51f24304`) for Step 0 Survey of the HisabMate foundation layer.

### Identity & Paths
- **Identity**: `explorer_survey_2`
- **Working directory**: `/home/antigravity/iftekhar-codemaster/budget`
- **Your state folder**: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_2`
- **Original Request file (MUST READ FIRST)**: `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md`
- **Parent conversation ID**: `fa925a189d507c4361e9038e51f24304`

### Objective
Read `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/ORIGINAL_REQUEST.md` FIRST, plus `AGENTS.md` and `docs/tasks/TASK_01_FIREBASE_REPOSITORIES.md`. Then thoroughly explore the entire foundation layer:
1. `lib/core/**` (utilities, theme, constants, presets, categories, money, id generator, receipt formatter — everything except `router`/`notifications` if covered briefly)
2. `lib/domain/**` (all enums, models, `toMap`/`fromMap`/`copyWith` shapes, repository interfaces, and `LedgerCalculator`)
3. `lib/data/**` (`lib/data/mock/**`, `lib/data/firebase/**`, `lib/data/providers/**`)
4. `test/**` (all existing test files and test helpers)

### Output Requirements
Write a detailed, file-and-line-cited survey report to `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_2/handoff.md` containing:
1. **Exact Domain & Core API Surface**: Exact class/enum names, fields, and method signatures across `Money`, `IdGenerator`, `ReceiptFormatter`, `DefaultCategories`, `QuickPresets`, `AppColors`, `AppTheme`, `LedgerCalculator`, and all domain models (`AppUser`, `Wallet`, `WalletTransaction`, `ContactPerson`, `LoanEntry`, `BudgetPlan`, `BudgetStatus`, `DebtSummary`, etc.).
2. **Exact Repository Contracts & Mock Reference Behavior**: Full method signatures of all 5 repository interfaces (`AuthRepository`, `WalletRepository`, `ContactRepository`, `LoanRepository`, `BudgetRepository`) and exact behavioral reference from `InMemoryHostelStore` (including seeded 6-roommate data like Rakib's `৳500` Pabo, `resolveCounterpartyImpact`, `recordLoan`, `recordRepayment`, `transferBetweenWallets`, `softDeleteEntry`, `flagDispute`).
3. **Current State of `lib/data/firebase/` & `repository_providers.dart`**: What files/stubs currently exist, all Riverpod providers exposed by `repository_providers.dart` (names, types, `BackendMode` switching), and exact gap analysis for `TASK_01`.
4. **Test Layout & Flutter Environment**: Existing tests in `test/**` and where `/opt/flutter/bin/flutter` is located (read-only check; do not modify working tree).

### Scope Boundaries
- Read-only exploration ONLY. Do NOT modify any repository files outside `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_2`.
- Maintain `DISPATCH.md`, `BRIEFING.md`, `progress.md`, and `handoff.md` in `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/explorer_survey_2`.
- When finished, send a concise `send_message` to `fa925a189d507c4361e9038e51f24304` referencing your `handoff.md` path.
