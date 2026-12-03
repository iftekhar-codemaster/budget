# Survey Report & Handoff — UI Feature Slices, Shell, Router & Notifications (`explorer_survey_3`)

**Core Summary**: HisabMate already ships a compiling, end-to-end navigable 4-tab `GoRouter` + Riverpod 3 scaffold (`lib/main.dart`, `lib/app.dart`, `lib/core/router/app_router.dart`, `lib/features/**`) backed by seeded 6-roommate demo data, while all task-specific sub-widgets, `lib/core/notifications/reminder_service.dart`, `auth_screen.dart`, and `qr_scan_screen.dart` remain to be built across `TASK_02`..`TASK_06`. Parallel workers have clean non-overlapping file ownership, **provided** they preserve the 7 public screen constructors/routes wired in `app_router.dart` and the exact text/scroll anchors asserted by the shared `test/widget_test.dart` suite.

---

## 1. Observation

### 1.1 Existing UI, Bootstrap, Notification & Routing Inventory

Every file currently present (or absent) across `lib/main.dart`, `lib/app.dart`, `lib/core/router/**`, `lib/core/notifications/**`, and `lib/features/**` was inspected directly via `view_file` and `find_by_name`:

| Path | Lines | Widget / Symbol & Constructor | Route Path(s) & Navigation Hooks | Riverpod Providers Watched / Read |
|---|---|---|---|---|
| `lib/main.dart` | 1–39 | `Future<void> main()` (`main.dart:9`) | Calls `Firebase.initializeApp()` in `try/catch` (`main.dart:17-22`), sets `BackendMode.firebaseLive` if ready else `BackendMode.mockDemo` (`main.dart:24-28`), mounts `ProviderScope(overrides: [appEnvironmentProvider.overrideWithValue(env)], child: const HisabMateApp())` (`main.dart:30-37`). | Overrides `appEnvironmentProvider` (`main.dart:33`). |
| `lib/app.dart` | 1–26 | `HisabMateApp extends ConsumerWidget`<br>`const HisabMateApp({super.key})` (`app.dart:8-9`) | Root `MaterialApp.router` (`app.dart:16-23`) with `AppTheme.light`, `AppTheme.dark`, `routerConfig: router`. | Watches `appRouterProvider` (`app.dart:13`), `themeModeProvider` (`app.dart:14`). |
| `lib/core/router/app_router.dart` | 1–77 | `_rootNavigatorKey` (`app_router.dart:13`)<br>`appRouterProvider = Provider<GoRouter>(...)` (`app_router.dart:15-76`) | `initialLocation: '/dashboard'` (`app_router.dart:18`). **No `redirect` wired yet.**<br>• `StatefulShellRoute.indexedStack` (`app_router.dart:20-68`) -> `AppShellScreen(navigationShell: navigationShell)`<br>  - Branch 0: `'/dashboard'` -> `const DashboardScreen()` (`app_router.dart:27-30`)<br>  - Branch 1: `'/lending'` -> `const LendingScreen()` (`app_router.dart:35-38`)<br>    - Child: `'contact/:contactId'` (`parentNavigatorKey: _rootNavigatorKey`, full path `'/lending/contact/:contactId'`) -> `ContactLedgerScreen(contactId: contactId)` (`app_router.dart:39-46`)<br>  - Branch 2: `'/wallets'` -> `const WalletsScreen()` (`app_router.dart:51-54`)<br>  - Branch 3: `'/budget'` -> `const BudgetScreen()` (`app_router.dart:59-62`)<br>• Root route: `'/settings'` (`parentNavigatorKey: _rootNavigatorKey`) -> `const ProfileSettingsScreen()` (`app_router.dart:70-73`) | None watched yet inside `appRouterProvider`. |
| `lib/core/notifications/**` | — | **Directory does not exist yet** (verified via `find_by_name` on `lib/core`). | `lib/core/notifications/reminder_service.dart` must be created from scratch by `TASK_06`. | N/A |
| `lib/features/shell/app_shell_screen.dart` | 1–298 | `AppShellScreen extends ConsumerWidget`<br>`const AppShellScreen({super.key, required this.navigationShell})` (`app_shell_screen.dart:10-13`)<br><br>Private sheet: `_QuickActionModal extends ConsumerStatefulWidget` (`app_shell_screen.dart:80-85`) | • `NavigationBar` (`app_shell_screen.dart:27-65`): 4 destinations (`'Home'`, `'Khata'` with pending count `Badge`, `'Wallets'`, `'Budget'`) calling `navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex)` (`app_shell_screen.dart:30-33`).<br>• Extended FAB `'Quick Log'` (`Icons.bolt_rounded`, `app_shell_screen.dart:22-26`) -> `showModalBottomSheet` (`_QuickActionModal`, `app_shell_screen.dart:69-76`); pops via `Navigator.of(context).pop()` (`app_shell_screen.dart:294`). | **Watches**: `debtSummaryProvider` (`:17`), `contactsStreamProvider` (`:106`), `walletsStreamProvider` (`:110`).<br>**Reads**: `activeUidProvider` (`:263`), `contactsStreamProvider` (`:266`), `loanRepositoryProvider` (`:275`), `walletRepositoryProvider` (`:284`). |
| `lib/features/dashboard/presentation/dashboard_screen.dart` | 1–285 | `DashboardScreen extends ConsumerWidget`<br>`const DashboardScreen({super.key})` (`dashboard_screen.dart:12-13`)<br><br>Private helper: `_MetricPill` (`dashboard_screen.dart:248-284`) | Mounted at `'/dashboard'`.<br>• AppBar QR icon (`Icons.qr_code_2_rounded`, tooltip `'Profile, QR & Nightly Reminder'`) -> `context.push('/settings')` (`dashboard_screen.dart:56-60`).<br>• Safe-to-Spend card `ListTile.onTap` -> `context.go('/budget')` (`dashboard_screen.dart:129`).<br>• Active Roommate Balance card `ListTile.onTap` -> `context.push('/lending/contact/${item.contact.id}')` (`dashboard_screen.dart:214-215`). | **Watches**: `appEnvironmentProvider` (`:17`), `totalAvailableBalanceProvider` (`:18`), `debtSummaryProvider` (`:19`), `budgetStatusProvider` (`:20`), `pinnedContactsProvider` (`:21`), `activeUidProvider` (`:22`).<br>**Reads**: `themeModeProvider.notifier` (`:53`), `loanRepositoryProvider` (`:177`). |
| `lib/features/lending/presentation/lending_screen.dart` | 1–248 | `LendingScreen extends ConsumerWidget`<br>`const LendingScreen({super.key})` (`lending_screen.dart:13-14`)<br><br>Private helper: `_PendingResolutionCard` (`lending_screen.dart:176-247`) | Mounted at `'/lending'`.<br>• AppBar add-contact icon (`Icons.person_add_alt_1_rounded`) -> `showDialog` (`_showAddContactDialog`, `lending_screen.dart:25-29, 108-173`).<br>• Contact card `ListTile.onTap` -> `context.push('/lending/contact/${summary.contact.id}')` (`lending_screen.dart:47-48`). | **Watches**: `debtSummaryProvider` (`:18`), `activeUidProvider` (`:19`).<br>**Reads**: `contactRepositoryProvider` (`:143`), `authRepositoryProvider` (`:144`), `activeUidProvider` (`:161`), `loanRepositoryProvider` (`:210, :221, :232`). |
| `lib/features/lending/presentation/contact_ledger_screen.dart` | 1–173 | `ContactLedgerScreen extends ConsumerWidget`<br>`const ContactLedgerScreen({super.key, required this.contactId})` (`contact_ledger_screen.dart:18-21`) | Mounted at `'/lending/contact/:contactId'` on `_rootNavigatorKey` (`app_router.dart:39-46`).<br>• AppBar share button (`Icons.share_rounded`) -> directly invokes `SharePlus.instance.share(ShareParams(text: text))` (`contact_ledger_screen.dart:63-75`). | **Watches**: `activeUidProvider` (`:25`), `currentUserProvider` (`:26`), `contactsStreamProvider` (`:30`), `allLoanEntriesStreamProvider` (`:42`).<br>**Reads**: `loanRepositoryProvider` (`:120`). |
| `lib/features/wallets/presentation/wallets_screen.dart` | 1–217 | `WalletsScreen extends ConsumerWidget`<br>`const WalletsScreen({super.key})` (`wallets_screen.dart:11-12`) | Mounted at `'/wallets'`.<br>• AppBar `'Cash-Out / Transfer'` (`Icons.currency_exchange_rounded`) -> `showDialog` (`_showTransferDialog`, `wallets_screen.dart:29-33, 107-167`).<br>• AppBar `'Add Income / Allowance'` (`Icons.add_card_rounded`) -> `showDialog` (`_showIncomeDialog`, `wallets_screen.dart:34-38, 169-215`). | **Watches**: `walletsStreamProvider` (`:16`), `transactionsStreamProvider` (`:20`).<br>**Reads**: `walletRepositoryProvider` (`:151, :201`), `activeUidProvider` (`:152, :202`). |
| `lib/features/budget/presentation/budget_screen.dart` | 1–180 | `BudgetScreen extends ConsumerWidget`<br>`const BudgetScreen({super.key})` (`budget_screen.dart:11-12`) | Mounted at `'/budget'`.<br>• AppBar `'Edit Monthly Cap'` (`Icons.edit_calendar_rounded`) -> `showDialog` (`_showEditBudgetCap`, `budget_screen.dart:29-33, 133-179`). | **Watches**: `budgetStatusProvider` (`:16`).<br>**Reads**: `activeBudgetStreamProvider` (`:161`), `budgetRepositoryProvider` (`:166`), `activeUidProvider` (`:167`). |
| `lib/features/auth/presentation/profile_settings_screen.dart` | 1–108 | `ProfileSettingsScreen extends ConsumerWidget`<br>`const ProfileSettingsScreen({super.key})` (`profile_settings_screen.dart:13-14`) | Mounted at `'/settings'` on `_rootNavigatorKey` (`app_router.dart:70-73`).<br>• `'Copy Code (${user.shortCode})'` button copies code to `Clipboard` + `SnackBar` (`profile_settings_screen.dart:61-72`).<br>• **Missing files**: `auth_screen.dart` and `qr_scan_screen.dart` do not exist yet. | **Watches**: `currentUserProvider` (`:18`).<br>**Reads**: `authRepositoryProvider` (`:89`). |

### 1.2 Shared Baseline Test & Code-Hygiene Observations

1. **Shared Baseline Widget Test (`test/widget_test.dart:1-45`)**:
   - Mounts `const ProviderScope(child: HisabMateApp())` (`test/widget_test.dart:10-14`), which uses the default `appEnvironmentProvider` value `BackendMode.mockDemo` (`lib/data/providers/repository_providers.dart:21-26`) and `InMemoryHostelStore` seeded via `HostelSeedData` (`lib/data/mock/hostel_seed_data.dart:15-349`).
   - Asserts exact text matches across all 4 tabs:
     - Home tab (`'/dashboard'`): `find.text('HisabMate')`, `find.text('৳2,910')`, `find.text('Pabo (To Receive)')`, `find.text('৳500')` (`findsOneWidget` each, `test/widget_test.dart:18-21`); then drags `find.byType(ListView).first` by `Offset(0, -300)` and asserts `find.text('Pabo ৳500')` (`findsOneWidget`, `test/widget_test.dart:24-26`).
     - Khata tab: taps `find.text('Khata')` and asserts `find.text('1-on-1 Khata (Pabo / Debo)')` (`findsOneWidget`, `test/widget_test.dart:29-31`).
     - Wallets tab: taps `find.text('Wallets')` and asserts `find.text('bKash')` (`findsOneWidget`) and `find.text('Hand Cash')` (`findsOneWidget`, `test/widget_test.dart:34-37`).
     - Budget tab: taps `find.text('Budget')` and asserts `find.text('Monthly Budget & Spending')` (`findsOneWidget`, `test/widget_test.dart:40-42`).
2. **Pre-Existing `AGENTS.md` Law 1 Violations in Scaffolded UI Files**:
   - `AGENTS.md` Law 1 mandates: *"Always annotate empty fallback lists explicitly (`const <MyType>[]`, never `const []`)"*.
   - Untyped `const []` currently appears in:
     - `lib/features/shell/app_shell_screen.dart:108, 112, 268`
     - `lib/features/wallets/presentation/wallets_screen.dart:18, 22`
     - `lib/data/providers/repository_providers.dart:143` (owned by `TASK_01`)
3. **Flutter 3.50 API Conventions Observed in Codebase**:
   - All UI files import `package:material_ui/material_ui.dart` (`pubspec.yaml:33`).
   - `DropdownButtonFormField` uses `initialValue:` (`app_shell_screen.dart:196, 213, 226`) rather than deprecated `value:`.
   - `Color` translucency uses `.withAlpha(...)` (`dashboard_screen.dart:34, 115, 264`) rather than deprecated `.withOpacity(...)`.
   - All native/feature packages needed by `TASK_03` and `TASK_06` (`share_plus: ^13.3.1`, `qr_flutter: ^4.1.0`, `mobile_scanner: ^7.5.0`, `flutter_local_notifications: ^23.0.4`, `timezone: ^0.11.2`, `google_sign_in: ^7.2.0`) are already declared in `pubspec.yaml:43-51`.

---

## 2. Logic Chain

### 2.1 Per-Task Gap Analysis (`TASK_02` .. `TASK_06`)

Comparing the observed scaffold files against `docs/tasks/TASK_02_*.md` through `TASK_06_*.md` yields the exact delta each feature agent must build:

#### `TASK_02` — Sub-3-Second 2-Tap Quick-Log & Home Dashboard Polish
- **Owned Write Paths**: `lib/features/dashboard/**`, `lib/features/shell/app_shell_screen.dart`, `test/features/dashboard_test.dart` (`TASK_02:4-7`).
- **Already Scaffolded**:
  - `DashboardScreen` (`dashboard_screen.dart:12-246`) with `'DEMO'` badge, theme toggle, `/settings` button, basic Available Money + Pabo/Debo card, Safe-to-Spend tile, hardcoded `৳50` + `'wallet_cash'` horizontal roommate strip, and top-5 Active Roommate Balances list.
  - `AppShellScreen` (`app_shell_screen.dart:10-297`) with 4-tab `NavigationBar`, pending count `Badge` on `'Khata'`, `'Quick Log'` FAB, and 2-mode (`1-on-1 Loan` / `My Expense`) `_QuickActionModal`.
- **Must Be Built / Upgraded**:
  1. **Create `lib/features/dashboard/presentation/widgets/net_worth_hero_card.dart`** (`TASK_02:21-22`): Watch `walletsStreamProvider` (not currently watched in `DashboardScreen`) to render horizontal mini-pills for each individual wallet's balance & brand color (`AppColors.bkashPink`, `AppColors.nagadOrange`, `AppColors.handCashEmerald`), **Available Now** (`totalAvailableBalanceProvider`), AND **Effective Money** (`availablePaisa + debtSummary.netPositionPaisa` = `Available + Pabo - Debo`).
  2. **Create `lib/features/dashboard/presentation/widgets/two_tap_roommate_bar.dart`** (`TASK_02:23-25`): Selectable preset chips (`৳20`, `৳30`, `৳40`, `৳50`, `৳100` from `QuickPresets.microAmountsPaisa`, defaulting to `৳50`) + quick wallet pill toggle (`Hand Cash` vs `bKash`). Tapping a pinned roommate logs `"Lent <selectedPreset> to <Roommate>"` from the selected wallet, captures the returned `LoanEntry` from `loanRepository.recordLoan(...)` (`lib/domain/repositories/loan_repository.dart:16`), and shows a `SnackBar` with a 4-second **`UNDO`** `SnackBarAction` calling `loanRepository.softDeleteEntry(currentUid: uid, entry: createdEntry)` *(Note: also verify whether wallet balance rollback or soft-delete behavior is expected — `InMemoryHostelStore.softDeleteEntry` at `in_memory_repositories.dart:678-689` marks `entry.isDeleted = true` so Rakib's `Pabo` reverts from `৳550` back to `৳500` as tested in `TASK_02:32`)*.
  3. **Upgrade `_QuickActionModal` in `lib/features/shell/app_shell_screen.dart`** (`TASK_02:26-28`):
     - Expand from 2 modes (`bool _isLoanMode`) to **3 modes**: `1-on-1 Loan`, `My Expense`, and `Repayment` (invoking `loanRepository.recordRepayment(...)`).
     - Add 1-tap hostel note chips (`"Tong tea"`, `"Rickshaw"`, `"Photocopy"`, `"Meal"`, `"Recharge"`) populating `_noteCtrl`.
     - Fix untyped `const []` at lines 108, 112, 268 to `const <ContactPerson>[]` and `const <Wallet>[]`.
  4. **Add Unified Recent Hostel Activity Feed** on `DashboardScreen` (`TASK_02:29-30`): Watch `transactionsStreamProvider` and `allLoanEntriesStreamProvider`, merge/sort latest 8 combined personal expenses & 1-on-1 loans with semantic badges.
  5. **Create `test/features/dashboard_test.dart`** (`TASK_02:31-33`): Verify 2-tap roommate lending (`৳50` increases Rakib's `Pabo` from `৳500` to `৳550`) and `UNDO` `SnackBarAction` reverting it to `৳500`.

#### `TASK_03` — 1-on-1 Khata, Counterparty Wallet Prompt, Partial Settle-Up & WhatsApp Receipt
- **Owned Write Paths**: `lib/features/lending/**`, `test/features/lending_test.dart` (`TASK_03:4-6`).
- **Already Scaffolded**:
  - `LendingScreen` (`lending_screen.dart:13-174`) with Add Contact dialog (ShortCode/Phone directory lookup + offline fallback), hardcoded `_PendingResolutionCard` (`wallet_cash` / `tong_snacks` only), and unfiltered contact list.
  - `ContactLedgerScreen` (`contact_ledger_screen.dart:18-172`) with chronological entry list, hardcoded full-only `'Settle Up'` button into `'wallet_cash'`, and direct `SharePlus` call without preview.
- **Must Be Built / Upgraded**:
  1. **Upgrade `LendingScreen` (`lending_screen.dart`)** (`TASK_03:20-23`):
     - Add summary header bar showing `Total Pabo` (`debtSummary.totalPaboPaisa`), `Total Debo` (`debtSummary.totalDeboPaisa`), and `Net Position` (`debtSummary.netPositionPaisa`).
     - Add filter chips: `All`, `Pabo (Owes Me)`, `Debo (I Owe)`, `Synced Friends`, `Offline Contacts` + live search bar filtering by `displayName` / `shortCode` / `phoneNormalized`.
     - Add Pin/Unpin star toggle (`contactRepository.togglePin(uid: uid, contactId: contact.id, isPinned: !contact.isPinned)`) on each contact tile.
  2. **Create `lib/features/lending/presentation/widgets/counterparty_resolution_card.dart`** (`TASK_03:24-25`):
     - Replace hardcoded `_PendingResolutionCard` (`'wallet_cash'` / `'tong_snacks'`) with an interactive prompt/sheet letting the user choose **which exact wallet** (from `walletsStreamProvider`: `Hand Cash`, `bKash`, `Nagad`, Custom) for `CounterpartyResolution.walletApplied`, OR **which exact expense category** (from `DefaultCategories.all`: `Tea & Snacks`, `Meal & Dining`, `Rickshaw`, etc.) for `CounterpartyResolution.expenseLogged`, OR `CounterpartyResolution.dismissed`.
  3. **Upgrade `ContactLedgerScreen` (`contact_ledger_screen.dart`)** (`TASK_03:26-34`):
     - Show wallet badge (`creatorWalletId` mapped against `walletsStreamProvider`), sync badge (`Synced` vs `Local` via `entry.isSharedSynced`), and `Disputed` warning badge + `disputeReason` when `entry.isDisputed`.
     - Replace instant hardcoded `'Settle Up'` callback (`contact_ledger_screen.dart:118-129`) with a **Partial OR Full Settle-Up Bottom Sheet**: pre-fills `netPaisa.abs()` for 1-tap full settlement (`isFullSettlement: amount == netPaisa.abs()`), allows typing any partial amount (`0 < amount <= netPaisa.abs()`), and allows selecting **any wallet** from `walletsStreamProvider`.
     - Add per-entry long-press / overflow (`PopupMenuButton`) actions: `Flag Mistake / Dispute` (prompts for reason -> `loanRepository.flagDispute`) and `Delete Entry` (confirmation -> `loanRepository.softDeleteEntry`).
     - Replace direct `SharePlus` tap with a **WhatsApp / Messenger Receipt Preview Modal** displaying `ReceiptFormatter.buildContactLedgerMessage(...)` in a styled receipt card with `Copy Text` (`Clipboard.setData`) and `Share via WhatsApp / Apps` (`SharePlus.instance.share`) buttons.
  4. **Create `test/features/lending_test.dart`** (`TASK_03:35-37`): Test partial repayment (`৳500 -> ৳300`), Counterparty Resolution wallet/category selection, and dispute flagging.

#### `TASK_04` — Branded Wallets (`Cash` / `bKash` / `Nagad`) & Cash-Out Fee Engine
- **Owned Write Paths**: `lib/features/wallets/**`, `test/features/wallets_test.dart` (`TASK_04:4-6`).
- **Already Scaffolded**:
  - `WalletsScreen` (`wallets_screen.dart:11-216`) with plain `ListTile` wallet cards, basic hardcoded `bKash -> Hand Cash` transfer dialog, hardcoded `bKash` income dialog, and unfiltered top-15 transaction list.
- **Must Be Built / Upgraded**:
  1. **Create `lib/features/wallets/presentation/widgets/wallet_brand_card.dart`** (`TASK_04:19-22`):
     - Fintech branded cards styled with `AppColors.bkashPink`, `AppColors.nagadOrange`, `AppColors.handCashEmerald`, and custom colors (`wallet.color`).
     - Quick action buttons on each card: `+ Expense` (`walletRepository.logExpense` pre-selecting that wallet), `+ Allowance/Income` (`walletRepository.logIncome` pre-selecting that wallet), and `Cash-Out / Transfer` (opening `WalletTransferSheet` pre-selecting that wallet).
     - `+ Create Custom Wallet` modal invoking `walletRepository.createCustomWallet(...)` (with name, optional account number, initial balance in Taka -> paisa, custom color).
  2. **Create `lib/features/wallets/presentation/widgets/wallet_transfer_sheet.dart`** (`TASK_04:23-29`):
     - Stateful bottom sheet allowing **any** `From Wallet` and **any** `To Wallet` (preventing `fromWalletId == toWalletId`).
     - Auto-suggest `1.85%` (`QuickPresets.suggestedBkashCashOutRate`) when `bKash -> Hand Cash`, `1.25%` (`QuickPresets.suggestedNagadCashOutRate`) when `Nagad -> Hand Cash`, plus a `৳0` fee toggle and editable custom fee field.
     - Live summary preview before confirming:
       - `"Deduct from <From>: <Money.format(amt + fee)>"` (e.g. `"Deduct from bKash: ৳1,018.50"`)
       - `"Add to <To>: +<Money.format(amt)>"` (e.g. `"Add to Hand Cash: +৳1,000"`)
       - `"Logged in Budget (Fees): <Money.format(fee)>"` (e.g. `"Logged in Budget (Fees): ৳18.50"`)
  3. **Add Filterable Wallet Ledger** on `WalletsScreen` (`TASK_04:30-31`):
     - Filter `WalletTransaction` items by wallet and by transaction group (`Expenses`, `Income`, `Loans`, `Transfers`), and fix untyped `const []` at `wallets_screen.dart:18, 22`. *(CRITICAL: see Section 2.2 `test/widget_test.dart` collision warning regarding `'bKash'` / `'Hand Cash'` text uniqueness!)*
  4. **Create `test/features/wallets_test.dart`** (`TASK_04:32-34`): Test custom wallet creation and `bKash -> Hand Cash` transfer + fee math in the UI.

#### `TASK_05` — Monthly Hostel Budget, Cycle Day & Category Analytics
- **Owned Write Paths**: `lib/features/budget/**`, `test/features/budget_test.dart` (`TASK_05:4-6`).
- **Already Scaffolded**:
  - `BudgetScreen` (`budget_screen.dart:11-179`) with linear progress bar card, category list showing spent/sub-limit text, and a simple dialog editing only `totalLimitPaisa`.
- **Must Be Built / Upgraded**:
  1. **Create `lib/features/budget/presentation/widgets/safe_to_spend_gauge.dart`** (`TASK_05:20-24`):
     - Zero-dependency `CustomPainter` circular/arc gauge displaying `Safe Today` (`Money.format(status.safeToSpendTodayPaisa)`), `Spent Today` (`Money.format(status.spentTodayPaisa)` — turning `AppColors.warningAmber` / `AppColors.deboCoral` when `spentTodayPaisa > safeToSpendTodayPaisa`), `Remaining Cycle Allowance` (`status.remainingBudgetPaisa`), and `Remaining Days` (`status.remainingDaysInCycle`).
  2. **Create `lib/features/budget/presentation/widgets/budget_plan_editor_sheet.dart`** (`TASK_05:25-28`):
     - Edit overall monthly cap (`totalLimitPaisa`).
     - Edit `budgetCycleStartDay` (`1..28`): update `AppUser` via `authRepository.updateProfile(user.copyWith(budgetCycleStartDay: newDay))`, compute updated cycle window via `LedgerCalculator.activeCycleWindow(referenceDate: DateTime.now(), cycleStartDay: newDay)`, and save the updated `BudgetPlan` (with updated `startDate`, `endDate`, and `cycleKey` if changed) via `budgetRepository.saveBudgetPlan(...)`.
     - Set or clear optional per-category sub-limits (`Map<String, int> categoryLimitsPaisa`) across `DefaultCategories.all`.
  3. **Add Visual Donut/Bar Chart & Category Sub-Limit Progress Bars** (`TASK_05:29-30`):
     - `CustomPainter` proportionate visual breakdown of `status.categorySpentPaisa` + per-category progress bars for categories with sub-limits (highlighting `spent > subLimit` in `AppColors.deboCoral`).
  4. **Create `test/features/budget_test.dart`** (`TASK_05:31-33`): Verify monthly cap updates, category sub-limit overspend warnings, and that loans never appear in category spending.

#### `TASK_06` — Auth Gate, Camera QR Friend Linking & Nightly 10 PM Reminder
- **Owned Write Paths**: `lib/features/auth/**`, `lib/core/notifications/**`, `lib/core/router/app_router.dart`, `test/features/auth_settings_test.dart` (`TASK_06:4-8`).
- **Already Scaffolded**:
  - `ProfileSettingsScreen` (`profile_settings_screen.dart:13-107`) showing `QrImageView`, copy shortCode button, basic reminder `SwitchListTile` (updates `AppUser.nightlyReminderEnabled` only, no notification scheduling or time picker), and read-only `bkashNumber` tile.
  - `app_router.dart` (`app_router.dart:15-76`) with shell routes + `/settings`, no `/auth` or `/settings/scan-qr` routes, and no auth `redirect`.
- **Must Be Built / Upgraded**:
  1. **Create `lib/core/notifications/reminder_service.dart`** (`TASK_06:21-25`):
     - Wrap `FlutterLocalNotificationsPlugin` + `timezone` (`tz.initializeTimeZones()`, `zonedSchedule` with `DateTimeComponents.time`).
     - Default daily `22:00` notification: title `"Forgot any ৳40/৳50 today?"`, body `"Tap to quick-log hostel tea, rickshaw, or friend loans in 2 seconds."`
     - Catch/guard `MissingPluginException` / `UnimplementedError` / platform checks so widget tests (`flutter test`) never fail on missing native channels. Expose a Riverpod provider (e.g., `reminderServiceProvider`) for clean testability/mocking.
  2. **Create `lib/features/auth/presentation/auth_screen.dart` & Update `lib/core/router/app_router.dart`** (`TASK_06:26-31`):
     - Build Fintech welcome screen with:
       1. `Continue with Google` (`authRepository.signInWithGoogle()`)
       2. `Sign in / Register with Email` (`signInWithEmail` / `registerWithEmail` with `displayName`, `email`, `password`, optional `phone` & `bkashNumber`)
       3. `Try Instant Hostel Demo Mode` (sets a demo-bypass state / signs in demo user and routes to `/dashboard`).
     - Add `/auth` route (and optional `/settings/scan-qr` route) in `app_router.dart` and add `redirect`:
       - When `env.backendMode == BackendMode.firebaseLive` (and Demo Mode bypass was not explicitly activated by the user) and `currentUser == null`, redirect to `'/auth'`.
       - When `env.backendMode == BackendMode.mockDemo`, do **NOT** redirect away from `'/dashboard'` on startup (preserving `test/widget_test.dart` and instant Hostel Demo launch!).
  3. **Create `lib/features/auth/presentation/qr_scan_screen.dart` & Upgrade `profile_settings_screen.dart`** (`TASK_06:32-34`):
     - Parse `hisabmate://connect?uid=...&code=...&name=...` (provide a pure static helper, e.g. `ConnectQrParser.tryParse(String raw)`, for deterministic unit/widget tests alongside `MobileScanner`). Look up target user via `contactRepository.lookupAppUserByCodeOrPhone(parsed.shortCode)` and call `contactRepository.linkAppUserContact(currentUser: currentUser, targetUser: found)`!
     - Upgrade `ProfileSettingsScreen` with editable form/sheet for `displayName`, `phoneNormalized` (normalized via `IdGenerator.normalizeBdPhone`), `bkashNumber`, and `nagadNumber` persisted via `authRepository.updateProfile(...)`, plus custom reminder time picker (`showTimePicker` updating `nightlyReminderHour` / `nightlyReminderMinute` + rescheduling `ReminderService`) and Sign Out button.
  4. **Create `test/features/auth_settings_test.dart`** (`TASK_06:35-37`): Test QR URI parsing, profile bKash number update, and reminder toggle/time state.

---

### 2.2 Cross-Slice Interface Contracts (MUST NOT BREAK IN PARALLEL WAVES)

Because `TASK_02` owns `app_shell_screen.dart`, `TASK_06` owns `app_router.dart` + `auth/**`, and `TASK_03`/`TASK_04`/`TASK_05` own `lending/**`, `wallets/**`, and `budget/**` concurrently, all workers MUST honor the following frozen public contracts:

#### A. Frozen Screen Constructors & File Paths Imported by `lib/core/router/app_router.dart` (`TASK_06`)

| Owning Task | Exact Import Path (relative to `lib/core/router/app_router.dart`) | Required Public Class & `const` Constructor Signature | Bound GoRouter Path |
|---|---|---|---|
| `TASK_02` | `../../features/shell/app_shell_screen.dart` | `AppShellScreen({Key? key, required StatefulNavigationShell navigationShell})` (`const`) | `StatefulShellRoute.indexedStack` builder |
| `TASK_02` | `../../features/dashboard/presentation/dashboard_screen.dart` | `DashboardScreen({Key? key})` (`const`) | `'/dashboard'` (Branch 0) |
| `TASK_03` | `../../features/lending/presentation/lending_screen.dart` | `LendingScreen({Key? key})` (`const`) | `'/lending'` (Branch 1) |
| `TASK_03` | `../../features/lending/presentation/contact_ledger_screen.dart` | `ContactLedgerScreen({Key? key, required String contactId})` (`const`) | `'/lending/contact/:contactId'` (`_rootNavigatorKey`) |
| `TASK_04` | `../../features/wallets/presentation/wallets_screen.dart` | `WalletsScreen({Key? key})` (`const`) | `'/wallets'` (Branch 2) |
| `TASK_05` | `../../features/budget/presentation/budget_screen.dart` | `BudgetScreen({Key? key})` (`const`) | `'/budget'` (Branch 3) |
| `TASK_06` | `../../features/auth/presentation/profile_settings_screen.dart` | `ProfileSettingsScreen({Key? key})` (`const`) | `'/settings'` (`_rootNavigatorKey`) |
| `TASK_06` | `../../features/auth/presentation/auth_screen.dart` *(new)* | `AuthScreen({Key? key})` (`const`) | `'/auth'` (`_rootNavigatorKey`) |
| `TASK_06` | `../../features/auth/presentation/qr_scan_screen.dart` *(new)* | `QrScanScreen({Key? key})` (`const`) | `'/settings/scan-qr'` or pushed via `MaterialPageRoute` / `GoRoute` |

> **Note on `AppShellScreen` (`TASK_02`)**: `lib/features/shell/app_shell_screen.dart` does **NOT** import any feature screens directly — it renders `body: navigationShell` (`app_shell_screen.dart:21`) and delegates tab switching to `navigationShell.goBranch(index, ...)` (`app_shell_screen.dart:30-33`). `TASK_06` must keep the 4 `StatefulShellBranch` entries in `app_router.dart` in the exact order `[0: '/dashboard', 1: '/lending', 2: '/wallets', 3: '/budget']`.

#### B. Frozen Cross-Slice Navigation URLs Invoked Across Screens

- `DashboardScreen` (`TASK_02`) calls:
  - `context.push('/settings')` (`dashboard_screen.dart:58`) -> must resolve to `ProfileSettingsScreen` (`TASK_06`).
  - `context.go('/budget')` (`dashboard_screen.dart:129`) -> must resolve to `BudgetScreen` (`TASK_05`).
  - `context.push('/lending/contact/${item.contact.id}')` (`dashboard_screen.dart:215`) -> must resolve to `ContactLedgerScreen(contactId: ...)` (`TASK_03`).
- `LendingScreen` (`TASK_03`) calls:
  - `context.push('/lending/contact/${summary.contact.id}')` (`lending_screen.dart:48`) -> must resolve to `ContactLedgerScreen(contactId: ...)` (`TASK_03`).

#### C. Frozen `test/widget_test.dart` Regression Contract (CRITICAL FOR ALL AGENTS!)

Because `test/widget_test.dart` is outside every task's owned paths and runs on every `flutter test`, **all parallel workers MUST preserve these exact UI invariants**:
1. **`TASK_06` (`app_router.dart`)**: When `appEnvironmentProvider` has `BackendMode.mockDemo`, `initialLocation` MUST remain `'/dashboard'` with **zero redirect** to `'/auth'`.
2. **`TASK_02` (`app_shell_screen.dart` & `dashboard_screen.dart`)**:
   - Bottom `NavigationDestination` labels MUST remain `'Home'`, `'Khata'`, `'Wallets'`, `'Budget'`.
   - Before scrolling on `DashboardScreen`, `'HisabMate'`, `'৳2,910'`, `'Pabo (To Receive)'`, and `'৳500'` MUST each appear **exactly once** (`findsOneWidget` in `test/widget_test.dart:18-21`)! *(Do not duplicate `'৳2,910'` or `'৳500'` in a second visible widget above the fold, and keep the exact label `'Pabo (To Receive)'`!)*
   - Outer scrollable on `DashboardScreen` MUST remain a vertical `ListView` (`find.byType(ListView).first`), and dragging it by `Offset(0, -300)` MUST reveal `'Pabo ৳500'` (`findsOneWidget` in `test/widget_test.dart:24-26`).
3. **`TASK_03` (`lending_screen.dart`)**: Keep `'1-on-1 Khata (Pabo / Debo)'` (`findsOneWidget` in `test/widget_test.dart:31`).
4. **`TASK_04` (`wallets_screen.dart`) — HIGH-RISK COLLISION TRAP**:
   - `test/widget_test.dart:36-37` asserts `expect(find.text('bKash'), findsOneWidget)` and `expect(find.text('Hand Cash'), findsOneWidget)`!
   - When `TASK_04` adds wallet filter chips (`TASK_04:31`), if a filter chip uses `Text('bKash')` or `Text('Hand Cash')` while `WalletBrandCard` also renders `Text('bKash')` and `Text('Hand Cash')`, `findsOneWidget` **WILL FAIL** (finding 2 widgets)!
   - **Mitigation for `TASK_04`**: Render wallet card titles as `'bKash'` and `'Hand Cash'` (1 match each), and label the ledger filter chips distinctly (e.g., `'All Wallets'`, `'Cash Only'`, `'bKash Only'`, `'Nagad Only'` or use a `DropdownButton`/`SegmentedButton` with distinct labels such as `'bKash Tx'` / `'Cash Tx'`).
5. **`TASK_05` (`budget_screen.dart`)**: Keep `'Monthly Budget & Spending'` (`findsOneWidget` in `test/widget_test.dart:42`).

---

### 2.3 Opaque-Box E2E Entry Points (End-User Widget Test Guide)

From an opaque-box E2E or widget test perspective, HisabMate is mounted and driven as follows:

1. **Mounting the App in Demo Mode (Zero Firebase Keys Needed)**:
   ```dart
   await tester.pumpWidget(
     const ProviderScope(
       child: HisabMateApp(),
     ),
   );
   await tester.pumpAndSettle();
   ```
   - `appEnvironmentProvider` defaults to `AppEnvironment(backendMode: BackendMode.mockDemo, isFirebaseInitialized: false)` (`repository_providers.dart:21-26`).
   - Each `ProviderScope` creates a fresh, isolated `InMemoryHostelStore` (`repository_providers.dart:46-48`) pre-populated by `HostelSeedData` (`hostel_seed_data.dart:15-349`). To inject deterministic dates in tests, override `inMemoryStoreProvider.overrideWithValue(InMemoryHostelStore(seedClock: fixedNow))`.

2. **Deterministic Seeded State Available Immediately on Launch (`HostelSeedData`)**:
   - **Active Demo User**: `Iftekhar` (`uid: 'uid_iftekhar'`, `shortCode: 'HM304A'`, `bkashNumber: '01711223344'`, `budgetCycleStartDay: 1`, `nightlyReminderEnabled: true`, `22:00`).
   - **Discoverable Directory User (Not Yet Linked)**: `Nayeem (Room 305)` (`uid: 'uid_nayeem_305'`, `shortCode: 'HM305A'`, `phoneNormalized: '01799887766'`) — ideal target for testing QR scan (`hisabmate://connect?uid=uid_nayeem_305&code=HM305A&name=Nayeem%20(Room%20305)`) or ShortCode lookup!
   - **3 Seeded Wallets (`Total Available = ৳2,910`)**:
     - `Hand Cash` (`wallet_cash`): `৳640` (`64000` paisa)
     - `bKash` (`wallet_bkash`): `৳1,850` (`185000` paisa)
     - `Nagad` (`wallet_nagad`): `৳420` (`42000` paisa)
   - **6 Seeded Contacts & Initial Debt (`Total Pabo = ৳500`, `Total Debo = ৳80`, `Net = +৳420`, `Effective Money = ৳3,330`)**:
     - `Rakib` (`c_rakib`, synced, pinned): **Pabo `৳500`** across 10 micro-loans (`seed_rakib_0`..`9`).
     - `Tanvir` (`c_tanvir`, synced, pinned): **Debo `৳50`** with `counterpartyResolution == CounterpartyResolution.pending` (`seed_tanvir_pending`, triggers `'1'` badge on `'Khata'` tab and pending resolution card).
     - `Tong Mama (Gate-2)` (`c_tong_mama`, offline, pinned): **Debo `৳30`** (`seed_tong_1`).
     - `Sakib` (`c_sakib`, synced, pinned), `Mehedi` (`c_mehedi`, synced, pinned), `Fahim` (`c_fahim`, synced, **unpinned**): `৳0` settled.
   - **Seeded Monthly Budget & Transactions**:
     - `totalLimitPaisa`: `৳6,000` (`600000` paisa); sub-limits: `meal_dining: ৳3,000`, `tong_snacks: ৳700`, `transport: ৳600`, `mobile_data: ৳500`.
     - Cycle budget-counting spending (`countsTowardBudget == true`): `৳1,250` (Meal, 3d ago) + `৳210` (Tong, 1d ago) + `৳80` (Rickshaw, today) + `৳18.50` (bKash Cash-Out fee, 2d ago) = **`৳1,558.50`** *(when `now.day >= 4`; note boundary caveat in Section 3 if `seedClock` is day 1..3 of month!)*. Non-budget income: `৳5,000` (Allowance, 6d ago).

3. **End-User Navigation Anchors**:
   - **Bottom Navigation Bar (`NavigationBar`)**: Tap `find.text('Home')` (`'/dashboard'`), `find.text('Khata')` (`'/lending'`), `find.text('Wallets')` (`'/wallets'`), `find.text('Budget')` (`'/budget'`).
   - **Global Quick-Log FAB**: Tap `find.text('Quick Log')` (or `find.byIcon(Icons.bolt_rounded)`) on any of the 4 shell tabs to open the modal bottom sheet.
   - **Profile / QR / Reminders Screen (`'/settings'`)**: Tap `find.byTooltip('Profile, QR & Nightly Reminder')` (or `find.byIcon(Icons.qr_code_2_rounded)`) in `DashboardScreen` AppBar.
   - **Contact Itemized Ledger (`'/lending/contact/:contactId'`)**: Tap a contact tile on `LendingScreen` (or scroll `DashboardScreen` and tap `'Rakib'`).
   - **Testing Live Auth Redirect (`'/auth'`)**: Override `appEnvironmentProvider.overrideWithValue(const AppEnvironment(backendMode: BackendMode.firebaseLive, isFirebaseInitialized: false))` + mock/in-memory signed-out `authRepositoryProvider` (where `watchCurrentUser()` yields `null`) to test `AuthScreen` redirect and `"Try Instant Hostel Demo Mode"`.

---

## 3. Caveats

1. **Date-Sensitive Seeded Transactions Near Month Start (`HostelSeedData.initialTransactions`)**:
   - `HostelSeedData.initialTransactions(now)` (`hostel_seed_data.dart:291-348`) uses `now.subtract(const Duration(days: 3))` (`৳1,250` meal), `days: 2` (`৳18.50` fee), and `days: 1` (`৳210` tong). Because `demoUser.budgetCycleStartDay == 1`, if `DateTime.now()` is on the 1st–3rd of a calendar month, transactions subtracted into the prior month fall before `plan.startDate` and are excluded by `LedgerCalculator.computeBudgetStatus` (`ledger_calculator.dart:251-254`). Widget tests in `TASK_05` (`test/features/budget_test.dart`) should pass a mid-month `seedClock` (e.g., `DateTime(2026, 12, 15, 14, 0)`) via `inMemoryStoreProvider.overrideWithValue(InMemoryHostelStore(seedClock: ...))` so cycle spending is 100% deterministic regardless of calendar day!
2. **Demo Mode Bypass Ownership Boundary (`TASK_01` vs `TASK_06`)**:
   - `TASK_01` owns `lib/data/providers/repository_providers.dart` while `TASK_06` owns `lib/core/router/app_router.dart` and `lib/features/auth/**`. In `TASK_06`, if a user in `BackendMode.firebaseLive` taps `"Try Instant Hostel Demo Mode"` on `AuthScreen`, `TASK_06` cannot edit `repository_providers.dart` unless coordinated. If `TASK_06` exposes a demo-bypass notifier in `lib/features/auth/` (checked by `app_router.dart`), or if `TASK_01` only switches to `Firestore*Repository` when `env.isFirebaseInitialized == true` (note `main.dart:24-28` only sets `BackendMode.firebaseLive` when `firebaseReady == true`), then whenever Firebase keys are absent (`firebaseReady == false`), `env.backendMode` is already `BackendMode.mockDemo` (`InMemoryHostelStore`). If someone signs out in Demo Mode (`_currentUser = null`) and lands on `AuthScreen`, tapping `"Try Instant Hostel Demo Mode"` can simply call `ref.read(authRepositoryProvider).signInWithGoogle()` (which restores `HostelSeedData.demoUser` in `InMemoryHostelStore`, `in_memory_repositories.dart:106-110`) and `context.go('/dashboard')`!
3. **Out-of-Scope Areas Not Deep-Inspected**:
   - Native Android/iOS Gradle/Info.plist manifests (`android/**`, `ios/**`) and `firestore.rules` line-by-line internals were not audited here as this survey was scoped strictly to `lib/main.dart`, `lib/app.dart`, `lib/core/router/**`, `lib/core/notifications/**`, and `lib/features/**`.

---

## 4. Conclusion

The HisabMate UI layer is cleanly partitioned for parallel execution of `TASK_02`..`TASK_06` with zero file-ownership overlap:
1. **Dispatch Readiness**: `TASK_02`, `TASK_03`, `TASK_04`, `TASK_05`, and `TASK_06` can all build against the existing `lib/domain/` contracts and `lib/data/providers/repository_providers.dart` selectors immediately in Demo Mode without waiting on Firebase credentials.
2. **Mandatory Guardrails to Include in Worker Dispatches**:
   - Preserve the 7 existing screen class names, file paths, and `const` constructors in `app_router.dart` (Section 2.2.A) and the 4 `StatefulShellBranch` tab indices (`0: Home`, `1: Khata`, `2: Wallets`, `3: Budget`).
   - Preserve all `test/widget_test.dart` assertions (Section 2.2.C) — especially avoiding duplicate `'bKash'` / `'Hand Cash'` `Text` widgets on `WalletsScreen` (`TASK_04`), avoiding duplicate `'৳2,910'` / `'৳500'` above the fold and preserving outer vertical `ListView` + `'Pabo (To Receive)'` + `'Pabo ৳500'` on `DashboardScreen` (`TASK_02`), and keeping `mockDemo` unredirected at `'/dashboard'` in `app_router.dart` (`TASK_06`).
   - Enforce `AGENTS.md` Law 1 (`package:material_ui/material_ui.dart` only; explicit `const <MyType>[]` instead of `const []`; `initialValue:` on `DropdownButtonFormField`; `.withAlpha(...)` on `Color`) and guard native plugin channels in `TASK_06` (`ReminderService`, `MobileScanner`) so `flutter test` stays 100% green.

---

## 5. Verification Method

Any receiving agent or verifier can independently confirm every observation and contract in this report by running from `/home/antigravity/iftekhar-codemaster/budget`:

1. **Verify Baseline Analyzer & Widget Tests**:
   ```bash
   flutter analyze && flutter test
   ```
   *(Expected: `0` analyzer issues and all baseline tests in `test/domain/ledger_calculator_test.dart` + `test/widget_test.dart` passing.)*
2. **Inspect Key Entry, Router, Shell & Feature Files**:
   - `lib/main.dart` (lines 9–38) & `lib/app.dart` (lines 8–25)
   - `lib/core/router/app_router.dart` (lines 15–76)
   - `lib/features/shell/app_shell_screen.dart` (lines 10–297)
   - `lib/features/dashboard/presentation/dashboard_screen.dart` (lines 12–246)
   - `lib/features/lending/presentation/lending_screen.dart` (lines 13–247) & `contact_ledger_screen.dart` (lines 18–172)
   - `lib/features/wallets/presentation/wallets_screen.dart` (lines 11–216)
   - `lib/features/budget/presentation/budget_screen.dart` (lines 11–179)
   - `lib/features/auth/presentation/profile_settings_screen.dart` (lines 13–107)
   - `test/widget_test.dart` (lines 7–43)
3. **Invalidation Conditions**:
   - This survey is invalidated if `lib/core/router/app_router.dart`, `test/widget_test.dart`, `lib/data/providers/repository_providers.dart`, or any `lib/features/**` file is modified after Step 0 Survey before worker dispatch.
