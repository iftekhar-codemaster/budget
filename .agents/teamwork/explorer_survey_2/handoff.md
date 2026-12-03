# Foundation Layer Survey Report (`explorer_survey_2`)

**Core Summary**: HisabMate's pure-Dart foundation (`lib/core/`, `lib/domain/`, `lib/data/mock/`, `lib/data/providers/`) is 100% implemented, type-safe under Flutter 3.50.0 / Dart 3.14.0 (`package:material_ui/material_ui.dart`), and backed by 9 existing tests across 2 test files (`test/domain/ledger_calculator_test.dart` and `test/widget_test.dart`). However, `lib/data/firebase/` does **not** exist yet (zero files/stubs), and all 5 `BackendMode.firebaseLive` branches in `lib/data/providers/repository_providers.dart:55-98` currently fall back to `inMemoryStoreProvider`, defining the exact greenfield scope for `TASK_01`.

---

## 1. Observation

### 1.1 Exact Domain & Core API Surface

#### A. Core Layer (`lib/core/**`)

| Symbol | File & Lines | Exact Fields, Constants & Method Signatures |
|---|---|---|
| `BackendMode` (enum) | `lib/core/config/app_environment.dart:9-15` | Values: `mockDemo`, `firebaseLive` |
| `AppEnvironment` | `lib/core/config/app_environment.dart:17-27` | `const AppEnvironment({required this.backendMode, required this.isFirebaseInitialized})`<br>Fields: `final BackendMode backendMode`, `final bool isFirebaseInitialized`<br>Getter: `bool get isDemoMode => backendMode == BackendMode.mockDemo` |
| `Money` | `lib/core/utils/money.dart:10-83` | Private `const Money._()`<br>Constants: `static const int paisaPerTaka = 100`, `static const String currencySymbol = '৳'`<br>Methods:<br>• `static int fromTaka(int taka)` (L17)<br>• `static int fromDecimalTaka(num taka)` (L20)<br>• `static int? tryParseInputToPaisa(String raw)` (L24-38; strips `'৳'`, `'Tk'`, `'tk'`, `'BDT'`, `','`; returns `null` if empty/NaN/infinite/`< 0`)<br>• `static double toDecimalTaka(int paisa)` (L41)<br>• `static String format(int paisa, {bool showPlusSign = false})` (L49-64; South-Asian `1,25,000` grouping via `_formatSouthAsianGrouping`, omits `.00` when `remainderPaisa == 0`, formats `-4000` as `"-৳40"`) |
| `IdGenerator` | `lib/core/utils/id_generator.dart:4-54` | Private `const IdGenerator._()`; alphabet `'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'` (excludes `0/O/1/I`, `Random.secure()`)<br>Methods:<br>• `static String connectionIdFor(String uidA, String uidB)` (L12-18; throws `ArgumentError` if `uidA == uidB`; sorts `[uidA, uidB]` and returns `'${sorted[0]}_${sorted[1]}'`)<br>• `static String generateShortCode({String prefix = 'HM'})` (L22-28; prefix + 4 random chars = 6 chars default, e.g. `HM7K4P`)<br>• `static String? normalizeBdPhone(String? rawPhone)` (L32-43; strips non-digits; `null` if null/empty; strips leading `'88'` when `'880...'` length 13 -> `'01712345678'`)<br>• `static String buildConnectQrPayload({required String uid, required String shortCode, required String displayName})` (L46-53; returns `'hisabmate://connect?uid=$uid&code=$shortCode&name=$encodedName'`) |
| `ReceiptFormatter` | `lib/core/utils/receipt_formatter.dart:11-84` | Private `const ReceiptFormatter._()`<br>• `static String buildContactLedgerMessage({required AppUser sender, required ContactPerson contact, required List<LoanEntry> entries, required int netBalancePaisa, int maxItems = 15})` (L16-83; filters `!e.isDeleted`, sorts ascending by `occurredAt`, slices latest `maxItems`, formats `d MMM` lines using `entry.signedDeltaForViewer(sender.uid)`, appends `Net Receivable (Pabo)` + `sender.bkashNumber` / `sender.nagadNumber` if `> 0`, `Net Payable (Debo)` if `< 0`, or `Net Balance: ৳0 (All Settled!)` if `0`) |
| `ExpenseCategory` & `DefaultCategories` | `lib/core/constants/default_categories.dart:4-83` | `const ExpenseCategory({required this.id, required this.label, required this.icon, required this.colorValue})` + `Color get color => Color(colorValue)` (L4-18)<br>`DefaultCategories` (L20-83):<br>• `static const String feesCategoryId = 'fees_charges'` (L23)<br>• `static const List<ExpenseCategory> all` (8 categories, L25-74): `'meal_dining'` (`Meal & Dining`), `'tong_snacks'` (`Tea & Snacks (Tong)`), `'transport'` (`Rickshaw & Transport`), `'mobile_data'` (`Mobile & Internet`), `'study_print'` (`Study & Photocopy`), `'hostel_utility'` (`Hostel & Toiletries`), `'fees_charges'` (`bKash/Nagad Fees`), `'other'` (`Personal & Other`)<br>• `static ExpenseCategory byId(String? id)` (L76-82; falls back to `all.last` = `'other'`) |
| `QuickPresets` | `lib/core/constants/quick_presets.dart:5-28` | • `static final List<int> microAmountsPaisa` = `[2000, 3000, 4000, 5000, 10000, 20000]` (`৳20, ৳30, ৳40, ৳50, ৳100, ৳200`, L9-16)<br>• `static const double suggestedBkashCashOutRate = 0.0185` (L20)<br>• `static const double suggestedNagadCashOutRate = 0.0125` (L23)<br>• `static const int defaultReminderHour = 22`, `defaultReminderMinute = 0` (L26-27) |
| `AppColors` | `lib/core/theme/app_colors.dart:4-35` | Brand: `primarySeed` (`0xFF0F766E`), `accentTeal` (`0xFF14B8A6`)<br>Wallets: `bkashPink` (`0xFFE2136E`), `nagadOrange` (`0xFFF7941D`), `handCashEmerald` (`0xFF10B981`), `customWalletIndigo` (`0xFF6366F1`)<br>Ledger: `paboGreen` (`0xFF10B981`), `deboCoral` (`0xFFF43F5E`), `warningAmber` (`0xFFF59E0B`)<br>Surfaces: `darkBackground` (`0xFF0B1120`), `darkSurface` (`0xFF131C31`), `darkCard` (`0xFF1B2640`), `lightBackground` (`0xFFF8FAFC`), `lightSurface` (`0xFFFFFFFF`) |
| `AppTheme` | `lib/core/theme/app_theme.dart:5-101` | `static ThemeData get light` (L8-53) and `static ThemeData get dark` (L55-100); Material 3 (`useMaterial3: true`), `CardThemeData` (radius 18), `ChipThemeData` (radius 12), `InputDecorationTheme` (radius 14) |
| `appRouterProvider` & Notifications | `lib/core/router/app_router.dart:13-76` | `Provider<GoRouter>` with `initialLocation: '/dashboard'`, 4 `StatefulShellBranch` routes (`/dashboard`, `/lending` + subroute `contact/:contactId`, `/wallets`, `/budget`), and `/settings`. **Note**: `lib/core/notifications/` does **not** exist yet (owned by `TASK_06`). |

---

#### B. Domain Enums (`lib/domain/enums/ledger_enums.dart`)

1. **`WalletType`** (`ledger_enums.dart:5-24`):
   - Fields: `final String wireValue`, `final String defaultLabel`, `final Color brandColor`, `final IconData icon`
   - Variants: `handCash('handCash', 'Hand Cash', ...)`, `bkash('bkash', 'bKash', ...)`, `nagad('nagad', 'Nagad', ...)`, `custom('custom', 'Custom Wallet', ...)`
   - Parser: `static WalletType fromWire(String? value)` -> defaults to `WalletType.custom` (L18-23).
2. **`TransactionType`** (`ledger_enums.dart:32-55`):
   - Fields: `final String wireValue`, `final String label`, `final bool defaultCountsTowardBudget`
   - Budget-counting (`true`): `expense('expense', 'Expense', true)`, `transferFee('transferFee', 'Cash-Out / Transfer Fee', true)`, `badDebtWriteOff('badDebtWriteOff', 'Forgiven Loan', true)`
   - Non-budget (`false`): `income('income', 'Income / Allowance', false)`, `transfer('transfer', 'Wallet Transfer / Cash-Out', false)`, `loanOut('loanOut', 'Lent to Friend', false)`, `loanIn('loanIn', 'Borrowed from Friend', false)`, `repaymentIn('repaymentIn', 'Repayment Received', false)`, `repaymentOut('repaymentOut', 'Repayment Paid', false)`
   - Parser: `static TransactionType fromWire(String? value)` -> defaults to `TransactionType.expense` (L49-54).
3. **`LoanEntryType`** (`ledger_enums.dart:58-79`):
   - Fields: `final String wireValue`, `final String label`
   - Variants: `loan('loan', 'Loan')`, `repayment('repayment', 'Repayment')`, `settlement('settlement', 'Settle Up')`
   - Parser: `static LoanEntryType fromWire(String? value)` -> defaults to `LoanEntryType.loan` (L73-78).
4. **`CounterpartyResolution`** (`ledger_enums.dart:91-108`):
   - Field: `final String wireValue`
   - Variants (note **snake_case** wire values!):
     - `notApplicable('not_applicable')`
     - `pending('pending')`
     - `walletApplied('wallet_applied')`
     - `expenseLogged('expense_logged')`
     - `dismissed('dismissed')`
   - Parser: `static CounterpartyResolution fromWire(String? value)` -> defaults to `CounterpartyResolution.notApplicable` (L102-107).

---

#### C. Domain Models (`lib/domain/models/**`) & Summary Value Classes (`lib/domain/services/ledger_calculator.dart`)

> **Important Naming Clarification for Downstream Agents**: In `lib/domain/services/ledger_calculator.dart`, the computed summary classes are named **`ContactNetSummary`**, **`OverallDebtSummary`** (not `DebtSummary`), and **`BudgetStatusSummary`** (not `BudgetStatus`).

1. **`AppUser`** (`lib/domain/models/app_user.dart:2-122`):
   - Constructor & defaults (L3-17):
     ```dart
     const AppUser({
       required this.uid,
       required this.displayName,
       required this.shortCode,
       this.email,
       this.phoneNormalized,
       this.bkashNumber,
       this.nagadNumber,
       this.photoUrl,
       this.budgetCycleStartDay = 1,
       this.defaultWalletId = 'wallet_cash',
       this.nightlyReminderEnabled = true,
       this.nightlyReminderHour = 22,
       this.nightlyReminderMinute = 0,
     })
     ```
   - `copyWith` (L39-70): all fields except `uid`.
   - **Serialization (NO `toMap()` — uses two split serializers!)**:
     - `Map<String, dynamic> toDirectoryMap()` (L73-83): keys `uid`, `displayName`, `shortCode`, `phoneNormalized`, `bkashNumber`, `nagadNumber`, `photoUrl` (for `/user_directory/{uid}`).
     - `Map<String, dynamic> toPrivateSettingsMap()` (L86-102): all 13 fields (for `/users/{uid}`).
     - `factory AppUser.fromMap(Map<String, dynamic> map)` (L104-121): defaults `displayName: 'Hostel Mate'`, `shortCode: 'HM0000'`, `budgetCycleStartDay: 1`, `defaultWalletId: 'wallet_cash'`, `nightlyReminderEnabled: true`, `nightlyReminderHour: 22`, `nightlyReminderMinute: 0`.

2. **`Wallet`** (`lib/domain/models/wallet.dart:6-92`):
   - Constructor & defaults (L7-17): `required id`, `required name`, `required WalletType type`, `required int balancePaisa`, `required DateTime updatedAt`, `String? accountNumber`, `int? customColorValue`, `bool isDefault = false`, `bool isArchived = false`.
   - Getter: `Color get color` (L31-32; `Color(customColorValue!)` else `type.brandColor`).
   - `copyWith` (L34-55): all fields except `id`.
   - `toMap()` (L57-69) & `factory Wallet.fromMap(Map<String, dynamic> map)` (L71-83): converts `updatedAt` via `Timestamp.fromDate(updatedAt)` and parses `Timestamp | DateTime | String | int`.

3. **`WalletTransaction`** (`lib/domain/models/wallet_transaction.dart:12-95`):
   - Constructor & defaults (L13-26): `required id`, `required TransactionType type`, `required int amountPaisa`, `required String walletId`, `required bool countsTowardBudget`, `required DateTime occurredAt`, `required DateTime createdAt`, `String? toWalletId`, `String? categoryId`, `String note = ''`, `String? linkedLoanEntryId`, `String? contactNameSnapshot`.
   - **Note**: Has **NO `copyWith`** method (transactions are immutable append-only ledger records).
   - `toMap()` (L52-67) & `factory WalletTransaction.fromMap(Map<String, dynamic> map)` (L69-86): `occurredAt` and `createdAt` stored as `Timestamp`; `countsTowardBudget` falls back to `txType.defaultCountsTowardBudget`.

4. **`ContactPerson`** (`lib/domain/models/contact_person.dart:9-116`):
   - Constructor & defaults (L10-22): `required id`, `required displayName`, `required DateTime createdAt`, `String? phoneNormalized`, `String? bkashNumber`, `String? nagadNumber`, `bool isPinned = false`, `String? linkedUid`, `String? connectionId`, `String? shortCode`, `String? roleTag`.
   - Getters:
     - `bool get isSyncedAppUser => linkedUid != null && connectionId != null` (L44)
     - `String get initials` (L46-53; 1-2 uppercase initials)
   - `copyWith` (L55-79): all fields except `id` and `createdAt`.
   - `toMap()` (L81-95) & `factory ContactPerson.fromMap(Map<String, dynamic> map)` (L97-115): `createdAt` stored as `Timestamp`.

5. **`LoanEntry`** (`lib/domain/models/loan_entry.dart:12-203`):
   - Constructor & defaults (L13-34):
     `required id`, `required contactId`, `required lenderId`, `required borrowerId`, `required createdByUid`, `required LoanEntryType entryType`, `required int amountPaisa`, `required DateTime occurredAt`, `required DateTime createdAt`, `required DateTime updatedAt`, `String? connectionId`, `List<String> participantIds = const []`, `String note = ''`, `String? creatorWalletId`, `String? counterpartyUid`, `CounterpartyResolution counterpartyResolution = CounterpartyResolution.notApplicable`, `bool isSharedSynced = false`, `bool isDisputed = false`, `String? disputeReason`, `bool isDeleted = false`.
   - Methods:
     - `bool needsWalletResolutionFor(String viewerUid)` (L75-80): `isSharedSynced && !isDeleted && counterpartyUid == viewerUid && counterpartyResolution == CounterpartyResolution.pending`.
     - `int signedDeltaForViewer(String viewerUid)` (L85-100): `0` if `isDeleted`; for `loan`: `+amountPaisa` if `lenderId == viewerUid`, `-amountPaisa` if `borrowerId == viewerUid`; for `repayment`/`settlement`: `-amountPaisa` if `lenderId == viewerUid`, `+amountPaisa` if `borrowerId == viewerUid`.
   - `copyWith` (L102-135): `contactId`, `amountPaisa`, `note`, `counterpartyResolution`, `isDisputed`, `disputeReason`, `isDeleted`, `updatedAt`.
   - **Critical Wire-Key Mapping in `toMap()` / `fromMap()`** (L137-194):
     - `toMap()` writes Dart `lenderId` -> Firestore key **`'lenderUid'`** (L144) and Dart `borrowerId` -> Firestore key **`'borrowerUid'`** (L145) so `/shared_loans` matches `firestore.rules:80-82`.
     - `fromMap()` accepts `'lenderUid'` or fallback `'lenderId'`, and `'borrowerUid'` or fallback `'borrowerId'` (L174-176).

6. **`BudgetPlan`** (`lib/domain/models/budget_plan.dart:4-79`):
   - Constructor & defaults (L5-11): `required String cycleKey`, `required int totalLimitPaisa`, `required DateTime startDate`, `required DateTime endDate`, `Map<String, int> categoryLimitsPaisa = const {}`.
   - `copyWith` (L28-41): `totalLimitPaisa`, `startDate`, `endDate`, `categoryLimitsPaisa` (preserves `cycleKey`).
   - `toMap()` (L43-51) & `factory BudgetPlan.fromMap(Map<String, dynamic> map)` (L53-70): `startDate`/`endDate` as `Timestamp`, `categoryLimitsPaisa` safely coerced from `Map` `num` values to `Map<String, int>`.

---

#### D. `LedgerCalculator` & Summary Classes (`lib/domain/services/ledger_calculator.dart:8-279`)

- **`ContactNetSummary`** (L8-31):
  - Fields: `ContactPerson contact`, `int netBalancePaisa`, `int activeEntryCount`, `int pendingResolutionCount`, `DateTime? lastActivityAt`.
  - Getters: `bool get isPabo` (`> 0`), `bool get isDebo` (`< 0`), `bool get isSettled` (`== 0`), `int get absBalancePaisa`.
- **`OverallDebtSummary`** (L34-55):
  - Fields: `int totalPaboPaisa`, `int totalDeboPaisa`, `List<LoanEntry> pendingResolutionEntries`, `List<ContactNetSummary> contactSummaries`.
  - Getter: `int get netPositionPaisa => totalPaboPaisa - totalDeboPaisa`.
- **`BudgetStatusSummary`** (L58-88):
  - Fields: `BudgetPlan plan`, `int spentThisCyclePaisa`, `int spentTodayPaisa`, `int remainingDaysInCycle`, `Map<String, int> categorySpentPaisa`.
  - Getters: `int get remainingBudgetPaisa`, `bool get isOverBudget`, `int get safeToSpendTodayPaisa` (`0` if `remainingBudgetPaisa <= 0`, else `remainingBudgetPaisa ~/ max(1, remainingDaysInCycle)`), `double get progressRatio` (clamped `0.0..1.5`).
- **`LedgerCalculator` static methods** (L95-279):
  - `static int totalAvailableWalletsPaisa(List<Wallet> wallets)` (L99-107; sums `!w.isArchived`).
  - `static bool entryBelongsToContact(LoanEntry entry, ContactPerson contact)` (L111-116; if `contact.isSyncedAppUser && entry.isSharedSynced` compares `entry.connectionId == contact.connectionId`, else `entry.contactId == contact.id`).
  - `static OverallDebtSummary computeDebtSummary({required String viewerUid, required List<ContactPerson> contacts, required List<LoanEntry> allEntries})` (L119-191; filters `!e.isDeleted`, sorts `contactSummaries` by `pendingResolutionCount DESC -> isPinned DESC -> absBalancePaisa DESC -> displayName ASC`).
  - `static ({String cycleKey, DateTime startDate, DateTime endDate}) activeCycleWindow({required DateTime referenceDate, int cycleStartDay = 1})` (L195-225; clamps `cycleStartDay` to `1..28`, returns `YYYY-MM-DD` `cycleKey` of cycle start, inclusive `startDate` `00:00:00` and `endDate` `23:59:59`).
  - `static BudgetStatusSummary computeBudgetStatus({required BudgetPlan plan, required List<WalletTransaction> transactions, required DateTime now})` (L229-278; sums ONLY `tx.countsTowardBudget == true` within `[plan.startDate, plan.endDate]`, defaulting null `categoryId` to `'other'`).

---

### 1.2 Exact Repository Contracts & Mock Reference Behavior

#### A. Exact Signatures of All 5 Domain Repository Interfaces (`lib/domain/repositories/**`)

1. **`AuthRepository`** (`lib/domain/repositories/auth_repository.dart:3-26`):
   - `Stream<AppUser?> watchCurrentUser();`
   - `AppUser? get currentUserSync;`
   - `Future<AppUser> signInWithGoogle();`
   - `Future<AppUser> signInWithEmail({required String email, required String password});`
   - `Future<AppUser> registerWithEmail({required String displayName, required String email, required String password, String? phone, String? bkashNumber});`
   - `Future<void> updateProfile(AppUser updatedUser);`
   - `Future<void> signOut();`

2. **`WalletRepository`** (`lib/domain/repositories/wallet_repository.dart:4-54`):
   - `Stream<List<Wallet>> watchWallets(String uid);`
   - `Stream<List<WalletTransaction>> watchTransactions(String uid);`
   - `Future<Wallet> createCustomWallet({required String uid, required String name, String? accountNumber, int initialBalancePaisa = 0, int? customColorValue});`
   - `Future<void> logExpense({required String uid, required String walletId, required int amountPaisa, required String categoryId, String note = '', DateTime? occurredAt});`
   - `Future<void> logIncome({required String uid, required String walletId, required int amountPaisa, String note = '', DateTime? occurredAt});`
   - `Future<void> transferBetweenWallets({required String uid, required String fromWalletId, required String toWalletId, required int transferAmountPaisa, int feePaisa = 0, String note = '', DateTime? occurredAt});`

3. **`ContactRepository`** (`lib/domain/repositories/contact_repository.dart:4-35`):
   - `Stream<List<ContactPerson>> watchContacts(String uid);`
   - `Future<ContactPerson> addOfflineContact({required String uid, required String displayName, String? phone, String? bkashNumber, String? roleTag, bool isPinned = false});`
   - `Future<AppUser?> lookupAppUserByCodeOrPhone(String query);`
   - `Future<ContactPerson> linkAppUserContact({required AppUser currentUser, required AppUser targetUser, bool isPinned = true, String? roleTag});`
   - `Future<void> togglePin({required String uid, required String contactId, required bool isPinned});`

4. **`LoanRepository`** (`lib/domain/repositories/loan_repository.dart:5-61`):
   - `Stream<List<LoanEntry>> watchAllLoanEntries(String uid);`
   - `Future<LoanEntry> recordLoan({required String currentUid, required ContactPerson contact, required bool currentUserIsLender, required int amountPaisa, String? walletId, String note = '', DateTime? occurredAt});`
   - `Future<LoanEntry> recordRepayment({required String currentUid, required ContactPerson contact, required bool currentUserPaidBack, required int amountPaisa, String? walletId, bool isFullSettlement = false, String note = '', DateTime? occurredAt});`
   - `Future<void> resolveCounterpartyImpact({required String currentUid, required LoanEntry entry, required CounterpartyResolution resolution, String? targetWalletId, String? expenseCategoryId});`
   - `Future<void> flagDispute({required String currentUid, required LoanEntry entry, required String reason});`
   - `Future<void> softDeleteEntry({required String currentUid, required LoanEntry entry});`

5. **`BudgetRepository`** (`lib/domain/repositories/budget_repository.dart:3-13`):
   - `Stream<BudgetPlan> watchActiveBudget({required String uid, required int cycleStartDay});`
   - `Future<void> saveBudgetPlan({required String uid, required BudgetPlan plan});`

---

#### B. Seeded 6-Roommate Dataset (`HostelSeedData`, `lib/data/mock/hostel_seed_data.dart:15-349`)

- **`demoUser`** (L18-28): `Iftekhar` (`uid: 'uid_iftekhar'`, `shortCode: 'HM304A'`, `phoneNormalized: '01711223344'`, `bkashNumber: '01711223344'`, `nagadNumber: '01711223344'`, `budgetCycleStartDay: 1`, `defaultWalletId: 'wallet_cash'`).
- **`discoverableHostelDirectory`** (7 users, L30-71): `demoUser` + 5 Bed 2..6 roommates (`uid_rakib` `HM304B`, `uid_tanvir` `HM304C`, `uid_sakib` `HM304D`, `uid_mehedi` `HM304E`, `uid_fahim` `HM304F`) + 1 unlinked neighbor for search/link testing: `Nayeem (Room 305)` (`uid_nayeem_305`, `shortCode: 'HM305A'`, `phoneNormalized: '01799887766'`).
- **`initialWallets`** (L73-100):
  - `'wallet_cash'` (`Hand Cash`, `handCash`, `৳640` = `64000` paisa, `isDefault: true`)
  - `'wallet_bkash'` (`bKash`, `bkash`, `৳1,850` = `185000` paisa)
  - `'wallet_nagad'` (`Nagad`, `nagad`, `৳420` = `42000` paisa)
  - **Total Available Money** = `৳2,910` (`291000` paisa).
- **`initialContacts`** (6 contacts, L102-174):
  - 5 synced roommates: `'c_rakib'`, `'c_tanvir'`, `'c_sakib'`, `'c_mehedi'` (`isPinned: true`), `'c_fahim'` (`isPinned: false`).
  - 1 offline local contact: `'c_tong_mama'` (`Tong Mama (Gate-2)`, `isPinned: true`, `linkedUid: null`, `roleTag: 'Tong / Shop'`).
- **`initialLoans`** (12 entries, L179-270):
  - **Rakib (`c_rakib`)**: 10 synced loans (`seed_rakib_0..9`: `50+40+60+50+40+50+60+50+50+50` = **`৳500` / `50000` paisa Pabo**), `counterpartyResolution: walletApplied`.
  - **Tanvir (`c_tanvir`)**: 1 synced loan created by `'uid_tanvir'` (`seed_tanvir_pending`: `৳50` / `5000` paisa, `lenderId: 'uid_tanvir'`, `borrowerId: 'uid_iftekhar'`, `counterpartyUid: 'uid_iftekhar'`, **`counterpartyResolution: pending`** -> `৳50` Debo + immediate 1-tap resolution prompt).
  - **Tong Mama (`c_tong_mama`)**: 1 local loan (`seed_tong_1`: `৳30` / `3000` paisa, `lenderId: 'local:c_tong_mama'`, `borrowerId: 'uid_iftekhar'`, `isSharedSynced: false` -> `৳30` Debo).
  - **Initial Totals**: `totalPaboPaisa = 50000` (`৳500`), `totalDeboPaisa = 8000` (`৳80`).
- **`initialBudget` & `initialTransactions`** (L272-348):
  - Monthly limit `৳6,000` (`600000` paisa) + 4 category caps (`meal_dining: ৳3,000`, `tong_snacks: ৳700`, `transport: ৳600`, `mobile_data: ৳500`).
  - 5 transactions: 1 income (`৳5,000` allowance, `countsTowardBudget: false`) + 3 expenses (`৳1,250 + ৳210 + ৳80`) + 1 `transferFee` (`৳18.50` = `1850` paisa, `countsTowardBudget: true`) => initial `spentThisCyclePaisa = 155850` (`৳1,558.50`).

---

#### C. Reference Behavior in `InMemoryHostelStore` (`lib/data/mock/in_memory_repositories.dart:27-710`)

- **Reactive Emission Pattern** (`_seedStream`, L62-81): Immediately yields current snapshot, then streams broadcast updates. Both `watchTransactions` and `watchAllLoanEntries` emit lists **sorted descending by `occurredAt`**.
- **`transferBetweenWallets`** (L265-319):
  - Throws `ArgumentError` if `fromWalletId == toWalletId`, `transferAmountPaisa <= 0`, or `feePaisa < 0`.
  - Deducts `-(transferAmountPaisa + feePaisa)` from `fromWalletId`; adds `+transferAmountPaisa` to `toWalletId`.
  - Logs `TransactionType.transfer` (`countsTowardBudget: false`, `toWalletId: toWalletId`, default note `'Wallet transfer / Cash-Out'`).
  - When `feePaisa > 0`: logs a **second** `WalletTransaction` with `TransactionType.transferFee`, `amountPaisa: feePaisa`, `walletId: fromWalletId`, `categoryId: DefaultCategories.feesCategoryId`, `countsTowardBudget: true`, default note `'Cash-Out fee'` or `'$note (fee)'`.
- **`recordLoan`** (L432-504):
  - Validates `amountPaisa > 0`.
  - `counterpartyKey = contact.isSyncedAppUser ? contact.linkedUid! : 'local:${contact.id}'`; `participants = contact.isSyncedAppUser ? ([currentUid, contact.linkedUid!]..sort()) : const <String>[]`.
  - `lenderId = currentUserIsLender ? currentUid : counterpartyKey`; `borrowerId = currentUserIsLender ? counterpartyKey : currentUid`.
  - `counterpartyResolution = contact.isSyncedAppUser ? CounterpartyResolution.pending : CounterpartyResolution.notApplicable`.
  - If `walletId != null && walletId.isNotEmpty`: adjusts wallet by `currentUserIsLender ? -amountPaisa : amountPaisa` and appends `WalletTransaction` (`loanOut` or `loanIn`, `countsTowardBudget: false`, `linkedLoanEntryId: entry.id`, `contactNameSnapshot: contact.displayName`).
- **`recordRepayment`** (L507-581):
  - Validates `amountPaisa > 0`.
  - `lenderId = currentUserPaidBack ? counterpartyKey : currentUid`; `borrowerId = currentUserPaidBack ? currentUid : counterpartyKey` (because borrower pays back lender!).
  - `entryType = isFullSettlement ? LoanEntryType.settlement : LoanEntryType.repayment`; default note `'Settled up'` or `'Repayment'`.
  - If `walletId != null && walletId.isNotEmpty`: adjusts wallet by `currentUserPaidBack ? -amountPaisa : amountPaisa` and appends `WalletTransaction` (`repaymentOut` or `repaymentIn`, `countsTowardBudget: false`).
- **`resolveCounterpartyImpact`** (L584-659):
  - Updates `entry.counterpartyResolution = resolution` and `updatedAt = now`.
  - Branch 1 (`resolution == CounterpartyResolution.walletApplied && targetWalletId != null`, L601-637):
    - `receivedMoney`: for `LoanEntryType.loan` -> `entry.borrowerId == currentUid`; for `repayment | settlement` -> `entry.lenderId == currentUid`.
    - Adjusts `targetWalletId` by `receivedMoney ? +entry.amountPaisa : -entry.amountPaisa`.
    - Logs `WalletTransaction` (`loanIn`/`loanOut` or `repaymentIn`/`repaymentOut`, `countsTowardBudget: false`, `occurredAt: entry.occurredAt`, `linkedLoanEntryId: entry.id`).
  - Branch 2 (`resolution == CounterpartyResolution.expenseLogged`, L638-658):
    - **Leaves wallet balances untouched**, logs `WalletTransaction` with `type: TransactionType.expense`, `walletId: targetWalletId ?? 'paid_on_credit'`, `categoryId: expenseCategoryId ?? 'tong_snacks'`, `countsTowardBudget: true`, `occurredAt: entry.occurredAt`, `linkedLoanEntryId: entry.id`.
  - Branch 3 (`CounterpartyResolution.dismissed`): only updates `counterpartyResolution` on the loan entry.
- **`flagDispute` & `softDeleteEntry`** (L661-689):
  - `flagDispute`: sets `isDisputed: true`, `disputeReason: reason.trim()`, `updatedAt: DateTime.now()`.
  - `softDeleteEntry`: sets `isDeleted: true`, `updatedAt: DateTime.now()` (never hard-deletes).

---

### 1.3 Current State of `lib/data/firebase/` & `repository_providers.dart` + `TASK_01` Gap Analysis

#### A. Current State of `lib/data/firebase/`
- **Directory does NOT exist yet** (`lib/data/` currently contains only `mock/` and `providers/`). Zero Firebase repository files or stubs exist.
- Startup wiring in `lib/main.dart:16-37`: runs `await Firebase.initializeApp()` inside `try/catch`; if it succeeds, overrides `appEnvironmentProvider` with `BackendMode.firebaseLive`, else falls back to `BackendMode.mockDemo`.

#### B. All Riverpod Providers in `lib/data/providers/repository_providers.dart` (Lines 21-199)

| Provider Name | Lines | Exact Riverpod Type | Current Behavior / Notes |
|---|---|---|---|
| `appEnvironmentProvider` | L21-26 | `Provider<AppEnvironment>` | Defaults to `BackendMode.mockDemo`, `isFirebaseInitialized: false` (overridden in `main.dart:33`) |
| `themeModeProvider` | L29-42 | `NotifierProvider<ThemeModeNotifier, ThemeMode>` | `ThemeModeNotifier` (`build() => ThemeMode.dark`, `setThemeMode`, `toggleLightDark`) |
| `inMemoryStoreProvider` | L46-48 | `Provider<InMemoryHostelStore>` | Singleton `InMemoryHostelStore()` |
| `authRepositoryProvider` | L55-62 | `Provider<AuthRepository>` | **GAP**: `firebaseLive` branch (L57-60) returns `inMemoryStoreProvider` |
| `walletRepositoryProvider` | L64-71 | `Provider<WalletRepository>` | **GAP**: `firebaseLive` branch (L66-69) returns `inMemoryStoreProvider` |
| `contactRepositoryProvider` | L73-80 | `Provider<ContactRepository>` | **GAP**: `firebaseLive` branch (L75-78) returns `inMemoryStoreProvider` |
| `loanRepositoryProvider` | L82-89 | `Provider<LoanRepository>` | **GAP**: `firebaseLive` branch (L84-87) returns `inMemoryStoreProvider` |
| `budgetRepositoryProvider` | L91-98 | `Provider<BudgetRepository>` | **GAP**: `firebaseLive` branch (L93-96) returns `inMemoryStoreProvider` |
| `currentUserProvider` | L104-106 | `StreamProvider<AppUser?>` | Watches `authRepositoryProvider.watchCurrentUser()` |
| `activeUidProvider` | L108-114 | `Provider<String>` | `value.uid` when signed in, else `HostelSeedData.demoUser.uid` |
| `walletsStreamProvider` | L116-119 | `StreamProvider<List<Wallet>>` | Watches `walletRepositoryProvider.watchWallets(uid)` |
| `totalAvailableBalanceProvider` | L121-127 | `Provider<int>` | `LedgerCalculator.totalAvailableWalletsPaisa(value)` |
| `transactionsStreamProvider` | L129-132 | `StreamProvider<List<WalletTransaction>>` | Watches `walletRepositoryProvider.watchTransactions(uid)` |
| `contactsStreamProvider` | L134-137 | `StreamProvider<List<ContactPerson>>` | Watches `contactRepositoryProvider.watchContacts(uid)` |
| `pinnedContactsProvider` | L139-145 | `Provider<List<ContactPerson>>` | Filters `c.isPinned` (note L143 uses `const []`; preserve or annotate `const <ContactPerson>[]` per Law 1) |
| `allLoanEntriesStreamProvider` | L147-150 | `StreamProvider<List<LoanEntry>>` | Watches `loanRepositoryProvider.watchAllLoanEntries(uid)` |
| `debtSummaryProvider` | L152-168 | `Provider<OverallDebtSummary>` | `LedgerCalculator.computeDebtSummary(...)` |
| `activeBudgetStreamProvider` | L170-180 | `StreamProvider<BudgetPlan>` | Watches `budgetRepositoryProvider.watchActiveBudget(uid: uid, cycleStartDay: cycleStartDay)` |
| `budgetStatusProvider` | L182-199 | `Provider<BudgetStatusSummary?>` | `LedgerCalculator.computeBudgetStatus(...)` |

#### C. Exact Gap Analysis & Technical Traps for `TASK_01`

1. **7 Files to Create/Update (`docs/tasks/TASK_01_FIREBASE_REPOSITORIES.md:4-11`)**:
   - Create `lib/data/firebase/firestore_auth_repository.dart`, `firestore_wallet_repository.dart`, `firestore_contact_repository.dart`, `firestore_loan_repository.dart`, `firestore_budget_repository.dart`.
   - Update `lib/data/providers/repository_providers.dart` lines 55-98 ONLY (`BackendMode.firebaseLive` branches) + enable `FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);` once.
   - Create `test/data/firebase_mapping_test.dart`.

2. **CRITICAL SDK TRAP — `google_sign_in: ^7.2.0` Breaking API (Verified in `.pub-cache/.../google_sign_in-7.2.0/lib/google_sign_in.dart` & `src/token_types.dart`)**:
   - `GoogleSignIn()` constructor is **private** (`GoogleSignIn._()`, L281) — MUST use `GoogleSignIn.instance` (L287).
   - MUST call `await GoogleSignIn.instance.initialize()` **at most once** (guard with a boolean/Future memoizer) before calling `authenticate()` or `signOut()` (L289-336).
   - `signIn()` no longer exists; call `final account = await GoogleSignIn.instance.authenticate();` (L541-563, returns non-null `GoogleSignInAccount` and throws `GoogleSignInException` on cancellation).
   - `account.authentication` is a **synchronous getter** (not a `Future`!), and `GoogleSignInAuthentication` (`token_types.dart:13-22`) has **ONLY `final String? idToken`** (NO `accessToken` property!). Pass `GoogleAuthProvider.credential(idToken: account.authentication.idToken)` to `FirebaseAuth.instance.signInWithCredential(...)` (`google_auth.dart:42-51` requires at least one of `idToken` or `accessToken`).

3. **`firestore.rules` & `firestore.indexes.json` Exact Alignment**:
   - `/user_directory/{uid}` (`firestore.rules:23-34`): requires `uid == auth.uid`, `displayName` non-empty `<= 60` chars (ensure fallback if Firebase `User.displayName` is null/empty on first Google/Email login!), `shortCode` `6..10` chars (`IdGenerator.generateShortCode()` = 6 chars). `allow delete: if false`.
   - `/users/{uid}/wallets/{walletId}` bootstrap (`TASK_01` Req 2.4): seed `'wallet_cash'` (`Hand Cash`, `WalletType.handCash`, `isDefault: true`, `0` paisa), `'wallet_bkash'` (`bKash`, `WalletType.bkash`, `0` paisa), `'wallet_nagad'` (`Nagad`, `WalletType.nagad`, `0` paisa) when empty — note `AppUser.defaultWalletId` defaults to `'wallet_cash'` (`app_user.dart:13`), so matching `'wallet_cash'` prevents orphaned default wallet references!
   - `/connections/{connectionId}` (`firestore.rules:63-70`): `participantIds` must be `[uidMin, uidMax]` (length 2, distinct, containing `auth.uid`). Note: checking existence first or writing with immutable `participantIds` satisfies both `create` and `update` rules.
   - `/shared_loans/{loanId}` (`firestore.rules:75-94`): `LoanEntry.toMap()` already writes `'lenderUid'`, `'borrowerUid'`, `'createdByUid'`, `'participantIds'`, `'amountPaisa'`, and `'entryType'` (`'loan' | 'repayment' | 'settlement'`). On `flagDispute`, `softDeleteEntry`, and `resolveCounterpartyImpact`, **route to `/shared_loans/{entry.id}` when `entry.isSharedSynced == true` else `/users/{currentUid}/local_loans/{entry.id}`**, and never modify `participantIds` or `createdByUid` on update (`firestore.rules:88-89`).
   - Composite indexes (`firestore.indexes.json:17-40`): `/shared_loans` has `(participantIds CONTAINS, occurredAt DESC)`; `/users/{uid}/transactions` has `(occurredAt DESC)`.

4. **`FirestoreBudgetRepository.watchActiveBudget` Non-Nullable Contract**:
   - `BudgetRepository.watchActiveBudget` returns `Stream<BudgetPlan>` (non-nullable!). Compute `final window = LedgerCalculator.activeCycleWindow(referenceDate: DateTime.now(), cycleStartDay: cycleStartDay);` and watch `/users/{uid}/budgets/{window.cycleKey}`. When the document does not exist yet, yield a default `BudgetPlan(cycleKey: window.cycleKey, totalLimitPaisa: 0, startDate: window.startDate, endDate: window.endDate)` rather than throwing or hanging.

5. **Unit Testing Without `fake_cloud_firestore` (`test/data/firebase_mapping_test.dart`)**:
   - `pubspec.yaml` has **no** `fake_cloud_firestore` or `mockito`. Calling `FirebaseFirestore.instance` or `FirebaseAuth.instance` eagerly inside constructors when `Firebase.initializeApp()` has not run in `flutter test` will throw `[core/no-app]`. Design the 5 `Firestore*Repository` classes to either accept lazy/injected SDK getters or initialize Firestore/Auth lazily on method invocation, and expose pure Dart stream-combiner / batch-plan / document-mapping helpers so `test/data/firebase_mapping_test.dart` runs 100% offline in `flutter test`.

---

### 1.4 Test Layout & Flutter Environment

- **Flutter Binary Location & Version** (verified read-only):
  - Binary path: `/opt/flutter/bin/flutter` (also on `PATH` via `which flutter`).
  - SDK: **Flutter `3.50.0`** (`channel stable`, revision `ab2912035e`) • **Dart `3.14.0`** • DevTools `2.61.0`.
  - Key resolved packages (`.dart_tool/package_config.json`): `material_ui: 1.12.0`, `flutter_riverpod: 3.5.0`, `go_router: 18.1.5`, `firebase_core: 5.2.0`, `firebase_auth: 7.1.0`, `cloud_firestore: 7.2.0`, `google_sign_in: 7.2.0`, `flutter_local_notifications: 23.0.4`, `mobile_scanner: 7.5.0`.
- **Existing Test Files in `test/**` (9 total tests across 2 files)**:
  1. `test/domain/ledger_calculator_test.dart` (243 lines, **8 unit tests** across 3 `group`s):
     - Group `'Money integer paisa precision & formatting'` (2 tests, L11-27)
     - Group `'1-on-1 Net Balance & Smart Wallet Coupling'` (4 async tests against `InMemoryHostelStore`, L29-209: Rakib 10 loans = `৳500` Pabo + partial `৳200` repayment + reverse `৳350` loan -> `-৳50` Debo; lending deducts wallet without increasing budget; `resolveCounterpartyImpact(expenseLogged)` increases budget without changing wallet total; bKash Cash-Out `৳1,000` + `৳18.50` fee split)
     - Group `'IdGenerator & ReceiptFormatter'` (2 tests, L211-241)
  2. `test/widget_test.dart` (45 lines, **1 widget smoke test**):
     - Pumps `ProviderScope(child: HisabMateApp())`, verifies `'HisabMate'`, `'৳2,910'`, `'Pabo (To Receive)'`, `'৳500'`, scrolls to `'Pabo ৳500'`, and navigates across `'Khata'`, `'Wallets'`, and `'Budget'` tabs.
  - Neither `test/data/` nor `test/features/` exists yet (each task `TASK_01`..`TASK_06` owns its own isolated test file).

---

## 2. Logic Chain

1. **Direct inspection of `lib/core/**` and `lib/domain/**`** (`money.dart`, `id_generator.dart`, `receipt_formatter.dart`, `ledger_enums.dart`, all 6 model files, all 5 repository contracts, and `ledger_calculator.dart`) confirms that all domain invariants in `AGENTS.md` Laws 1–5 are already encoded in pure Dart: integer `paisa` everywhere, split `AppUser.toDirectoryMap()` / `toPrivateSettingsMap()`, `LoanEntry.toMap()` mapping `lenderId`/`borrowerId` to `'lenderUid'`/`'borrowerUid'`, and `LedgerCalculator.entryBelongsToContact` matching synced loans via `connectionId` so both roommates resolve the same `/shared_loans` entry regardless of local `contactId`.
2. **Comparison of `InMemoryHostelStore` (`in_memory_repositories.dart:27-710`) with `TASK_01_FIREBASE_REPOSITORIES.md` and `firestore.rules`** proves that every mutation required in `TASK_01` (`logExpense`, `logIncome`, `transferBetweenWallets`, `recordLoan`, `recordRepayment`, `resolveCounterpartyImpact`, `flagDispute`, `softDeleteEntry`) has an exact reference state transition in `InMemoryHostelStore` that translates 1-to-1 into Firestore `WriteBatch` + `FieldValue.increment(...)` operations.
3. **Inspection of `lib/data/` directory listing and `repository_providers.dart:55-98`** confirms `lib/data/firebase/` does not exist yet and all 5 `BackendMode.firebaseLive` branches are explicit placeholders returning `inMemoryStoreProvider`.
4. **Inspection of resolved `google_sign_in-7.2.0` in `.pub-cache`** uncovers a critical v7 API change (`GoogleSignIn.instance.initialize()` + `authenticate()` + `authentication.idToken` with no `accessToken`) that would cause compilation failure if `TASK_01` used legacy `google_sign_in` v6 idioms.

---

## 3. Caveats

- `lib/features/**` presentation screens were intentionally not deep-dived (outside `explorer_survey_2`'s foundation scope; covered by peer survey agents), except verifying route targets in `lib/core/router/app_router.dart` and widget smoke assertions in `test/widget_test.dart`.
- `flutter analyze` and `flutter test` were not executed during this read-only survey to avoid any `.dart_tool` timestamp mutations; binary availability and version were verified read-only via `/opt/flutter/bin/flutter --version`.

---

## 4. Conclusion

The foundation layer (`lib/core/**`, `lib/domain/**`, `lib/data/mock/**`, `lib/data/providers/**`) is complete, internally consistent with `firestore.rules`, and ready for parallel wave execution:
- **`TASK_01` agent** has clean, conflict-free ownership to create the 5 `Firestore*Repository` classes under `lib/data/firebase/`, wire lines 55-98 of `lib/data/providers/repository_providers.dart`, and add `test/data/firebase_mapping_test.dart`, paying special attention to `google_sign_in` 7.2.0's `GoogleSignIn.instance.initialize()` / `authenticate()` API, lazy Firebase instance access for unit tests, default `'wallet_cash'`/`'wallet_bkash'`/`'wallet_nagad'` seeding on first auth, and fallback `BudgetPlan` emission in `watchActiveBudget`.
- **`TASK_02`–`TASK_06` UI agents** should consume the existing providers in `repository_providers.dart` and summary types `ContactNetSummary`, `OverallDebtSummary`, and `BudgetStatusSummary` from `LedgerCalculator` without modifying `lib/domain/**`.

---

## 5. Verification Method

Run the following read-only/verification commands from `/home/antigravity/iftekhar-codemaster/budget`:
1. Confirm SDK & analyzer/test health:
   ```bash
   /opt/flutter/bin/flutter --version
   /opt/flutter/bin/flutter analyze
   /opt/flutter/bin/flutter test
   ```
2. Inspect key contract & rule alignment files directly:
   - `lib/domain/models/loan_entry.dart` (lines 137-194) vs `firestore.rules` (lines 75-94)
   - `lib/data/mock/in_memory_repositories.dart` (lines 265-689)
   - `lib/data/providers/repository_providers.dart` (lines 55-199)
3. **Invalidation conditions**: This report is invalidated if any file under `lib/core/`, `lib/domain/`, `lib/data/`, `firestore.rules`, or `pubspec.yaml` is modified after Step 0 Survey.
