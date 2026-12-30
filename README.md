# HisabMate — Hostel Micro-Lending & Personal Budget Tracker

> *"Ten forgotten ৳50 tea/rickshaw loans = ৳500."*  
> **HisabMate** (`v1.7.1`) is an offline-first Flutter fintech app built for hostel roommates and students to track **1-on-1 micro-loans (`Pabo` / `Debo`)**, **multi-wallet balances (`Hand Cash`, `bKash`, `Nagad`, Custom)**, and **monthly budgets (`Safe to Spend Today`)**, backed in production by **Neon** (Postgres 18, Managed Better Auth, and Hono Functions).

---

## Core Capabilities
- **2-Tap Quick-Log (`< 3s`)**: Pinned hostel friends + `৳20 / ৳40 / ৳50 / ৳100` quick chips.
- **1-on-1 Khata (`Pabo` / `Debo`)**:
  - Two-way cloud sync between app roommates via QR scan, Hostel Connect Code, or BD phone (scanning adds both sides automatically) **plus** offline local contacts (like *Tong Mama*).
  - **Edit & Settled-Only Safe Delete**: Rename, update phone/role, or pin/unpin from the 3-dot menu or long-press. Deletion is blocked while any balance is unsettled (`net != 0`) or pending resolution exists, with a 1-tap **Settle Up** shortcut.
- **Smart Wallet Coupling**:
  - Lending `৳50` from `bKash` reduces your `bKash` Available Balance immediately **without** inflating your Monthly Spend Budget.
  - Cross-wallet repayments supported (lent via `bKash`, repaid in `Hand Cash`).
  - Synced roommate entries update debt (`Pabo`/`Debo`) immediately while prompting the roommate with a 1-tap choice (`Add to Wallet` vs `Paid Bill For Me -> Log Expense` vs `Debt Only`).
- **Bangladeshi Wallets & Cash-Out Fees**: `Hand Cash`, `bKash`, `Nagad`, Custom Wallets, and Cash-Out fee splitting (`fees_charges` budget tracking).
- **Monthly Budget & Safe Today**: Custom cycle reset day (1–28), category sub-limits, weekly spending bars, and daily `Safe Today` allowance strictly excluding loans.
- **Onboarding & Navigation**: 3-step swipeable intro tour (`Next → Next → Sign Up`), returning-user Direct Login (Email/Password + Google Sign-In via Neon Auth), 4-step First-Time Setup Wizard, and an icon-only 5-tab floating nav pill (`Home`, `Khata`, `Wallets`, `Budget`, `Profile`).
- **Offline-First & Auto-Sync**: Cold-start local cache (`hisabmate_neon_cache_<uid>`) + persistent FIFO write queue (`hisabmate_neon_queue_<uid>`) replay automatically when back online.
- **WhatsApp / Messenger Receipts, Nightly 10:00 PM Local Reminder & In-App Self-Updater**: Polite itemized settlement receipts, local offline reminder pings, and GitHub Releases APK update checks under **Profile → About HisabMate**.

---

## Quick Start

### Flutter App
HisabMate includes an instant **Hostel Demo Mode** pre-seeded with a 6-roommate hostel room so you can run & test with zero backend setup:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Neon Backend (`backend/`, configured in `neon.ts`)
Production runs on **Neon Postgres 18** + **Hono** (`backend/src/index.ts`) + **Managed Better Auth** (Email/Password & Google Sign-In):

```bash
npm run typecheck
npm test
neon deploy --yes
```

### Signed Android APK Releases
Download the latest release APK (signed with a persistent keystore for in-place upgrades) from:  
https://github.com/itxiftekhar/budget/releases

CI builds run automatically via [`.github/workflows/release-apk.yml`](.github/workflows/release-apk.yml) on `main` pushes and `v*` tags.

---

## Documentation & Agent Map
- **[`AGENTS.md`](AGENTS.md)** — Engineering Laws, exact-path Repository Map & navigation rule.
- **[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** — Layer architecture, Smart Wallet Coupling state table, Neon API & offline sync blueprint.
- **On-Demand Skills (`.agents/skills/`)**:
  - [`release-and-deploy/SKILL.md`](.agents/skills/release-and-deploy/SKILL.md) — version bumps, `neon deploy --yes`, GitHub APK releases.
  - [`neon-sync-backend/SKILL.md`](.agents/skills/neon-sync-backend/SKILL.md) — Neon Hono API, Better Auth, and `NeonSyncStore` offline queue.
  - [`khata-lending/SKILL.md`](.agents/skills/khata-lending/SKILL.md) — 1-on-1 Khata rules, QR 2-way sync, contact edit/delete & tests.
- **Legal**: [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md) · [`TERMS_AND_CONDITIONS.md`](TERMS_AND_CONDITIONS.md)
