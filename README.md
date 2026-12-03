# HisabMate — Hostel Micro-Lending & Personal Budget Tracker

> *"Ten forgotten ৳50 tea/rickshaw loans = ৳500."*  
> **HisabMate** is an offline-first Flutter fintech app built for hostel roommates and students to track **1-on-1 micro-loans (`Pabo` / `Debo`)**, **wallets (`Hand Cash`, `bKash`, `Nagad`, Custom)**, and **monthly budgets (`Safe to Spend Today`)** on the **100% Free Firebase Spark Tier**.

---

## Core Capabilities
- **2-Tap Quick-Log (`< 3s`)**: Pinned hostel friends + `৳20 / ৳40 / ৳50 / ৳100` quick chips.
- **Hybrid 1-on-1 Contacts**: Instant two-way cloud sync between app roommates (`HM304A` code / QR / phone) **plus** offline contacts (like *Tong Mama*).
- **Smart Wallet Coupling**:
  - Lending `৳50` from `bKash` reduces your `bKash` Available Balance immediately **without** inflating your Monthly Spend Budget.
  - Cross-wallet repayments supported (lent via `bKash`, repaid in `Hand Cash`).
  - Synced roommate entries update debt (`Pabo`/`Debo`) immediately while prompting the roommate with a 1-tap choice (`Add to Wallet` vs `Paid Bill For Me -> Log Expense` vs `Debt Only`).
- **Bangladeshi Wallets & Cash-Out Fees**: `Hand Cash`, `bKash`, `Nagad`, Custom Wallets, and Cash-Out fee splitting (`fees_charges` budget tracking).
- **WhatsApp / Messenger Receipt Generator**: Polite itemized breakdown + your `bKash`/`Nagad` number for effortless 1-tap sharing.
- **Nightly 10:00 PM Local Reminder**: Gentle offline ping so you never sleep forgetting a `৳40` / `৳50` loan.
/
---

## Quick Start (Zero Config Required!)

HisabMate ships with **Hostel Demo Mode** pre-seeded with a realistic 6-roommate room (*Iftekhar, Rakib, Tanvir, Sakib, Mehedi, Fahim + Tong Mama*) so developers and AI agents can run & test immediately:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Connecting Live Firebase (100% Free Spark Tier)
1. Create a free Firebase project (Spark Plan — **no billing card required**).
2. Enable **Authentication** -> **Google** and **Email/Password**.
3. Enable **Cloud Firestore** and deploy [`firestore.rules`](firestore.rules) + [`firestore.indexes.json`](firestore.indexes.json).
4. Place `android/app/google-services.json` (and optional `flutterfire configure` options). On startup, [`main.dart`](lib/main.dart) auto-detects Firebase and switches from `BackendMode.mockDemo` to `BackendMode.firebaseLive`.

### Building Standalone Android APK for Hostel Roommates
```bash
flutter build apk --release
# Share build/app/outputs/flutter-apk/app-release.apk via WhatsApp / Nearby Share!
```

---

## Multi-Agent Directive System (Carbon & Neon)

- **[`AGENTS.md`](AGENTS.md)** — Mandatory 7 Engineering Laws (Flutter 3.50 `material_ui`, integer `paisa`, Smart Wallet Coupling, zero `build_runner`).
- **[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** — Layer architecture, Smart Wallet Coupling state table, & Firestore Spark schema.
- **[`docs/AGENT_ORCHESTRATION.md`](docs/AGENT_ORCHESTRATION.md)** — Parallel wave DAG, file-ownership matrix, and copy-paste dispatch prompts for **Carbon** & **Neon**.
- **Task Packs**:
  1. [`TASK_01_FIREBASE_REPOSITORIES.md`](docs/tasks/TASK_01_FIREBASE_REPOSITORIES.md) *(Neon)*
  2. [`TASK_02_QUICK_LOG_AND_DASHBOARD.md`](docs/tasks/TASK_02_QUICK_LOG_AND_DASHBOARD.md) *(Carbon)*
  3. [`TASK_03_LENDING_KHATA_AND_SETTLE_UP.md`](docs/tasks/TASK_03_LENDING_KHATA_AND_SETTLE_UP.md) *(Neon)*
  4. [`TASK_04_WALLETS_AND_CASHOUT.md`](docs/tasks/TASK_04_WALLETS_AND_CASHOUT.md) *(Carbon)*
  5. [`TASK_05_BUDGET_AND_ANALYTICS.md`](docs/tasks/TASK_05_BUDGET_AND_ANALYTICS.md) *(Carbon)*
  6. [`TASK_06_AUTH_QR_AND_REMINDERS.md`](docs/tasks/TASK_06_AUTH_QR_AND_REMINDERS.md) *(Neon)*
