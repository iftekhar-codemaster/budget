# HisabMate System Architecture & Firestore Blueprint

## 1. High-Level Architecture

```text
┌───────────────────────────────────────────────────────────────────────────┐
│                        Presentation Layer (Flutter)                       │
│  Material 3 Light/Dark • GoRouter StatefulShell • Feature-First Screens   │
│  [Dashboard]   [1-on-1 Khata]   [Wallets & Cash-Out]   [Budget]   [Auth]  │
└────────────────────────────────────┬──────────────────────────────────────┘
                                     │ watches / invokes
┌────────────────────────────────────▼──────────────────────────────────────┐
│                   State & Computed Selectors (Riverpod 3)                 │
│  currentUserProvider • walletsStreamProvider • debtSummaryProvider        │
│  budgetStatusProvider • pinnedContactsProvider • activeUidProvider        │
└────────────────────────────────────┬──────────────────────────────────────┘
                                     │ delegates math & contracts
┌────────────────────────────────────▼──────────────────────────────────────┐
│                       Pure-Dart Domain Core (Zero IO)                     │
│  Models (paisa int) • LedgerCalculator • Repository Interfaces            │
└───────────────────┬───────────────────────────────────┬───────────────────┘
                    │ Demo / Test                       │ Production
┌───────────────────▼──────────────────┐ ┌──────────────▼───────────────────┐
│   InMemoryHostelStore (lib/data/mock)│ │ Firebase Spark Layer (TASK_01)   │
│   6-Roommate Seed • Broadcast Streams│ │ FirebaseAuth + Offline Firestore │
└──────────────────────────────────────┘ └──────────────────────────────────┘
```

---

## 2. Smart Wallet Coupling State Machine

| Action by User A | User A Wallet | User A Budget Spent | Shared Debt (`Pabo`/`Debo`) | Linked Friend B Wallet & Budget |
|---|---|---|---|---|
| **Expense** (`৳80` Rickshaw from Cash) | Cash `-৳80` | `+৳80` (`countsTowardBudget: true`) | Unchanged | N/A |
| **Income** (`৳5,000` Home Allowance to bKash) | bKash `+৳5,000` | `+৳0` (`false`) | Unchanged | N/A |
| **Cash-Out** (`৳1,000` bKash -> Cash, `৳18.50` fee) | bKash `-৳1,018.50`, Cash `+৳1,000` | `+৳18.50` (`fees_charges` only!) | Unchanged | N/A |
| **Lend `৳50`** to Linked Friend B from bKash | bKash `-৳50` | **`+৳0`** (`loanOut: false`) | A: `Pabo +৳50` / B: `Debo +৳50` **instant** | `counterpartyResolution = pending` -> B chooses 1 tap: `+৳50 Wallet` OR `Log ৳50 Expense` OR `Dismiss` |
| **Repay `৳200`** received from Friend B into Hand Cash | Cash `+৳200` | **`+৳0`** (`repaymentIn: false`) | Net debt reduced by `৳200` **instant** | `counterpartyResolution = pending` -> B can 1-tap deduct `-৳200` from B's chosen wallet |

---

## 3. Firestore Collections (100% Free Spark Tier)

All security invariants are enforced directly in [`firestore.rules`](../firestore.rules) with composite indexes in [`firestore.indexes.json`](../firestore.indexes.json).

### 3.1 `/user_directory/{uid}` (Readable by signed-in users; writable only by `{uid}`)
Used strictly for connecting 1-on-1 hostel friends by **6-char ShortCode** (`HM304A`), **QR Scan**, or **Normalized BD Phone** (`017XXXXXXXX`). Never store balances or expenses here.
- `uid`: `string`
- `displayName`: `string`
- `shortCode`: `string` (indexed)
- `phoneNormalized`: `string | null` (indexed)
- `bkashNumber`: `string | null`
- `nagadNumber`: `string | null`
- `photoUrl`: `string | null`

### 3.2 `/users/{uid}` & Private Subcollections (Strictly owner-only `request.auth.uid == uid`)
- `/users/{uid}` — Private settings (`budgetCycleStartDay`, `defaultWalletId`, `nightlyReminderEnabled`, `nightlyReminderHour`, `nightlyReminderMinute`).
- `/users/{uid}/wallets/{walletId}` — `Wallet.toMap()` (`handCash`, `bkash`, `nagad`, `custom`). Seeded automatically on first registration.
- `/users/{uid}/transactions/{txId}` — `WalletTransaction.toMap()`. Indexed by `occurredAt DESC`.
- `/users/{uid}/budgets/{cycleKey}` — `BudgetPlan.toMap()`.
- `/users/{uid}/contacts/{contactId}` — `ContactPerson.toMap()`. Holds both synced friends (`linkedUid != null`, `connectionId = uidA_uidB`) and offline contacts (`linkedUid == null`).
- `/users/{uid}/local_loans/{loanId}` — `LoanEntry.toMap()` for offline contacts (`isSharedSynced == false`).

### 3.3 `/connections/{connectionId}` (Readable/writable only by the 2 `participantIds`)
- Deterministic document ID: `IdGenerator.connectionIdFor(uidA, uidB)` -> sorted `"${uidMin}_${uidMax}"`.
- `participantIds`: `[uidMin, uidMax]` (exact size 2).

### 3.4 `/shared_loans/{loanId}` (Readable/writable only by the 2 `participantIds`)
- Queried in real time via `.where('participantIds', arrayContains: currentUid).orderBy('occurredAt', descending: true)`.
- Soft-deleted via `isDeleted: true` and disputable via `isDisputed: true, disputeReason: '...'` (hard deletes are blocked in `firestore.rules` to preserve mutual roommate trust).

---

## 4. Offline-First & Standalone Hostel APK Distribution

1. **Firestore Offline Persistence**: Enabled by default on Android/iOS (`Settings(persistenceEnabled: true)`). When a student logs `৳40` at the tea stall without mobile data, Firestore mutates local cache immediately, updates Riverpod streams with zero latency, and syncs automatically once hostel Wi-Fi reconnects.
2. **Direct APK Build for Roommates**:
   ```bash
   flutter build apk --release
   # Output: build/app/outputs/flutter-apk/app-release.apk
   ```
   Share `app-release.apk` directly in the hostel Messenger / WhatsApp / Nearby Share group.
