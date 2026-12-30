# HisabMate System Architecture & Backend Blueprint (`v1.7.1`)

## 1. High-Level Architecture

```text
┌────────────────────────────────────────────────────────────────────────────┐
│                        Presentation Layer (Flutter)                        │
│  Material 3 Light/Dark • GoRouter StatefulShell • Icon-Only 5-Tab Pill Nav │
│  [Dashboard]   [1-on-1 Khata]   [Wallets]   [Budget]   [Profile & About]   │
│  + /auth (3-Step Tour, Login, Google Sign-In)  + /setup (4-Step Wizard)    │
└─────────────────────────────────────┬──────────────────────────────────────┘
                                      │ watches / invokes
┌─────────────────────────────────────▼──────────────────────────────────────┐
│                   State & Computed Selectors (Riverpod 3)                  │
│  currentUserProvider • walletsStreamProvider • debtSummaryProvider         │
│  budgetStatusProvider • pinnedContactsProvider • activeUidProvider         │
└─────────────────────────────────────┬──────────────────────────────────────┘
                                      │ delegates math & contracts
┌─────────────────────────────────────▼──────────────────────────────────────┐
│                       Pure-Dart Domain Core (Zero IO)                      │
│  Models (paisa int) • LedgerCalculator • Repository Interfaces             │
└──────────────┬──────────────────────┬──────────────────────────┬───────────┘
               │ Production Default   │ Demo / Tests             │ Legacy/Opt
┌──────────────▼───────────┐ ┌────────▼──────────────┐ ┌─────────▼───────────┐
│ Neon Live + Offline Sync │ │ InMemoryHostelStore   │ │ Firebase Adapter    │
│ (lib/data/neon/)         │ │ (lib/data/mock/)      │ │ (lib/data/firebase/)│
│ NeonSyncStore + Cache &  │ │ 6-Roommate Seed •     │ │ Optional Firestore  │
│ FIFO Queue • Better Auth │ │ Broadcast Streams     │ │ implementation      │
│ -> Hono API + Postgres 18│ └───────────────────────┘ └─────────────────────┘
└──────────────────────────┘
```

---

## 2. Smart Wallet Coupling & Khata Contact Rules

| Action by User A | User A Wallet | User A Budget Spent | Shared Debt (`Pabo`/`Debo`) | Linked Friend B Wallet & Budget |
|---|---|---|---|---|
| **Expense** (`৳80` Rickshaw from Cash) | Cash `-৳80` | `+৳80` (`countsTowardBudget: true`) | Unchanged | N/A |
| **Income** (`৳5,000` Home Allowance to bKash) | bKash `+৳5,000` | `+৳0` (`false`) | Unchanged | N/A |
| **Cash-Out** (`৳1,000` bKash -> Cash, `৳18.50` fee) | bKash `-৳1,018.50`, Cash `+৳1,000` | `+৳18.50` (`fees_charges` only!) | Unchanged | N/A |
| **Lend `৳50`** to Linked Friend B from bKash | bKash `-৳50` | **`+৳0`** (`loanOut: false`) | A: `Pabo +৳50` / B: `Debo +৳50` **instant** | `counterpartyResolution = pending` -> B chooses 1 tap: `+৳50 Wallet` OR `Log ৳50 Expense` OR `Dismiss` |
| **Repay `৳200`** received from Friend B into Hand Cash | Cash `+৳200` | **`+৳0`** (`repaymentIn: false`) | Net debt reduced by `৳200` **instant** | `counterpartyResolution = pending` -> B can 1-tap deduct `-৳200` from B's chosen wallet |

### Contact Edit & Settled-Only Safe Delete
- **Edit (`PATCH /v1/contacts/:id`)**:
  - Offline contacts (`linkedUid == null`): full editing (`displayName`, BD-normalized `phone`, `roleTag`, `isPinned`, nullable clearing).
  - Synced contacts (`linkedUid != null`): edit `roleTag` & `isPinned` (linked identity stays synced).
- **Delete (`DELETE /v1/contacts/:id`)**:
  - Blocked when `net != 0` or `pendingCount > 0` (UI disables delete with a 1-tap **Settle Up** shortcut; backend enforces `409 Conflict`).
  - Offline contact delete cascades `local_loans` while preserving personal `wallet_transactions`.
  - Synced contact delete removes `public.connections` so `/v1/bootstrap` never auto-heals the removed link.
- `LedgerCalculator.computeDebtSummary` guards against settled-contact ghosts (`net == 0 && pendingCount == 0`).

---

## 3. Production Backend — Neon (Hono + Postgres 18 + Better Auth)

Declared in [`neon.ts`](../neon.ts) and deployed with `neon deploy --yes`.

### Core Backend Modules (`backend/src/`)
- `index.ts`, `app.ts`, `db.ts`, `errors.ts`, `serializers.ts`, `migrate.ts`
- `auth.ts` — verifies Managed Better Auth session tokens via JWKS (`NEON_AUTH_JWKS_URL`)

### HTTP Routes (`backend/src/routes/`)
- `me.ts` — `/v1/bootstrap`, profile updates, onboarding completion, permanent account & cloud data deletion
- `wallets.ts` — wallet CRUD, allowance/expense transactions, cross-wallet Cash-Out/transfers
- `contacts.ts` — 1-on-1 directory lookup, 2-way QR/code linking, `PATCH /v1/contacts/:id`, `DELETE /v1/contacts/:id`
- `loans.ts` — local & shared 1-on-1 loans, settlements, dispute flags, soft-deletes, 3-way counterparty resolution
- `budgets.ts` — monthly budget cap, cycle start day (1–28), category sub-limits
- `google_oauth.ts` — Google Sign-In OAuth bridge into Neon Managed Better Auth
- `helpers.ts` — shared validation, integer `paisa` checks, and SQL helpers

### Legacy Optional Adapter (`lib/data/firebase/`)
The original Firestore Spark repositories (`firestore_*_repository.dart`, `firestore.rules`, `firestore.indexes.json`) remain in the repo as an optional adapter implementing the same `lib/domain/repositories/` contracts.

---

## 4. Offline-First Sync & Signed APK Distribution

1. **`NeonSyncStore` (`lib/data/neon/neon_sync_store.dart`)**:
   - **Cold-start cache**: Restores user, wallets, transactions, contacts, loans, and budgets immediately from `SharedPreferences` (`hisabmate_neon_cache_<uid>`, last UID in `hisabmate_neon_last_uid`).
   - **Offline write queue**: Applies optimistic updates immediately and appends mutations (`POST`, `PUT`, `PATCH`, `DELETE`) to a persistent FIFO queue (`hisabmate_neon_queue_<uid>`).
   - **Auto-replay**: `syncNow()` flushes queued mutations in order, pulls a fresh `/v1/bootstrap`, and reconciles cleanly.
   - Requires internet only for initial Sign-In/Sign-Up, looking up a new roommate via QR/email, and pulling another phone's updates.
2. **Signed Android APK Releases ([`.github/workflows/release-apk.yml`](../.github/workflows/release-apk.yml))**:
   - Signed with a persistent release keystore stored in GitHub Secrets (`ANDROID_KEYSTORE_*`) so every release installs in-place over previous versions.
   - Publishes `HisabMate-vX.Y.Z.apk` + `SHA256SUMS.txt` to [GitHub Releases](https://github.com/itxiftekhar/budget/releases).
