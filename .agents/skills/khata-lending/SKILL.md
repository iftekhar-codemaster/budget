---
name: khata-lending
description: Rules, exact file paths, and invariants for HisabMate 1-on-1 Khata (Pabo/Debo), QR 2-way roommate sync, contact edit/delete, and counterparty resolutions.
---

# Khata & 1-on-1 Lending

## Exact Files
- UI:
  - `lib/features/lending/presentation/lending_screen.dart` — Khata list, Pabo/Debo summary, 3-dot/long-press contact menu
  - `lib/features/lending/presentation/contact_ledger_screen.dart` — 1-on-1 history, Settle Up, contact options menu
  - `lib/features/lending/presentation/widgets/contact_editor_sheet.dart` — Edit bottom sheet + settled-only Delete confirmation dialog (1-tap Settle Up shortcut if balance != 0 or pending resolutions exist)
  - `lib/features/lending/presentation/widgets/counterparty_resolution_card.dart` (also shared at `lib/core/widgets/counterparty_resolution_card.dart`)
  - `lib/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart`
  - `lib/features/auth/presentation/qr_scan_screen.dart`
- Domain & Calculation:
  - `lib/domain/models/contact_person.dart` (`copyWith` includes nullable `clear*` flags)
  - `lib/domain/models/loan_entry.dart`
  - `lib/domain/repositories/contact_repository.dart` (`updateContact`, `deleteContact`)
  - `lib/domain/repositories/loan_repository.dart`
  - `lib/domain/services/ledger_calculator.dart` (`computeDebtSummary` guards settled ghosts: `net == 0 && pendingCount == 0`)
- Data Implementations:
  - `lib/data/neon/neon_sync_store.dart`
  - `lib/data/mock/in_memory_repositories.dart`
  - `lib/data/firebase/firestore_contact_repository.dart`
  - `backend/src/routes/contacts.ts` & `backend/src/routes/loans.ts`

## Core Invariants
- Strictly 1-on-1 contacts (no room groups, bill splitters, or mess calculators).
- Lending/repaying updates wallets and `Pabo`/`Debo` without touching monthly budget (`countsTowardBudget: false`).
- Adding a synced roommate via QR links **both** sides automatically.
- **Edit contact:** offline contacts allow full fields (name, BD-normalized phone, roleTag, isPinned, clearing nullable fields); synced contacts allow `roleTag` & `isPinned`.
- **Delete contact:** blocked if `net != 0` or `pendingCount > 0` (`409 Conflict` server-side). Cascades offline `local_loans` while preserving `wallet_transactions`; deletes `public.connections` for synced contacts.

## Tests
- `test/features/lending_test.dart`
- `test/domain/ledger_calculator_test.dart`
- `test/data/neon_repositories_test.dart`
- `test/data/firebase_mapping_test.dart`
- `backend/test/api_routes.test.ts`
