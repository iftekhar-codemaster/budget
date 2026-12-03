# TASK 01 — Live Firebase Spark-Tier Repositories (`lib/data/firebase/`)

- **Recommended Agent**: **Neon** (multi-collection Firestore batch writes, merged streams, & Auth/Directory bootstrap)
- **Owned Write Paths**:
  - `lib/data/firebase/firestore_auth_repository.dart`
  - `lib/data/firebase/firestore_wallet_repository.dart`
  - `lib/data/firebase/firestore_contact_repository.dart`
  - `lib/data/firebase/firestore_loan_repository.dart`
  - `lib/data/firebase/firestore_budget_repository.dart`
  - `lib/data/providers/repository_providers.dart` (ONLY wire the `BackendMode.firebaseLive` branches!)
  - `test/data/firebase_mapping_test.dart`
- **Forbidden Paths**: `lib/domain/**`, `lib/features/**`, `firestore.rules`

---

## Objective
Implement all 5 domain repository contracts (`AuthRepository`, `WalletRepository`, `ContactRepository`, `LoanRepository`, `BudgetRepository`) against `firebase_auth`, `google_sign_in`, and `cloud_firestore` **strictly within the 100% Free Firebase Spark Tier** (NO Cloud Functions, NO Phone SMS OTP).

## Exact Implementation Requirements

1. **SDK & Import Rules**:
   - Use `package:material_ui/material_ui.dart` if UI types are ever referenced (never `package:flutter/material.dart`).
   - Enable Firestore offline persistence explicitly (`FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);`).

2. **`FirestoreAuthRepository` (`implements AuthRepository`)**:
   - Support Google Sign-In (`GoogleSignIn.instance` in `google_sign_in 7.x`) and Email/Password (`FirebaseAuth.instance`).
   - On first registration or first Google login:
     1. Generate a unique 6-char `shortCode` via `IdGenerator.generateShortCode()`.
     2. Write public discovery fields (`toDirectoryMap()`) to `/user_directory/{uid}`.
     3. Write private settings (`toPrivateSettingsMap()`) to `/users/{uid}`.
     4. Seed the 3 default wallets (`Hand Cash`, `bKash`, `Nagad` with `0` paisa) under `/users/{uid}/wallets/{walletId}` if the subcollection is empty!

3. **`FirestoreWalletRepository` (`implements WalletRepository`)**:
   - Use `WriteBatch` for atomic balance + transaction writes:
     - `logExpense`: `FieldValue.increment(-amountPaisa)` on `/users/{uid}/wallets/{walletId}` + new `WalletTransaction` (`countsTowardBudget: true`).
     - `logIncome`: `FieldValue.increment(amountPaisa)` + `WalletTransaction` (`countsTowardBudget: false`).
     - `transferBetweenWallets`: `fromWallet` increments `-(transferAmountPaisa + feePaisa)`, `toWallet` increments `+transferAmountPaisa`, logs `TransactionType.transfer` (`countsTowardBudget: false`), AND if `feePaisa > 0`, logs `TransactionType.transferFee` (`countsTowardBudget: true`, `categoryId: DefaultCategories.feesCategoryId`).

4. **`FirestoreContactRepository` (`implements ContactRepository`)**:
   - `lookupAppUserByCodeOrPhone(query)`:
     - Uppercase query: check `/user_directory` `.where('shortCode', isEqualTo: cleaned).limit(1)`.
     - If not found and `IdGenerator.normalizeBdPhone(query)` is non-null: check `.where('phoneNormalized', isEqualTo: phone).limit(1)`.
   - `linkAppUserContact`:
     - Compute `connectionId = IdGenerator.connectionIdFor(currentUser.uid, targetUser.uid)`.
     - Upsert `/connections/{connectionId}` with sorted `participantIds: [uidMin, uidMax]`.
     - Save `ContactPerson` in `/users/{currentUser.uid}/contacts/{contactId}`.

5. **`FirestoreLoanRepository` (`implements LoanRepository`)**:
   - `watchAllLoanEntries(uid)`: Combine real-time snapshots from:
     1. `/shared_loans` `.where('participantIds', arrayContains: uid)`
     2. `/users/{uid}/local_loans`
     Merge & sort descending by `occurredAt` (use a pure Dart `StreamController` combiner — no extra third-party rx package needed!).
   - `recordLoan` & `recordRepayment`:
     - Use `WriteBatch` so writing the loan (`shared_loans` when `contact.isSyncedAppUser` else `users/{uid}/local_loans`), decrementing/incrementing `/users/{currentUid}/wallets/{walletId}` via `FieldValue.increment`, and writing `/users/{currentUid}/transactions/{txId}` (`countsTowardBudget: false`) commit atomically even offline!
     - Ensure `lenderUid`, `borrowerUid`, `createdByUid`, `participantIds`, and `amountPaisa > 0` match [`firestore.rules`](../../firestore.rules) 100%.
   - `resolveCounterpartyImpact`:
     - Atomically update `counterpartyResolution` on `/shared_loans/{entry.id}` and, if `walletApplied` or `expenseLogged`, apply the corresponding wallet balance + `WalletTransaction` on `/users/{currentUid}/...` matching the exact logic in `InMemoryHostelStore.resolveCounterpartyImpact`.

6. **Wire DI & Tests**:
   - Update `lib/data/providers/repository_providers.dart` so `BackendMode.firebaseLive` returns your 5 `Firestore*Repository` instances.
   - Add serialization & batch-logic unit tests in `test/data/firebase_mapping_test.dart`.
   - Run `flutter analyze && flutter test` and verify `0` issues.
