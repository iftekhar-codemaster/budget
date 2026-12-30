---
name: neon-sync-backend
description: Architecture and file map for HisabMate's live Neon backend (Hono + Postgres 18 + Managed Better Auth) and offline-first NeonSyncStore FIFO queue.
---

# Neon Backend & Offline Sync

## Backend (`backend/src/`, deployed via `neon.ts`)
- Entry & wiring: `backend/src/index.ts`, `backend/src/app.ts`, `backend/src/db.ts`, `backend/src/errors.ts`, `backend/src/serializers.ts`, `backend/src/migrate.ts`
- Auth: `backend/src/auth.ts` (Managed Better Auth JWT verification via JWKS), `backend/src/routes/google_oauth.ts` (Google Sign-In OAuth bridge)
- Routes:
  - `backend/src/routes/me.ts` — `/v1/bootstrap`, profile updates, account deletion
  - `backend/src/routes/wallets.ts` — wallets, transfers, expenses
  - `backend/src/routes/contacts.ts` — contacts CRUD (`PATCH /v1/contacts/:id`, `DELETE /v1/contacts/:id`; returns `409` if unsettled/pending, deletes `public.connections` for synced contacts so bootstrap won't auto-heal, cascades `local_loans` for offline contacts)
  - `backend/src/routes/loans.ts` — shared/local loans, settlements, counterparty resolution
  - `backend/src/routes/budgets.ts` — monthly budget plans & cycle reset day
  - `backend/src/routes/helpers.ts` — shared validation/money/query helpers

## Flutter Client (`lib/data/neon/`)
- `lib/data/neon/neon_auth_client.dart` — Better Auth session, email/password, Google OAuth
- `lib/data/neon/neon_api_client.dart` — authenticated REST client (`GET/POST/PUT/PATCH/DELETE`)
- `lib/data/neon/neon_sync_store.dart` — implements all 5 domain repositories with:
  - Cold-start cache: `hisabmate_neon_cache_<uid>` (last UID in `hisabmate_neon_last_uid`)
  - Offline write queue (FIFO): `hisabmate_neon_queue_<uid>`, replayed on `syncNow()`
  - Supports optimistic updates, rollback on hard API errors, and `DELETE` mutation replay
- DI wiring: `lib/data/providers/repository_providers.dart`

## Tests & Commands
- Backend: `npm run typecheck && npm test` (uses `backend/test/fake_pg_pool.ts` and `backend/test/api_routes.test.ts`)
- Flutter: `flutter test test/data/neon_repositories_test.dart`
