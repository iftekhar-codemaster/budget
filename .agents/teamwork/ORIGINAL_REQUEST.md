# Original User Request

## Initial Request — 2026-12-01T15:36:11Z
execute TASK_01 through TASK_06 together in coordinated waves right here

---
Earlier conversation context (quoted from our completed `/grill-me` alignment & scaffold setup in `/home/antigravity/iftekhar-codemaster/budget`):

> Original User Request:
> "Im in hostel so what happanes my freind get money from me like 50/40 tk and i forget it bcz small amoutn but imagine 10 small amount = 500tk
> so i need an app that we 6 people of this room (or anyone of this hostel can use the app to track their budget and lended money
> - budget
> - available money
> - bkash / hand cash
> - where i used how much money
> - who lended me money and vice versa (contact system)
> - etc features
> MOBILE app :/
> - maybe firebase for db ."

> Locked-In Design Decisions from `/grill-me` Interview:
> 1. Tech Stack: "Flutter (Dart) — smooth native performance, Material 3 UI out of the box, and straightforward standalone Android APK builds to share directly with hostel friends" (Flutter 3.50.0 / Dart 3.14.0 installed in `/opt/flutter/bin/flutter`; uses `package:material_ui/material_ui.dart` instead of deprecated `package:flutter/material.dart`, Riverpod 3.5, GoRouter 18.1, zero `build_runner`).
> 2. Contact & Lending Sync Model: "Hybrid + Instant Two-Way Sync — hostel friends on the app link up so logging 50 Tk updates both accounts immediately (with history/flagging if there's a mistake), PLUS you can add offline contacts (like canteen/tong mama or non-app friends)"
> 3. Group Scope: "1-on-1 Contacts Only — no room groups or bill-splitting; just connect friends individually by phone/code/QR and log 1-on-1 loans and personal budget"
> 4. Wallets: "Pre-built Hand Cash + bKash + Nagad, plus custom wallets & Cash-Out/Transfer support (including optional bKash/Nagad fee auto-logged as expense)"
> 5. Wallet & Budget Coupling: "Smart Wallet Coupling — your chosen wallet updates immediately (lending reduces Available Money, NOT Budget Spent; repayments can go into any wallet), while your linked friend gets the instant debt update + a 1-tap prompt to add it to their wallet or log it as an expense paid for them"
> 6. Budget System: "Monthly Budget + Daily Safe-to-Spend + Optional Category Limits — set an overall monthly budget (with custom start day), see how much you can safely spend per day, track income/allowance top-ups, and use hostel-tailored categories (Meal, Tong/Snacks, Rickshaw, Data, Print, etc.)"
> 7. Firebase Plan & Auth: "100% Free Firebase Spark Tier — Google Sign-In + Email/Password auth, link friends via QR code / unique 6-char ID / saved phone number, and pure Offline-First Firestore + Security Rules (no paid SMS OTP or Cloud Functions needed)"
> 8. Anti-Forgetting & Convenience Features:
>    - "2-Tap Quick-Log Bar — pinned top roommates + ৳20/৳40/৳50/৳100 quick chips to log a micro-loan or expense in under 3 seconds"
>    - "Auto Net-Balance & Partial Settle-Up — automatically net out two-way loans with the same friend (Pabo minus Debo) with full item history and partial repayments"
>    - "WhatsApp/Messenger Receipt Share — generate a clean itemized breakdown ('10 small loans = ৳500 + my bKash number') to politely remind a friend without awkwardness"
>    - "Nightly 10 PM Local Reminder — gentle offline notification asking 'Did you lend or spend 40/50 Tk today?' so you never forget before sleeping"
>    - English UI with `৳` (BDT/Tk) currency formatting (no bilingual toggle needed).
> 9. Branding & Theme: "Modern Fintech Dark + Light Theme (Material 3) — color-coded wallets (bKash Pink, Nagad Orange, Cash Emerald) + clear Green (Pabo / To Receive) & Coral (Debo / To Pay) badges, named 'HisabMate'"

> Existing Verified Scaffold in `/home/antigravity/iftekhar-codemaster/budget` (`flutter analyze` = 0 issues, `flutter test` = 9/9 passing):
> - `/home/antigravity/iftekhar-codemaster/budget/AGENTS.md` (7 engineering laws & strict non-overlapping file ownership boundaries)
> - `/home/antigravity/iftekhar-codemaster/budget/docs/ARCHITECTURE.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/AGENT_ORCHESTRATION.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_01_FIREBASE_REPOSITORIES.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_02_QUICK_LOG_AND_DASHBOARD.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_03_LENDING_KHATA_AND_SETTLE_UP.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_04_WALLETS_AND_CASHOUT.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_05_BUDGET_AND_ANALYTICS.md`
> - `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/TASK_06_AUTH_QR_AND_REMINDERS.md`

## Follow-up — 2026-12-02T02:13:17Z
execute TASK_01 through TASK_06 together in coordinated waves right here

---
Earlier conversation & environment-restart recovery context (quoted from `/home/antigravity/iftekhar-codemaster/budget`):

> Note on Previous Interrupted Run (Environment Restart Recovery):
> A prior `teamwork` sentinel run (`sentinel_1`) paused due to temporary quota exhaustion and the VM later restarted.
> Existing checkpoints already on disk in `/home/antigravity/iftekhar-codemaster/budget/.agents/teamwork/`:
> - `.agents/teamwork/ORIGINAL_REQUEST.md` (already recorded!)
> - `.agents/teamwork/explorer_survey_2/handoff.md` (40 KB — completed!)
> - `.agents/teamwork/explorer_survey_3/handoff.md` (40 KB — completed!)
> - `.agents/teamwork/spec_miner_survey_1/` (interrupted before writing `handoff.md`)
> - `.agents/teamwork/teamwork_preview_orchestrator_r1/` (interrupted while waiting on `spec_miner_survey_1`)
> Reuse those completed `.agents/teamwork/` artifacts so no work is wasted, complete remaining survey/planning, and execute `TASK_01` through `TASK_06` in coordinated waves!

> Original User Request & Locked-In `/grill-me` Decisions:
> 1. Tech Stack: Flutter 3.50.0 / Dart 3.14.0 (`/opt/flutter/bin/flutter`); uses `package:material_ui/material_ui.dart` instead of deprecated `package:flutter/material.dart`, Riverpod 3.5, GoRouter 18.1, zero `build_runner`.
> 2. Contact & Lending Sync Model: Hybrid + Instant Two-Way Sync (linked app friends sync immediately + offline contacts like Tong Mama).
> 3. Group Scope: Strictly 1-on-1 Contacts Only (no room groups, no bill-splitting, no mess/meal tracker).
> 4. Wallets: Pre-built `Hand Cash` + `bKash` + `Nagad`, plus custom wallets & Cash-Out/Transfer support (including optional bKash/Nagad fee auto-logged as expense).
> 5. Smart Wallet Coupling: Lending reduces Available Money immediately WITHOUT increasing Monthly Budget Spent (`countsTowardBudget: false`); repayments work across any wallet; linked roommate receives instant debt update + 1-tap prompt (`walletApplied` vs `expenseLogged` vs `dismissed`).
> 6. Budget System: Monthly Budget (custom cycle start day) + Daily Safe-to-Spend + Optional Category Limits (`Meal`, `Tong/Snacks`, `Rickshaw`, `Data`, `Print`, `Fees`, etc.).
> 7. Firebase Plan & Auth: 100% Free Firebase Spark Tier — Google Sign-In + Email/Password (+ Hostel Demo Mode fallback), friend linking via QR / 6-char ShortCode / BD phone, pure Offline-First Firestore + Security Rules (no Cloud Functions, no paid SMS OTP).
> 8. Anti-Forgetting Features: 2-Tap Quick-Log Bar (`৳20/৳40/৳50/৳100`), Auto Net-Balance & Partial Settle-Up, WhatsApp/Messenger Receipt Share, Nightly 10 PM Local Reminder.
> 9. Branding & Theme: HisabMate — Modern Fintech Dark + Light Material 3 Theme.
> 10. Task Specs in `/home/antigravity/iftekhar-codemaster/budget/docs/tasks/`: `TASK_01_FIREBASE_REPOSITORIES.md` through `TASK_06_AUTH_QR_AND_REMINDERS.md`, governed by `/home/antigravity/iftekhar-codemaster/budget/AGENTS.md`.

## Follow-up — 2026-12-29T18:38:22Z
Add a delete edit option for Khata (people/contacts )

Context: Repository is `/home/antigravity/iftekhar-codemaster/budget` (HisabMate Flutter app with Neon backend in `backend/` and `lib/data/neon/neon_sync_store.dart`, `lib/features/lending/`).
