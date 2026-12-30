# AGENTS.md — HisabMate Multi-Agent Engineering Constitution

> **Navigation Rule:** Use the Repository Map below to open files directly. Do NOT run full directory scans (`ls`/`find`) unless a file is missing. For deep workflows, read the matching skill in `.agents/skills/<feature>/SKILL.md`.

Welcome, Agent (**Carbon**, **Neon**, or peer coding agent). Read this file completely before modifying any code in this repository.

## 1. Product Mission
**HisabMate** solves a classic hostel student problem:
> Roommates and hostel friends borrow small amounts (`৳40` for tea/tong, `৳50` for rickshaw/photocopy) and everyone forgets because each loan is tiny — yet **10 small loans = `৳500`**.

HisabMate tracks **1-on-1 micro-loans (`Pabo` / `Debo`)**, **multi-wallet balances (`Hand Cash`, `bKash`, `Nagad`, Custom)**, and **monthly hostel budgets ("Safe to Spend Today" + category breakdown)** in one ultra-fast offline-first Flutter app backed by the **100% Free Firebase Spark Tier**.

---

## 2. Seven Non-Negotiable Laws (Read Carefully!)

1. **ZERO Code Generation & Flutter 3.50 `material_ui` Import Law**
   - Do **NOT** add `build_runner`, `freezed`, `json_serializable`, or `riverpod_generator`.
   - **CRITICAL FLUTTER 3.50 SDK RULE**: Always import `package:material_ui/material_ui.dart` instead of `package:flutter/material.dart` (which is deprecated in Flutter 3.47+ / 3.50).
   - All models in `lib/domain/models/` are pure immutable Dart classes with `copyWith`, `toMap`, and `fromMap`.
   - Use standard **Riverpod 3.x** (`Provider`, `StreamProvider`, `Notifier`, `NotifierProvider`) and Dart 3 pattern matching (`switch (asyncVal) { AsyncData(:final value) => value, _ => const <MyType>[] }`). Always annotate empty fallback lists explicitly (`const <MyType>[]`, never `const []`) and never use deprecated `.valueOrNull` or legacy `StateProvider`.

2. **Exact Integer `paisa` Money Law (No Floating-Point Money)**
   - Never store BDT amounts as `double` in models, state, or Firestore.
   - Store all amounts as integer **`paisa`** (`৳1 = 100 paisa`, so `৳50 = 5000`, `৳18.50 = 1850`).
   - Always parse & format through [`Money`](lib/core/utils/money.dart) (`Money.fromTaka`, `Money.tryParseInputToPaisa`, `Money.format`).

3. **Smart Wallet Coupling Law (Loans != Personal Budget Spending)**
   - Lending `৳50` from `bKash` immediately deducts `5000` paisa from `bKash` (`Available Money` goes down) and adds `+5000` paisa to `Pabo` (`Receivable`), **WITHOUT** increasing `Monthly Budget Spent` (`countsTowardBudget: false`).
   - Repayments can settle into **any** wallet (e.g., lent via `bKash`, repaid into `Hand Cash`).
   - Only `TransactionType.expense`, `TransactionType.transferFee` (e.g., bKash Cash-Out fee), and `TransactionType.badDebtWriteOff` set `countsTowardBudget: true`.
   - When a synced roommate creates a `/shared_loans` entry, the other roommate's debt (`Pabo`/`Debo`) updates **immediately**, while `counterpartyResolution: 'pending'` prompts them with a 1-tap choice:
     - `walletApplied` (adjust my Cash/bKash wallet, `countsTowardBudget: false`)
     - `expenseLogged` (friend paid a bill like Tong tea for me -> log personal expense `countsTowardBudget: true`, leave wallet untouched)
     - `dismissed` (keep debt record only)

4. **Production Neon Backend & Free-Tier Auth Law**
   - Production runs on **Neon Postgres 18** + **Hono Functions** (`neon.ts`, `backend/src/`) + **Managed Better Auth** (with **Hostel Demo Mode** fallback; `lib/data/firebase/` is a legacy/optional adapter).
   - **NO paid SMS OTP** (use **Google Sign-In** via `google_oauth.ts` + **Email/Password**).
   - All shared 1-on-1 queries enforce participant-level authorization server-side; `DELETE /v1/contacts/:id` removes `public.connections` for synced links and cascades `local_loans` for offline contacts.

5. **Strictly 1-on-1 Contacts Scope (No Bloat)**
   - Support **Synced 1-on-1 App Friends** (`linkedUid != null`) AND **Offline Local Contacts** (`linkedUid == null`, e.g., "Tong Mama").
   - Do **NOT** build room groups, multi-person bill splitting, or hostel mess/meal-rate calculators.

6. **Strict File Ownership for Parallel Agents**
   - Each task in [`docs/tasks/`](docs/tasks/) specifies **Exact Owned Paths** and **Read-Only Paths**.
   - Never modify `lib/domain/` or another feature's folder unless your task file explicitly authorizes it. Always compute balances via [`LedgerCalculator`](lib/domain/services/ledger_calculator.dart).

7. **Mandatory Verification Gate**
   - Before finishing your task, run:
     ```bash
     flutter analyze && flutter test
     ```
   - Both commands **MUST** exit `0` with zero warnings/infos and 100% passing tests (add unit/widget tests in your task's own test file `test/features/<feature>_test.dart`).

---

## 3. Repository Map (Exact Paths)

### Entry & Routing
- `lib/main.dart`, `lib/app.dart`, `lib/core/router/app_router.dart`

### Config, Theme & Core Services
- Config: `lib/core/config/app_build_info.dart`, `lib/core/config/app_environment.dart`, `lib/core/config/neon_config.dart`
- Theme: `lib/core/theme/app_colors.dart`, `lib/core/theme/app_motion.dart`, `lib/core/theme/app_theme.dart`
- Constants: `lib/core/constants/default_categories.dart`, `lib/core/constants/legal_documents.dart`, `lib/core/constants/quick_presets.dart`
- Utils: `lib/core/utils/money.dart`, `lib/core/utils/id_generator.dart`, `lib/core/utils/receipt_formatter.dart`, `lib/core/utils/external_url_launcher.dart`
- Services: `lib/core/notifications/reminder_service.dart`, `lib/core/services/app_update_service.dart`
- Shared Widgets: `lib/core/widgets/animated_primitives.dart`, `lib/core/widgets/app_toast.dart`, `lib/core/widgets/counterparty_resolution_card.dart`, `lib/core/widgets/hisab_mate_logo.dart`, `lib/core/widgets/quick_log_sheet.dart`

### Domain (Enums, Models, Interfaces & Engine)
- Enums: `lib/domain/enums/ledger_enums.dart`
- Models: `lib/domain/models/app_user.dart`, `lib/domain/models/wallet.dart`, `lib/domain/models/wallet_transaction.dart`, `lib/domain/models/contact_person.dart`, `lib/domain/models/loan_entry.dart`, `lib/domain/models/budget_plan.dart`
- Repositories: `lib/domain/repositories/auth_repository.dart`, `lib/domain/repositories/wallet_repository.dart`, `lib/domain/repositories/contact_repository.dart`, `lib/domain/repositories/loan_repository.dart`, `lib/domain/repositories/budget_repository.dart`
- Engine: `lib/domain/services/ledger_calculator.dart`

### Data Layer & Riverpod Providers
- Providers / DI: `lib/data/providers/repository_providers.dart`
- Neon (Live + Offline Queue): `lib/data/neon/neon_sync_store.dart`, `lib/data/neon/neon_api_client.dart`, `lib/data/neon/neon_auth_client.dart`
- Mock / Demo: `lib/data/mock/in_memory_repositories.dart`, `lib/data/mock/hostel_seed_data.dart`
- Firebase: `lib/data/firebase/firestore_auth_repository.dart`, `lib/data/firebase/firestore_wallet_repository.dart`, `lib/data/firebase/firestore_contact_repository.dart`, `lib/data/firebase/firestore_loan_repository.dart`, `lib/data/firebase/firestore_budget_repository.dart`

### Feature Screens & Widgets
- Shell & Onboarding: `lib/features/shell/app_shell_screen.dart`, `lib/features/shell/splash_loading_screen.dart`, `lib/features/onboarding/presentation/setup_wizard_screen.dart`
- Dashboard: `lib/features/dashboard/presentation/dashboard_screen.dart`, `lib/features/dashboard/presentation/widgets/net_worth_hero_card.dart`, `lib/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart`
- Khata / Lending: `lib/features/lending/presentation/lending_screen.dart`, `lib/features/lending/presentation/contact_ledger_screen.dart`, `lib/features/lending/presentation/widgets/contact_editor_sheet.dart`, `lib/features/lending/presentation/widgets/counterparty_resolution_card.dart`
- Wallets: `lib/features/wallets/presentation/wallets_screen.dart`, `lib/features/wallets/presentation/widgets/wallet_brand_card.dart`, `lib/features/wallets/presentation/widgets/wallet_swap_module.dart`, `lib/features/wallets/presentation/widgets/wallet_transfer_sheet.dart`
- Budget: `lib/features/budget/presentation/budget_screen.dart`, `lib/features/budget/presentation/widgets/budget_analytics_hero_card.dart`, `lib/features/budget/presentation/widgets/budget_plan_editor_sheet.dart`, `lib/features/budget/presentation/widgets/safe_to_spend_gauge.dart`, `lib/features/budget/presentation/widgets/weekly_capsule_bar_chart.dart`
- Auth, Profile & About: `lib/features/auth/presentation/auth_screen.dart`, `lib/features/auth/presentation/profile_settings_screen.dart`, `lib/features/auth/presentation/qr_scan_screen.dart`, `lib/features/auth/presentation/widgets/auth_visuals.dart`, `lib/features/about/presentation/about_screen.dart`, `lib/features/about/presentation/legal_document_screen.dart`

### Neon Backend (Hono + Postgres 18)
- Config: `neon.ts`
- Core: `backend/src/index.ts`, `backend/src/app.ts`, `backend/src/auth.ts`, `backend/src/db.ts`, `backend/src/errors.ts`, `backend/src/migrate.ts`, `backend/src/serializers.ts`
- Routes: `backend/src/routes/me.ts`, `backend/src/routes/wallets.ts`, `backend/src/routes/contacts.ts`, `backend/src/routes/loans.ts`, `backend/src/routes/budgets.ts`, `backend/src/routes/google_oauth.ts`, `backend/src/routes/helpers.ts`

### Release & CI
- `pubspec.yaml`, `.github/workflows/release-apk.yml`

### On-Demand Feature Skills (read only when needed)
- `.agents/skills/release-and-deploy/SKILL.md` — version bumps, `neon deploy --yes`, GitHub Actions APK releases
- `.agents/skills/neon-sync-backend/SKILL.md` — Neon Hono API, Postgres 18, Better Auth, offline cache/FIFO queue
- `.agents/skills/khata-lending/SKILL.md` — 1-on-1 Khata (`Pabo`/`Debo`), QR 2-way sync, contact edit/delete rules & tests

### Docs
- `docs/ARCHITECTURE.md` — Deep technical & Firestore schema reference
- `docs/AGENT_ORCHESTRATION.md` — Parallel wave dispatch guide for Carbon & Neon
- `docs/tasks/` — Atomic task specs (`TASK_01` .. `TASK_06`)
