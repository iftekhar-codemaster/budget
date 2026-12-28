# Project: HisabMate — Production Upgrade (Neon Backend + Setup Wizard + Profile Tab)

## Architecture
HisabMate is an offline-first Flutter 3.50 (Dart 3.14, `package:material_ui/material_ui.dart`, Riverpod 3.x without codegen, GoRouter 18.1) personal hostel finance & 1-on-1 micro-loan (`Pabo` / `Debo`) application backed by **Neon** (Lakebase Postgres 18 + Managed Neon Auth / Better Auth + Node.js 24 Hono Neon Function in `aws-ap-southeast-1`).

### System Topology
```
Flutter Mobile App (APK / Demo Mode Fallback)
  ├── Auth Plane ──── HTTPS (Origin + Cookie) ──→ Neon Auth (Better Auth REST)
  │                                               ├── POST /sign-up/email, /sign-in/email, /sign-out, /update-user
  │                                               ├── GET  /get-session (200 null when signed out)
  │                                               └── GET  /token (15-min EdDSA JWT)
  │
  └── Data Plane ──── HTTPS (Bearer EdDSA JWT) ─→ Neon Function (`slug: "api"`, Hono + pg.Pool + jose JWKS)
        ├── Local Cache (SharedPreferences per uid + UUID-idempotent offline mutation queue)
        └── Lakebase Postgres 18 (`neondb`, region `aws-ap-southeast-1`)
              ├── `neon_auth.*` (managed Better Auth tables; `neon_auth."user".id` UUID)
              └── `public.*` (8 normalized HisabMate tables with composite PKs & integer `bigint` paisa)
```

### Non-Negotiable Engineering Laws (from `AGENTS.md` + User Request)
1. **Zero Codegen & Flutter 3.50 `material_ui`**: Import `package:material_ui/material_ui.dart` (NEVER `package:flutter/material.dart`). No `build_runner`, `freezed`, `json_serializable`, or `riverpod_generator`. Riverpod 3.x (`Provider`, `StreamProvider`, `Notifier`, `NotifierProvider`), Dart 3 `switch` pattern matching with explicit empty list types (`const <T>[]`), no `.valueOrNull`, no `StateProvider`.
2. **Exact Integer `paisa` Money**: All monetary values are integers (`৳1 = 100 paisa`; Postgres `BIGINT`, serialized as JS `Number` in API JSON; parsed/formatted via `Money`). Never `double`.
3. **Smart Wallet Coupling**: Lending/repayments/income/transfers set `countsTowardBudget = false`; only `expense`, `transferFee`, and `badDebtWriteOff` set `countsTowardBudget = true`. Counterparty resolution supports `walletApplied`, `expenseLogged`, and `dismissed` atomically.
4. **Strictly 1-on-1 Contacts**: Linked app friends (`linkedUid != null`, reciprocal visibility) + offline local contacts (`linkedUid == null`). No groups or bill splitting.
5. **Security**: NEVER print, log, echo, or commit `.env.local` values, `DATABASE_URL`, `NEON_API_KEY`, passwords, or tokens. Flutter APK embeds ONLY public non-secret URLs (`NEON_AUTH_BASE_URL`, `HISABMATE_API_URL`, `NEON_AUTH_ORIGIN`). All API routes verify `Authorization: Bearer <EdDSA JWT>` via `jose` against `NEON_AUTH_JWKS_URL` and derive `userId` exclusively from verified `payload.sub`.
6. **Mandatory Gate**: `flutter analyze && flutter test` MUST exit `0` with zero warnings/infos and 100% passing tests.

## Code Layout
- `backend/` — Neon Function TypeScript backend & SQL migrations (owned by M1)
  - `backend/migrations/001_initial_schema.sql` — Postgres DDL applied via `DATABASE_URL_UNPOOLED`
  - `backend/src/index.ts` — Hono app entry point (`slug: "api"` in `neon.ts`)
  - `backend/src/db.ts` — Module-scope `pg.Pool({ max: 5 })` + `attachDatabasePool(pool)`
  - `backend/src/auth.ts` — `jose` EdDSA JWKS verification middleware
  - `backend/src/routes/*.ts` — Modular route handlers (bootstrap/setup/profile, wallets/transactions, contacts/directory, loans, budgets)
  - `backend/test/*.test.ts` — Backend automated unit/integration tests
- `neon.ts`, `package.json`, `package-lock.json` — Neon IaC declaration & Node backend dependencies (owned by M1)
- `lib/core/config/` — `app_environment.dart`, `neon_config.dart` (owned by M2)
- `lib/domain/` — Pure immutable models (`app_user.dart`, `contact_person.dart`, etc.), repository interfaces (`wallet_repository.dart`, etc.), `LedgerCalculator` (owned by M2)
- `lib/data/neon/` — `neon_auth_client.dart`, `neon_api_client.dart`, `neon_sync_store.dart`, `neon_*_repository.dart` (owned by M2)
- `lib/data/providers/repository_providers.dart` — Riverpod DI, persisted `ThemeModeNotifier`, sync providers (owned by M2)
- `lib/features/shell/app_shell_screen.dart` — 5-tab floating pill nav bar (owned by M3)
- `lib/features/auth/presentation/` — `profile_settings_screen.dart`, `auth_screen.dart`, `qr_scan_screen.dart` (owned by M3)
- `lib/features/onboarding/presentation/setup_wizard_screen.dart` — 4-step First-Time Setup Wizard (owned by M4)
- `lib/core/router/app_router.dart` — 5th `/profile` branch & `/settings` redirects (M3); `/setup` route & onboarding redirect guard (M4)
- `lib/features/{dashboard,wallets,budget,lending}/`, `lib/core/widgets/quick_log_sheet.dart` — Production empty-state & sync polish (owned by M4)
- `test/` — Unit & widget tests per feature/data layer
- `test_e2e/` — Opaque-box requirement-driven 4-tier E2E test suite (owned by E2E Testing Track; executed via `flutter test test_e2e/`)

## Live Neon Endpoints (Public Non-Secret URLs Only)
- **Project**: `hisab-mate` (`snowy-haze-34226184`), Region `aws-ap-southeast-1`, Branch `production` (`br-old-surf-br2neosr`)
- **NEON_AUTH_BASE_URL**: `https://ep-divine-band-bryddyz2.neonauth.c-6.ap-southeast-1.aws.neon.tech/neondb/auth`
- **NEON_AUTH_JWKS_URL**: `https://ep-divine-band-bryddyz2.neonauth.c-6.ap-southeast-1.aws.neon.tech/neondb/auth/.well-known/jwks.json`
- **HISABMATE_API_URL**: `https://br-old-surf-br2neosr-api.compute.c-6.ap-southeast-1.aws.neon.tech`
- **NEON_AUTH_ORIGIN**: `https://br-old-surf-br2neosr-api.compute.c-6.ap-southeast-1.aws.neon.tech`

## Feature Inventory
Every Survey feature assigned a milestone (none unassigned).

| # | Feature | Description | Milestone | Source |
|---|---------|-------------|-----------|--------|
| 1 | Neon Postgres Production Schema | 8 normalized tables in `public` (`user_profiles`, `wallets`, `wallet_transactions`, `budget_plans`, `connections`, `contacts`, `shared_loans`, `local_loans`), composite PKs, `bigint` paisa, applied to `production` via `DATABASE_URL_UNPOOLED` | M1 | survey (`spec_miner_survey_r4_2`) |
| 2 | Neon Function Hono + `pg` API | Deployed Node 24 Neon Function (`slug: "api"`) with `pg.Pool({ max: 5 })` + `attachDatabasePool(pool)`, `jose` EdDSA JWT verification, `Number()` bigint conversion, UUID-idempotent atomic Smart Wallet Coupling endpoints, reciprocal contact creation, soft-delete-only loans | M1 | survey (`spec_miner_survey_r4_2`) |
| 3 | Neon Auth Trusted Origin & Live Deploy | Register trusted `Origin` via `neon neon-auth domain add`, deploy `api` via `neon deploy`, live smoke test on `production` (and clean up test records) | M1 | survey (`spec_miner_survey_r4_2`) |
| 4 | Domain Model & Repo Contract Upgrades | Add `AppUser.onboardingCompleted` (`true` on demoUser, `false` on new live users), fix `ContactPerson.fromMap` ISO-8601/epoch date parsing, add `WalletRepository.saveInitialWallets` across Mock/Firestore/Neon | M2 | survey (`explorer_survey_r4_1`, `explorer_survey_r4_3`) |
| 5 | Flutter Neon Auth Client & Session Persistence | Better Auth REST client (`Origin` header, `__Secure-neon-auth.session_token` cookie persistence, `GET /get-session` `200 null` handling, `GET /token` 15-min EdDSA JWT auto-refresh, Email/Password sign-up/in/out/update, graceful Google fallback) | M2 | survey (`spec_miner_survey_r4_2`) |
| 6 | Flutter Offline-First Neon Repositories & DI | `BackendMode.neonLive` default via `String.fromEnvironment`, `NeonSyncStore` (reactive broadcast streams, per-uid `SharedPreferences` cache, UUID-idempotent offline mutation queue, manual/periodic sync), all 5 `Neon*Repository` classes, generalized `_isUnauthenticatedLiveSession`, persisted `ThemeModeNotifier` | M2 | survey (`explorer_survey_r4_1`, `spec_miner_survey_r4_2`) |
| 7 | 5th `Profile` Tab in Bottom Nav Bar | Add `nav_profile` (`/profile` branch + `/profile/scan-qr`, `/settings` -> `/profile` redirect), 3-tier compact pill sizing passing zero `RenderFlex` overflow at `320x640`, `360x800`, and `840x900` Light & Dark | M3 | survey (`explorer_survey_r4_1`, `explorer_survey_r4_3`) |
| 8 | Unified Settings Hub in `Profile` Tab | Host all settings inside `ProfileSettingsScreen` (`bottom: 116`, `clearFloatingNav: true`): Hostel ID/QR + Edit Profile/Payment Numbers, persisted Theme Mode `SegmentedButton`, Default Wallet selector, Budget & Cycle shortcut, Nightly Reminder, Neon Sync Status + Sync Now / Demo Mode Sign-In CTA, Re-run Setup Wizard, Sign Out confirmation; Neon copy on `AuthScreen`; eliminate demo fallbacks | M3 | survey (`explorer_survey_r4_3`) |
| 9 | First-Time Setup Wizard (`/setup`) | 4-step Material 3 onboarding wizard (Profile & Code -> Wallets & Opening Balances in integer `paisa` allowing `৳0` + optional custom wallet + default wallet -> Monthly Budget, Cycle Start Day & Nightly Reminder -> Summary & Start Tracking calling atomic setup) + router redirect state machine (`onboardingCompleted`, returning-user skip, Demo Mode bypass, `?rerun=true`, `PopScope` back guard) | M4 | survey (`explorer_survey_r4_3`) |
| 10 | Production Empty States & UX Polish | Fix `DEMO` badge (`env.isDemoMode || demoOverride`), Dashboard empty roommate CTA, tappable empty `TwoTapRoommateBar` + real active wallet pills, `QuickLogSheet` empty-contact guard + `defaultWalletId`, `WalletSwapModule` initial overdraft fix for `৳0` wallets, `BudgetScreen` loading/error/empty CTA, `RefreshIndicator` across tabs, remove `ContactLedgerScreen` demo fallback | M4 | survey (`explorer_survey_r4_3`) |
| 11 | Opaque-Box 4-Tier E2E Test Suite | `TEST_INFRA.md`, 4-tier opaque-box E2E suite in `test_e2e/` (Tiers 1–4 covering all features), and `TEST_READY.md` | E2E Track | Dual Track |
| 12 | Final E2E Pass + Live Neon Verification + Tier 5 Hardening | Pass 100% E2E Tiers 1–4 + `flutter analyze && flutter test` + live Neon production E2E verification + CI workflow check, then Tier 5 white-box adversarial hardening | M5 | Project Pattern |

## Milestones
| # | Name | Scope | Dependencies | Status | Sub-Orch Conv ID |
|---|------|-------|--------------|--------|------------------|
| M1 | Neon Postgres Schema & Hono API Backend | `backend/**`, `neon.ts`, `package.json`, live migration & `neon deploy` + trusted origin + live smoke | none | IN_PROGRESS | `87d5e11994c2b6c79a7fe20d99634d3f` |
| M2 | Domain Upgrades & Flutter Neon Data/Auth Layer | `pubspec.yaml`, `lib/domain/**`, `lib/core/config/**`, `lib/data/neon/**`, `lib/data/mock/**`, `lib/data/firebase/**`, `lib/data/providers/**`, `lib/main.dart`, `test/data/neon_repositories_test.dart` | M1 | PLANNED | — |
| M3 | 5th Profile Tab & Unified Settings Hub | `lib/features/shell/app_shell_screen.dart`, `lib/core/router/app_router.dart` (branch 4 + redirects), `lib/features/auth/presentation/**`, Dashboard QR nav link, updated shell/auth tests | M2 | PLANNED | — |
| M4 | First-Time Setup Wizard & Production UX Polish | `lib/features/onboarding/**`, `lib/core/router/app_router.dart` (`/setup` + redirect guard), `lib/features/{dashboard,wallets,budget,lending}/**`, `lib/core/widgets/quick_log_sheet.dart`, wizard & empty-state tests | M3 | PLANNED | — |
| E2E | E2E Testing Track (Parallel) | `TEST_INFRA.md`, `test_e2e/tier{1,2,3,4}_*_test.dart`, `TEST_READY.md` | none | IN_PROGRESS | `6caf717422773957afac8b8421593f05` |
| M5 | Final Milestone (E2E Tiers 1–4 Pass + Tier 5 Hardening) | Phase 1: pass 100% `test_e2e/` Tiers 1–4 + `flutter analyze && flutter test` + live Neon verification; Phase 2: Tier 5 adversarial challenger hardening | M4, E2E | PLANNED | — |

## Interface Contracts

### 1. Flutter ↔ Neon Auth REST (`NEON_AUTH_BASE_URL`)
- Every `POST` request MUST include header `Origin: <NEON_AUTH_ORIGIN>` (registered via `neon neon-auth domain add`).
- `POST /sign-up/email` `{ name, email, password }` -> `200` `{ token, user }` + `Set-Cookie: __Secure-neon-auth.session_token=<signed>`
- `POST /sign-in/email` `{ email, password }` -> `200` `{ token, user }` + `Set-Cookie: __Secure-neon-auth.session_token=<signed>`
- `GET /get-session` (with `Cookie`) -> `200` `{ session, user }` + header `set-auth-jwt: <EdDSA JWT>` OR `200` literal `null` when signed out.
- `GET /token` (with `Cookie`) -> `200` `{ token: "<15m EdDSA JWT>" }` or `401`.
- `POST /sign-out` (with `Cookie` + `Origin`) `{}` -> `200` `{ success: true }`.
- `POST /update-user` (with `Cookie` + `Origin`) `{ name?, image? }` -> `200` `{ user }`.

### 2. Flutter ↔ Neon Function API (`HISABMATE_API_URL`)
All `/v1/*` routes require `Authorization: Bearer <EdDSA JWT>` verified via `jose` against `NEON_AUTH_JWKS_URL` (`algorithms: ['EdDSA']`, `issuer: authOrigin`, `audience: authOrigin`). All monetary fields are JSON integers (`paisa`, converted via `Number(...)` from Postgres `BIGINT`). All timestamps are ISO-8601 UTC strings.

| Endpoint | Request Body / Params | Response (`200`/`201`) | Atomic Invariants |
|---|---|---|---|
| `GET /health` | (public) | `{ ok: true, service: "hisabmate-api" }` | Fast health check |
| `GET /v1/bootstrap` | — | `{ user, wallets, transactions, contacts, sharedLoans, localLoans, budgetPlans, serverTime }` | Auto-seeds `user_profiles`, default 3 wallets (`wallet_cash`, `wallet_bkash`, `wallet_nagad`), and active `budget_plans` if first login |
| `POST /v1/me/setup` | `{ displayName, phoneNormalized?, bkashNumber?, nagadNumber?, defaultWalletId, budgetCycleStartDay, nightlyReminderEnabled, nightlyReminderHour, nightlyReminderMinute, wallets: [{ id, name, type, balancePaisa, accountNumber?, customColorValue?, isDefault, isArchived }], budgetPlan?: { cycleKey, totalLimitPaisa, startDate, endDate, categoryLimitsPaisa } }` | `{ user, wallets, budgetPlan }` | Atomic transaction: upserts wallets, upserts budget plan, sets `onboarding_completed = true` on `user_profiles` |
| `PATCH /v1/me/profile` | Partial `AppUser` settings (`displayName`, `phoneNormalized`, `bkashNumber`, `nagadNumber`, `budgetCycleStartDay`, `defaultWalletId`, `nightlyReminderEnabled`, `nightlyReminderHour`, `nightlyReminderMinute`, `onboardingCompleted?`) | `{ user }` | Owner-only (`uid = payload.sub`) |
| `PUT /v1/wallets/initial` | `{ wallets: [{ id, name, type, balancePaisa, accountNumber?, customColorValue?, isDefault, isArchived }] }` | `{ wallets }` | Upserts starter/custom wallets without fake income tx |
| `POST /v1/wallets` | `{ id, name, accountNumber?, initialBalancePaisa, customColorValue? }` | `{ wallet }` | Idempotent on `(owner_uid, id)` |
| `POST /v1/transactions/expense` | `{ id, walletId, amountPaisa, categoryId, note, occurredAt }` | `{ transaction, wallet }` | Atomic debit + tx (`countsTowardBudget: true`), idempotent on `id` |
| `POST /v1/transactions/income` | `{ id, walletId, amountPaisa, note, occurredAt }` | `{ transaction, wallet }` | Atomic credit + tx (`countsTowardBudget: false`), idempotent on `id` |
| `POST /v1/transactions/transfer` | `{ id, feeTxId?, fromWalletId, toWalletId, transferAmountPaisa, feePaisa, note, occurredAt }` | `{ transactions, fromWallet, toWallet }` | Atomic debit `amount+fee`, credit `amount`, `transfer` (`false`) + optional `transferFee` (`true`, `fees_charges`), idempotent on `id` |
| `GET /v1/directory/lookup?q=` | `q` = shortCode or BD phone | `{ user: { uid, displayName, shortCode, phoneNormalized?, bkashNumber?, nagadNumber?, photoUrl? } \| null }` | Public-safe fields only; never exposes balances/tx |
| `POST /v1/contacts/offline` | `{ id, displayName, phoneNormalized?, bkashNumber?, roleTag?, isPinned }` | `{ contact }` | `linked_uid = NULL`, idempotent |
| `POST /v1/contacts/link` | `{ targetUid, isPinned, roleTag? }` | `{ contact, connectionId }` | Atomic upsert `connections(uidMin_uidMax)` + caller contact + reciprocal contact for `targetUid` |
| `PATCH /v1/contacts/:id/pin` | `{ isPinned }` | `{ contact }` | Owner-only |
| `POST /v1/loans` | `{ id, txId?, contactId, connectionId?, counterpartyUid?, isLending, amountPaisa, walletId?, note, occurredAt }` | `{ loan, wallet?, transaction? }` | `amountPaisa > 0`; synced -> `shared_loans` (`pending`) + reciprocal contact; local -> `local_loans`; optional atomic wallet update + tx (`countsTowardBudget: false`); idempotent on `id` |
| `POST /v1/loans/repay` | `{ id, txId?, contactId, connectionId?, counterpartyUid?, isReceiving, amountPaisa, walletId?, note, isFullSettlement, occurredAt }` | `{ loan, wallet?, transaction? }` | Same atomic Smart Wallet Coupling (`countsTowardBudget: false`); idempotent on `id` |
| `POST /v1/loans/:id/resolve` | `{ resolution, targetWalletId?, categoryId?, txId? }` | `{ loan, wallet?, transaction? }` | Conditional `WHERE counterparty_uid = sub AND counterparty_resolution = 'pending'` prevents double-apply; `wallet_applied` -> `countsTowardBudget: false`; `expense_logged` -> `countsTowardBudget: true` without touching wallet; `dismissed` -> no tx |
| `POST /v1/loans/:id/dispute` | `{ reason, isSharedSynced }` | `{ loan }` | Participant/owner verified |
| `POST /v1/loans/:id/delete` | `{ isSharedSynced }` | `{ loan }` | Soft-delete ONLY (`is_deleted = true`), never hard DELETE |
| `PUT /v1/budgets/:cycleKey` | `{ totalLimitPaisa, startDate, endDate, categoryLimitsPaisa }` | `{ budgetPlan }` | Upsert `(owner_uid, cycle_key)` |

### 3. Domain Model & Repository Contract Additions (M2 ↔ M3/M4)
- `AppUser`: adds `final bool onboardingCompleted;` (default `false`; `HostelSeedData.demoUser` sets `true`).
- `WalletRepository`: adds `Future<void> saveInitialWallets({required String uid, required List<Wallet> wallets});`
- `AuthRepository` / `NeonSyncStore`: exposes `completeSetupWizard(...)` (or atomic setup provider) + `syncNow()` via `syncRefreshProvider` + `syncStatusProvider`.
- `BackendMode`: `enum BackendMode { mockDemo, firebaseLive, neonLive }` (`isLiveMode => this != mockDemo`).

### 4. Navigation & Routing Contracts (M3 ↔ M4 ↔ E2E)
- Bottom Nav Bar (`AppShellScreen`): 5 tabs with keys `nav_home`, `nav_khata`, `nav_wallets`, `nav_budget`, `nav_profile` and tooltips `'Home'`, `'Khata'`, `'Wallets'`, `'Budget'`, `'Profile'`.
- Shell branches: `/dashboard`, `/lending` (+ `/lending/contact/:contactId`), `/wallets`, `/budget`, `/profile`.
- Root routes: `/auth`, `/setup` (supports `?rerun=true`), `/profile/scan-qr`, plus redirects `/settings` -> `/profile` and `/settings/scan-qr` -> `/profile/scan-qr`.
