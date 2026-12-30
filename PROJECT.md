# Project: HisabMate — Khata (People/Contacts) Edit & Delete

## Architecture
- **Domain (`lib/domain/`)**: Pure immutable Dart models (`ContactPerson`), repository contract (`ContactRepository`), and pure balance engine (`LedgerCalculator`).
- **Data Backends (`lib/data/`)**:
  - `InMemoryHostelStore` (`lib/data/mock/in_memory_repositories.dart`) — Demo mode & widget tests.
  - `FirestoreContactRepository` (`lib/data/firebase/firestore_contact_repository.dart`) — Firebase Spark Tier (no changes needed to `firestore.rules`).
  - `NeonSyncStore` (`lib/data/neon/neon_sync_store.dart`) — Offline-first SharedPreferences cache + FIFO mutation queue synced to Neon Postgres backend via `NeonApiClient`.
- **Backend (`backend/`)**: Hono TypeScript API deployed as Neon Function (`backend/src/routes/contacts.ts`), tested via Node's `node:test` + `FakePgPool` (`backend/test/fake_pg_pool.ts`).
- **Presentation (`lib/features/lending/`)**: Flutter 3.50 (`package:material_ui/material_ui.dart`) with Riverpod 3.x streams (`contactsStreamProvider`, `pinnedContactsProvider`, `debtSummaryProvider`) and GoRouter (`_rootNavigatorKey` for `/lending/contact/:contactId`).

## Feature Inventory
Every Survey feature assigned a milestone (none unassigned).

| # | Feature | Description | Milestone | Source |
|---|---------|-------------|-----------|--------|
| 1 | `ContactPerson.copyWith` nullable clearing | Add `clearPhone`, `clearBkashNumber`, `clearNagadNumber`, `clearRoleTag` flags so optional fields can be cleared to `null` | M1 | explorer_r4_1, explorer_r4_2 |
| 2 | `ContactRepository` edit/delete contract | Add `updateContact(...)` and `deleteContact(...)` abstract methods | M1 | explorer_r4_1, explorer_r4_2, explorer_r4_3 |
| 3 | `LedgerCalculator` ghost-contact guard | Skip unmatched loan groups in `computeDebtSummary` when `net == 0 && pendingCount == 0` so deleted settled synced contacts never reappear as `'Synced Roommate'` | M1 | explorer_r4_2 |
| 4 | `InMemoryHostelStore` edit/delete | Implement `updateContact` (offline full edit, synced `roleTag`/`isPinned`) & `deleteContact` (block if `net != 0 \|\| pendingCount > 0`, cascade local loans for offline) | M1 | explorer_r4_2 |
| 5 | `FirestoreContactRepository` edit/delete | Implement `buildContactUpdatePayload`, `updateContact`, and `deleteContact` (unsettled guard; offline batch-delete local loans chunked <=450; synced delete contact doc only) | M1 | explorer_r4_2 |
| 6 | `NeonSyncStore` `DELETE` replay & contact edit/delete | Add `'DELETE' => _apiClient.deleteJson(item.path)` to `_executeRawMutation`, plus optimistic `updateContact` (`PATCH /v1/contacts/:id`) and `deleteContact` (`DELETE /v1/contacts/:id`, pruning matching `_loans` + rollback on online API error) | M1 | explorer_r4_3 |
| 7 | Backend `PATCH /v1/contacts/:id` & `DELETE /v1/contacts/:id` | Add endpoints in `backend/src/routes/contacts.ts` (409 guard for unsettled balance/pending resolutions; offline deletes contact -> cascades `local_loans`; synced deletes `connections` -> cascades both `contacts` + `shared_loans` so bootstrap never auto-heals) + `FakePgPool` handlers | M1 | explorer_r4_3 |
| 8 | Khata UI: Edit Contact sheet & Delete Contact dialog | Create `contact_editor_sheet.dart` (edit form with BD phone validation, clearable optional fields, synced read-only banner; delete dialog with unsettled balance guard + Settle Up shortcut) | M1 | explorer_r4_1 |
| 9 | Khata List (`LendingScreen`) & Detail (`ContactLedgerScreen`) entry points | Add 3-dot `PopupMenuButton` (`'Contact options'`) + `onLongPress` on `_ContactSummaryCard` (layout-safe at `320x640`, preserving `'Pin contact'`/`'Unpin contact'`), AppBar `'Contact options'` menu + metadata badges + safe route pop on delete in `ContactLedgerScreen` | M1 | explorer_r4_1 |
| 10 | Comprehensive unit, widget & backend tests | Update `_ThrowingContactRepository`, add domain/mock/Firebase/Neon/widget/backend tests covering edit, clear optional fields, synced vs offline rules, unsettled block, settled delete, offline queue `DELETE` replay, and `320x640` keyboard-inset responsiveness | M1 | explorer_r4_1, explorer_r4_2, explorer_r4_3 |

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|------|-------|--------------|--------|
| M1 | Khata Contact Edit & Delete (Full Stack) | Features 1–10 across Domain, Mock, Firebase, Neon Sync, Backend API, Lending UI, and full test suite | none | DONE (Iter 2 Gate PASS: npm 26/26, flutter analyze 0 issues, flutter test 253/253, Auditor CLEAN) |

## Interface Contracts

### `ContactRepository` (`lib/domain/repositories/contact_repository.dart`)
```dart
Future<ContactPerson> updateContact({
  required String uid,
  required String contactId,
  required String displayName,
  String? phone,
  String? bkashNumber,
  String? nagadNumber,
  String? roleTag,
  bool? isPinned,
});

Future<void> deleteContact({
  required String uid,
  required String contactId,
});
```
- **Edit semantics**:
  - `displayName` trimmed must be 1–80 chars (else `ArgumentError`).
  - `phone`, `bkashNumber`, `nagadNumber` normalized via `IdGenerator.normalizeBdPhone` (blank/`null` → `null`).
  - `roleTag` trimmed, max 40 chars (blank/`null` → `null`).
  - For **offline contacts** (`!isSyncedAppUser`): updates all provided fields.
  - For **synced contacts** (`isSyncedAppUser`): updates only `roleTag` and `isPinned` (preserving live profile fields `displayName`, `phoneNormalized`, `bkashNumber`, `nagadNumber`, `shortCode` and immutable `linkedUid`/`connectionId`).
- **Delete semantics**:
  - Computes active (`!isDeleted`) loans for the contact: if `net != 0 || pendingCount > 0`, throws `StateError('Settle the remaining balance and resolve pending entries before deleting this contact.')` (Backend returns HTTP `409 Conflict`).
  - When `net == 0 && pendingCount == 0`:
    - **Offline contact**: deletes contact and cascades deletion of its `local_loans`; `wallet_transactions` & wallet balances remain untouched.
    - **Synced contact**:
      - Neon backend: deletes `public.connections` row (cascades both `contacts` and `shared_loans` so `/v1/bootstrap` never auto-heals).
      - Firestore: deletes `/users/{uid}/contacts/{contactId}` only (respects `firestore.rules`); `LedgerCalculator` skips unmatched zero-net/zero-pending groups.
      - Mock: removes contact from `_contacts`; `LedgerCalculator` skips unmatched zero-net/zero-pending groups.

### Backend REST Contract (`backend/src/routes/contacts.ts`)
- `PATCH /v1/contacts/:id`
  - Body: `{ displayName?, phoneNormalized?, bkashNumber?, nagadNumber?, roleTag?, isPinned? }`
  - `404` if not found / not owned; `400` on invalid input.
  - For synced contact (`linked_uid !== null`), only applies `role_tag` and `is_pinned`.
  - Returns `200 OK`: `{ contact: serializeContact(updated) }`.
- `DELETE /v1/contacts/:id`
  - `404` if not found / not owned.
  - Checks active (`is_deleted = false`) loans for the contact (`local_loans` for offline, `shared_loans` for synced): if net balance != 0 OR any active loan has `counterparty_resolution = 'pending'` for the requesting user (as non-creator counterparty), returns `409 Conflict`.
  - If settled (`net == 0 && pending == 0`): deletes `public.connections` (if synced) or `public.contacts` (if offline).
  - Returns `200 OK`: `{ deleted: true, id: contactId }`.

## Code Layout
- `lib/domain/models/contact_person.dart`
- `lib/domain/repositories/contact_repository.dart`
- `lib/domain/services/ledger_calculator.dart`
- `lib/data/mock/in_memory_repositories.dart`
- `lib/data/firebase/firestore_contact_repository.dart`
- `lib/data/neon/neon_sync_store.dart`
- `lib/features/lending/presentation/widgets/contact_editor_sheet.dart`
- `lib/features/lending/presentation/lending_screen.dart`
- `lib/features/lending/presentation/contact_ledger_screen.dart`
- `backend/src/routes/contacts.ts`
- `backend/test/fake_pg_pool.ts`
- `backend/test/api_routes.test.ts`
- `test/domain/ledger_calculator_test.dart`
- `test/data/firebase_mapping_test.dart`
- `test/data/neon_repositories_test.dart`
- `test/features/lending_test.dart`
- `test/features/auth_settings_test.dart`
