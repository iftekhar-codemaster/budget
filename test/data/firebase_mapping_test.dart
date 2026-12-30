import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/constants/default_categories.dart';
import 'package:hisab_mate/core/utils/id_generator.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/data/firebase/firestore_auth_repository.dart';
import 'package:hisab_mate/data/firebase/firestore_budget_repository.dart';
import 'package:hisab_mate/data/firebase/firestore_contact_repository.dart';
import 'package:hisab_mate/data/firebase/firestore_loan_repository.dart';
import 'package:hisab_mate/data/firebase/firestore_wallet_repository.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/loan_entry.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/domain/models/wallet_transaction.dart';
import 'package:hisab_mate/domain/repositories/budget_repository.dart';
import 'package:hisab_mate/domain/repositories/contact_repository.dart';
import 'package:hisab_mate/domain/repositories/loan_repository.dart';
import 'package:hisab_mate/domain/repositories/wallet_repository.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';

class _SpyWalletRepository implements WalletRepository {
  final List<String> watchedWalletUids = [];
  final List<String> watchedTxUids = [];

  @override
  Stream<List<Wallet>> watchWallets(String uid) {
    watchedWalletUids.add(uid);
    return Stream.value(const <Wallet>[]);
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid) {
    watchedTxUids.add(uid);
    return Stream.value(const <WalletTransaction>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyContactRepository implements ContactRepository {
  final List<String> watchedUids = [];

  @override
  Stream<List<ContactPerson>> watchContacts(String uid) {
    watchedUids.add(uid);
    return Stream.value(const <ContactPerson>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyLoanRepository implements LoanRepository {
  final List<String> watchedUids = [];

  @override
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid) {
    watchedUids.add(uid);
    return Stream.value(const <LoanEntry>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyBudgetRepository implements BudgetRepository {
  final List<String> watchedUids = [];

  @override
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  }) {
    watchedUids.add(uid);
    return Stream.value(
      BudgetPlan(
        cycleKey: '2026-12-01',
        totalLimitPaisa: 0,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Lazy Firebase construction & DI switching', () {
    test('all 5 Firestore repositories construct without Firebase.initializeApp()', () {
      expect(() => FirestoreAuthRepository(), returnsNormally);
      expect(() => FirestoreWalletRepository(), returnsNormally);
      expect(() => FirestoreContactRepository(), returnsNormally);
      expect(() => FirestoreLoanRepository(), returnsNormally);
      expect(() => FirestoreBudgetRepository(), returnsNormally);
    });

    test('repository_providers switch on firebaseLive + isFirebaseInitialized + demoModeOverrideProvider', () {
      final demoContainer = ProviderContainer();
      addTearDown(demoContainer.dispose);
      expect(demoContainer.read(authRepositoryProvider), isA<InMemoryHostelStore>());
      expect(demoContainer.read(walletRepositoryProvider), isA<InMemoryHostelStore>());
      expect(demoContainer.read(contactRepositoryProvider), isA<InMemoryHostelStore>());
      expect(demoContainer.read(loanRepositoryProvider), isA<InMemoryHostelStore>());
      expect(demoContainer.read(budgetRepositoryProvider), isA<InMemoryHostelStore>());

      final uninitLiveContainer = ProviderContainer(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(
              backendMode: BackendMode.firebaseLive,
              isFirebaseInitialized: false,
            ),
          ),
        ],
      );
      addTearDown(uninitLiveContainer.dispose);
      expect(
        uninitLiveContainer.read(authRepositoryProvider),
        isA<InMemoryHostelStore>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(
              backendMode: BackendMode.firebaseLive,
              isFirebaseInitialized: true,
            ),
          ),
        ],
      );
      addTearDown(liveContainer.dispose);

      expect(liveContainer.read(authRepositoryProvider), isA<FirestoreAuthRepository>());
      expect(liveContainer.read(walletRepositoryProvider), isA<FirestoreWalletRepository>());
      expect(liveContainer.read(contactRepositoryProvider), isA<FirestoreContactRepository>());
      expect(liveContainer.read(loanRepositoryProvider), isA<FirestoreLoanRepository>());
      expect(liveContainer.read(budgetRepositoryProvider), isA<FirestoreBudgetRepository>());

      liveContainer.read(demoModeOverrideProvider.notifier).setEnabled(true);
      expect(liveContainer.read(authRepositoryProvider), isA<InMemoryHostelStore>());
      expect(liveContainer.read(walletRepositoryProvider), isA<InMemoryHostelStore>());
      expect(liveContainer.read(contactRepositoryProvider), isA<InMemoryHostelStore>());
      expect(liveContainer.read(loanRepositoryProvider), isA<InMemoryHostelStore>());
      expect(liveContainer.read(budgetRepositoryProvider), isA<InMemoryHostelStore>());
    });
  });

  group('Firestore round-trip model serialization', () {
    final fixedNow = DateTime(2026, 12, 10, 14, 30);

    test('AppUser directory vs private settings maps preserve fields and omit private data from directory', () {
      const user = AppUser(
        uid: 'uid_iftekhar',
        displayName: 'Iftekhar Rahman',
        shortCode: 'HM7K4P',
        email: 'iftekhar@cuet.ac.bd',
        phoneNormalized: '01711223344',
        bkashNumber: '01711223344',
        nagadNumber: '01811223344',
        photoUrl: 'https://example.com/avatar.png',
        budgetCycleStartDay: 5,
        defaultWalletId: 'wallet_bkash',
        nightlyReminderEnabled: false,
        nightlyReminderHour: 21,
        nightlyReminderMinute: 45,
      );

      final dirMap = user.toDirectoryMap();
      expect(dirMap['uid'], 'uid_iftekhar');
      expect(dirMap['displayName'], 'Iftekhar Rahman');
      expect(dirMap['shortCode'], 'HM7K4P');
      expect(dirMap['phoneNormalized'], '01711223344');
      expect(dirMap['bkashNumber'], '01711223344');
      expect(dirMap['nagadNumber'], '01811223344');
      expect(dirMap.containsKey('email'), isFalse);
      expect(dirMap.containsKey('budgetCycleStartDay'), isFalse);
      expect(dirMap.containsKey('defaultWalletId'), isFalse);

      final privateMap = user.toPrivateSettingsMap();
      final decoded = AppUser.fromMap(privateMap);
      expect(decoded.uid, user.uid);
      expect(decoded.displayName, user.displayName);
      expect(decoded.shortCode, user.shortCode);
      expect(decoded.email, user.email);
      expect(decoded.phoneNormalized, user.phoneNormalized);
      expect(decoded.bkashNumber, user.bkashNumber);
      expect(decoded.nagadNumber, user.nagadNumber);
      expect(decoded.photoUrl, user.photoUrl);
      expect(decoded.budgetCycleStartDay, 5);
      expect(decoded.defaultWalletId, 'wallet_bkash');
      expect(decoded.nightlyReminderEnabled, isFalse);
      expect(decoded.nightlyReminderHour, 21);
      expect(decoded.nightlyReminderMinute, 45);
    });

    test('Wallet & WalletTransaction round-trip with integer paisa and Timestamp', () {
      final wallet = Wallet(
        id: 'wallet_custom_1',
        name: 'Tuition Fund',
        type: WalletType.custom,
        balancePaisa: Money.fromTaka(2500),
        accountNumber: '01911000111',
        customColorValue: 0xFF6366F1,
        isDefault: false,
        isArchived: false,
        updatedAt: fixedNow,
      );

      final walletMap = wallet.toMap();
      expect(walletMap['balancePaisa'], 250000);
      expect(walletMap['updatedAt'], isA<Timestamp>());
      final decodedWallet = Wallet.fromMap(walletMap);
      expect(decodedWallet.id, wallet.id);
      expect(decodedWallet.name, wallet.name);
      expect(decodedWallet.type, WalletType.custom);
      expect(decodedWallet.balancePaisa, 250000);
      expect(decodedWallet.customColorValue, 0xFF6366F1);

      final tx = WalletTransaction(
        id: 'tx_1',
        type: TransactionType.transferFee,
        amountPaisa: Money.fromDecimalTaka(18.5),
        walletId: 'wallet_bkash',
        categoryId: DefaultCategories.feesCategoryId,
        note: 'Cash-Out fee',
        countsTowardBudget: true,
        occurredAt: fixedNow,
        createdAt: fixedNow,
      );

      final txMap = tx.toMap();
      expect(txMap['type'], 'transferFee');
      expect(txMap['amountPaisa'], 1850);
      expect(txMap['countsTowardBudget'], isTrue);
      final decodedTx = WalletTransaction.fromMap(txMap);
      expect(decodedTx.id, tx.id);
      expect(decodedTx.type, TransactionType.transferFee);
      expect(decodedTx.amountPaisa, 1850);
      expect(decodedTx.categoryId, DefaultCategories.feesCategoryId);
      expect(decodedTx.countsTowardBudget, isTrue);
      expect(decodedTx.occurredAt, fixedNow);
    });

    test('ContactPerson round-trips both synced friend and offline contact', () {
      final synced = ContactPerson(
        id: 'c_uid_rakib',
        displayName: 'Rakib Hasan',
        phoneNormalized: '01812345678',
        bkashNumber: '01812345678',
        isPinned: true,
        linkedUid: 'uid_rakib',
        connectionId: IdGenerator.connectionIdFor('uid_iftekhar', 'uid_rakib'),
        shortCode: 'HM304A',
        roleTag: 'Roommate',
        createdAt: fixedNow,
      );
      final decodedSynced = ContactPerson.fromMap(synced.toMap());
      expect(decodedSynced.isSyncedAppUser, isTrue);
      expect(decodedSynced.linkedUid, 'uid_rakib');
      expect(decodedSynced.connectionId, synced.connectionId);
      expect(decodedSynced.shortCode, 'HM304A');

      final offline = ContactPerson(
        id: 'c_tong',
        displayName: 'Tong Mama',
        roleTag: 'Tong / Shop',
        createdAt: fixedNow,
      );
      final decodedOffline = ContactPerson.fromMap(offline.toMap());
      expect(decodedOffline.isSyncedAppUser, isFalse);
      expect(decodedOffline.linkedUid, isNull);
    });

    test('LoanEntry writes firestore.rules keys lenderUid, borrowerUid, entryType and round-trips', () {
      final entry = LoanEntry(
        id: 'loan_42',
        contactId: 'c_rakib',
        connectionId: 'uid_iftekhar_uid_rakib',
        participantIds: const ['uid_iftekhar', 'uid_rakib'],
        lenderId: 'uid_iftekhar',
        borrowerId: 'uid_rakib',
        createdByUid: 'uid_iftekhar',
        entryType: LoanEntryType.loan,
        amountPaisa: Money.fromTaka(50),
        note: 'Tong tea',
        creatorWalletId: 'wallet_bkash',
        counterpartyUid: 'uid_rakib',
        counterpartyResolution: CounterpartyResolution.pending,
        isSharedSynced: true,
        isDisputed: true,
        disputeReason: 'Was ৳40 not ৳50',
        isDeleted: false,
        occurredAt: fixedNow,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      );

      final map = entry.toMap();
      expect(map['lenderUid'], 'uid_iftekhar');
      expect(map['borrowerUid'], 'uid_rakib');
      expect(map['createdByUid'], 'uid_iftekhar');
      expect(map['participantIds'], ['uid_iftekhar', 'uid_rakib']);
      expect(map['entryType'], 'loan');
      expect(map['amountPaisa'], 5000);
      expect(map['counterpartyResolution'], 'pending');
      expect(map['isDisputed'], isTrue);
      expect(map['disputeReason'], 'Was ৳40 not ৳50');
      expect(map['isDeleted'], isFalse);

      final decoded = LoanEntry.fromMap(map);
      expect(decoded.id, 'loan_42');
      expect(decoded.lenderId, 'uid_iftekhar');
      expect(decoded.borrowerId, 'uid_rakib');
      expect(decoded.entryType, LoanEntryType.loan);
      expect(decoded.counterpartyResolution, CounterpartyResolution.pending);
      expect(decoded.isDisputed, isTrue);
      expect(decoded.disputeReason, 'Was ৳40 not ৳50');
    });

    test('BudgetPlan coerces numeric categoryLimitsPaisa entries to integer paisa', () {
      final plan = BudgetPlan(
        cycleKey: '2026-12-01',
        totalLimitPaisa: Money.fromTaka(8000),
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31, 23, 59, 59),
        categoryLimitsPaisa: const {'tong_snacks': 60000, 'meal_dining': 350000},
      );

      final raw = plan.toMap();
      // Simulate Firestore returning num/double/int values inside map.
      raw['categoryLimitsPaisa'] = <String, dynamic>{
        'tong_snacks': 60000.0,
        'meal_dining': 350000,
        'invalid': 'ignored',
      };

      final decoded = BudgetPlan.fromMap(raw);
      expect(decoded.cycleKey, '2026-12-01');
      expect(decoded.totalLimitPaisa, 800000);
      expect(decoded.categoryLimitsPaisa, const {
        'tong_snacks': 60000,
        'meal_dining': 350000,
      });
    });
  });

  group('FirestoreLoanRepository.mergeAndSortLoanLists', () {
    LoanEntry makeEntry(String id, DateTime occurredAt, {bool shared = false}) {
      return LoanEntry(
        id: id,
        contactId: 'c_1',
        lenderId: 'uid_a',
        borrowerId: 'uid_b',
        createdByUid: 'uid_a',
        entryType: LoanEntryType.loan,
        amountPaisa: 5000,
        isSharedSynced: shared,
        note: shared ? 'shared' : 'local',
        occurredAt: occurredAt,
        createdAt: occurredAt,
        updatedAt: occurredAt,
      );
    }

    test('merges shared & local lists descending by occurredAt and deduplicates by id', () {
      final t1 = DateTime(2026, 12, 1, 10);
      final t2 = DateTime(2026, 12, 5, 12);
      final t3 = DateTime(2026, 12, 9, 18);

      final shared = [
        makeEntry('e_dup', t2, shared: true),
        makeEntry('e_latest', t3, shared: true),
      ];
      final local = [
        makeEntry('e_oldest', t1, shared: false),
        makeEntry('e_dup', t2, shared: false),
      ];

      final merged = FirestoreLoanRepository.mergeAndSortLoanLists(shared, local);
      expect(merged.map((e) => e.id).toList(), ['e_latest', 'e_dup', 'e_oldest']);
      expect(merged[1].isSharedSynced, isTrue);
      expect(merged[1].note, 'shared');
    });
  });

  group('Pure batch & Smart Wallet Coupling helpers', () {
    final now = DateTime(2026, 12, 10, 15, 0);

    test('Auth sanitization & default 3 zero-balance wallets', () {
      expect(
        FirestoreAuthRepository.sanitizeDisplayName('   ', email: 'rakib@cuet.ac.bd'),
        'rakib',
      );
      expect(
        FirestoreAuthRepository.sanitizeDisplayName('x' * 75),
        hasLength(60),
      );
      expect(FirestoreAuthRepository.sanitizeShortCode('hm7k4p'), 'HM7K4P');
      expect(
        FirestoreAuthRepository.sanitizeShortCode('bad').length,
        inInclusiveRange(6, 10),
      );

      final wallets = FirestoreAuthRepository.buildDefaultWallets(now);
      expect(wallets.map((w) => w.id), ['wallet_cash', 'wallet_bkash', 'wallet_nagad']);
      expect(wallets.every((w) => w.balancePaisa == 0), isTrue);
      expect(wallets.firstWhere((w) => w.id == 'wallet_cash').isDefault, isTrue);
    });

    test('Wallet transfer plan splits bKash Cash-Out principal and fee into budget', () {
      final plan = FirestoreWalletRepository.buildTransferPlan(
        transferTxId: 'tx_transfer',
        feeTxId: 'tx_fee',
        fromWalletId: 'wallet_bkash',
        toWalletId: 'wallet_cash',
        transferAmountPaisa: Money.fromTaka(1000),
        feePaisa: Money.fromDecimalTaka(18.5),
        occurredAt: now,
        createdAt: now,
      );

      expect(plan.fromDeltaPaisa, -101850);
      expect(plan.toDeltaPaisa, 100000);
      expect(plan.transferTx.countsTowardBudget, isFalse);
      expect(plan.feeTx, isNotNull);
      expect(plan.feeTx!.type, TransactionType.transferFee);
      expect(plan.feeTx!.amountPaisa, 1850);
      expect(plan.feeTx!.countsTowardBudget, isTrue);
      expect(plan.feeTx!.categoryId, DefaultCategories.feesCategoryId);

      expect(
        () => FirestoreWalletRepository.buildTransferPlan(
          transferTxId: 'a',
          feeTxId: 'b',
          fromWalletId: 'wallet_cash',
          toWalletId: 'wallet_cash',
          transferAmountPaisa: 1000,
          feePaisa: 0,
          occurredAt: now,
          createdAt: now,
        ),
        throwsArgumentError,
      );
    });

    test('Contact connection payload generates sorted 2-participant array matching rules', () {
      final payload = FirestoreContactRepository.buildConnectionPayload(
        uidA: 'uid_z',
        uidB: 'uid_a',
        updatedAt: now,
      );
      expect(payload['id'], 'uid_a_uid_z');
      expect(payload['participantIds'], ['uid_a', 'uid_z']);
      expect(payload['updatedAt'], isA<Timestamp>());
    });

    test('Loan & CounterpartyResolution plans preserve Smart Wallet Coupling & rules invariants', () {
      final friend = ContactPerson(
        id: 'c_uid_rakib',
        displayName: 'Rakib',
        linkedUid: 'uid_rakib',
        connectionId: 'uid_iftekhar_uid_rakib',
        createdAt: now,
      );

      final loanPlan = FirestoreLoanRepository.buildLoanWritePlan(
        entryId: 'loan_1',
        txId: 'tx_loan_1',
        currentUid: 'uid_iftekhar',
        contact: friend,
        currentUserIsLender: true,
        amountPaisa: Money.fromTaka(50),
        now: now,
        walletId: 'wallet_bkash',
        note: 'Tong tea',
      );

      expect(loanPlan.entry.participantIds, ['uid_iftekhar', 'uid_rakib']);
      expect(loanPlan.entry.lenderId, 'uid_iftekhar');
      expect(loanPlan.entry.borrowerId, 'uid_rakib');
      expect(loanPlan.entry.amountPaisa, 5000);
      expect(loanPlan.entry.counterpartyResolution, CounterpartyResolution.pending);
      expect(loanPlan.walletDeltaPaisa, -5000);
      expect(loanPlan.walletTransaction!.type, TransactionType.loanOut);
      expect(loanPlan.walletTransaction!.countsTowardBudget, isFalse);

      // Counterparty chooses `walletApplied` (+৳50 into Hand Cash, non-budget)
      final walletRes = FirestoreLoanRepository.buildCounterpartyResolutionPlan(
        txId: 'tx_res_wallet',
        currentUid: 'uid_rakib',
        entry: loanPlan.entry,
        resolution: CounterpartyResolution.walletApplied,
        now: now,
        targetWalletId: 'wallet_cash',
      );
      expect(walletRes.walletDeltaPaisa, 5000);
      expect(walletRes.walletTransaction!.type, TransactionType.loanIn);
      expect(walletRes.walletTransaction!.countsTowardBudget, isFalse);

      // Counterparty chooses `expenseLogged` (Paid-for-me -> budget +৳50, wallet untouched)
      final expenseRes = FirestoreLoanRepository.buildCounterpartyResolutionPlan(
        txId: 'tx_res_expense',
        currentUid: 'uid_rakib',
        entry: loanPlan.entry,
        resolution: CounterpartyResolution.expenseLogged,
        now: now,
        expenseCategoryId: 'tong_snacks',
      );
      expect(expenseRes.walletDeltaPaisa, 0);
      expect(expenseRes.targetWalletId, isNull);
      expect(expenseRes.walletTransaction!.type, TransactionType.expense);
      expect(expenseRes.walletTransaction!.countsTowardBudget, isTrue);
      expect(expenseRes.walletTransaction!.categoryId, 'tong_snacks');

      // Repayment received into Hand Cash
      final repPlan = FirestoreLoanRepository.buildRepaymentWritePlan(
        entryId: 'rep_1',
        txId: 'tx_rep_1',
        currentUid: 'uid_iftekhar',
        contact: friend,
        currentUserPaidBack: false,
        amountPaisa: Money.fromTaka(50),
        now: now,
        walletId: 'wallet_cash',
        isFullSettlement: true,
      );
      expect(repPlan.entry.entryType, LoanEntryType.settlement);
      expect(repPlan.walletDeltaPaisa, 5000);
      expect(repPlan.walletTransaction!.type, TransactionType.repaymentIn);
      expect(repPlan.walletTransaction!.countsTowardBudget, isFalse);
    });

    test('FirestoreBudgetRepository.mapBudgetSnapshot returns default zero-cap BudgetPlan when missing', () {
      final window = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime(2026, 12, 10),
        cycleStartDay: 5,
      );
      final missing = FirestoreBudgetRepository.mapBudgetSnapshot(
        data: null,
        exists: false,
        window: window,
      );

      expect(missing.cycleKey, window.cycleKey);
      expect(missing.totalLimitPaisa, 0);
      expect(missing.startDate, window.startDate);
      expect(missing.endDate, window.endDate);
    });
  });

  group('Gate 2 Regression Repairs', () {
    test('unauthenticated/loading firebaseLive container never queries Firestore with demoUser.uid', () async {
      final authCtrl = StreamController<AppUser?>.broadcast();
      addTearDown(authCtrl.close);

      final spyWallet = _SpyWalletRepository();
      final spyContact = _SpyContactRepository();
      final spyLoan = _SpyLoanRepository();
      final spyBudget = _SpyBudgetRepository();

      final container = ProviderContainer(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(
              backendMode: BackendMode.firebaseLive,
              isFirebaseInitialized: true,
            ),
          ),
          currentUserProvider.overrideWith((ref) => authCtrl.stream),
          walletRepositoryProvider.overrideWithValue(spyWallet),
          contactRepositoryProvider.overrideWithValue(spyContact),
          loanRepositoryProvider.overrideWithValue(spyLoan),
          budgetRepositoryProvider.overrideWithValue(spyBudget),
        ],
      );
      addTearDown(container.dispose);

      // Keep providers active just like a mounted widget tree (`ref.watch`).
      container.listen(currentUserProvider, (_, _) {});
      container.listen(walletsStreamProvider, (_, _) {});
      container.listen(transactionsStreamProvider, (_, _) {});
      container.listen(contactsStreamProvider, (_, _) {});
      container.listen(allLoanEntriesStreamProvider, (_, _) {});
      container.listen(activeBudgetStreamProvider, (_, _) {});

      // 1. Cold start (AsyncLoading): no repository watch calls should happen.
      expect(await container.read(walletsStreamProvider.future), isEmpty);
      expect(await container.read(transactionsStreamProvider.future), isEmpty);
      expect(await container.read(contactsStreamProvider.future), isEmpty);
      expect(await container.read(allLoanEntriesStreamProvider.future), isEmpty);
      expect(container.read(activeBudgetStreamProvider).isLoading, isTrue);

      expect(spyWallet.watchedWalletUids, isEmpty);
      expect(spyWallet.watchedTxUids, isEmpty);
      expect(spyContact.watchedUids, isEmpty);
      expect(spyLoan.watchedUids, isEmpty);
      expect(spyBudget.watchedUids, isEmpty);

      // 2. Signed out (AsyncData(null)): still no repository watch calls with demoUser.uid.
      authCtrl.add(null);
      await Future<void>.delayed(Duration.zero);

      expect(await container.read(walletsStreamProvider.future), isEmpty);
      expect(await container.read(transactionsStreamProvider.future), isEmpty);
      expect(await container.read(contactsStreamProvider.future), isEmpty);
      expect(await container.read(allLoanEntriesStreamProvider.future), isEmpty);

      expect(spyWallet.watchedWalletUids, isEmpty);
      expect(spyWallet.watchedTxUids, isEmpty);
      expect(spyContact.watchedUids, isEmpty);
      expect(spyLoan.watchedUids, isEmpty);
      expect(spyBudget.watchedUids, isEmpty);

      // 3. Once signed in, queries fire strictly for the signed-in UID (never demoUser.uid).
      const signedInUser = AppUser(
        uid: 'uid_real_student',
        displayName: 'Real Student',
        shortCode: 'HM999Z',
      );
      authCtrl.add(signedInUser);
      await Future<void>.delayed(Duration.zero);

      await container.read(walletsStreamProvider.future);
      await container.read(transactionsStreamProvider.future);
      await container.read(contactsStreamProvider.future);
      await container.read(allLoanEntriesStreamProvider.future);
      await container.read(activeBudgetStreamProvider.future);

      expect(spyWallet.watchedWalletUids, ['uid_real_student']);
      expect(spyWallet.watchedTxUids, ['uid_real_student']);
      expect(spyContact.watchedUids, ['uid_real_student']);
      expect(spyLoan.watchedUids, ['uid_real_student']);
      expect(spyBudget.watchedUids, ['uid_real_student']);
      expect(
        [
          ...spyWallet.watchedWalletUids,
          ...spyContact.watchedUids,
          ...spyLoan.watchedUids,
          ...spyBudget.watchedUids,
        ],
        isNot(contains(HostelSeedData.demoUser.uid)),
      );
    });

    test('walletReversalDeltaForTransaction computes exact reversal deltas across transaction types', () {
      final now = DateTime(2026, 12, 10, 15, 0);

      WalletTransaction makeTx(TransactionType type, int paisa, {bool budget = false}) {
        return WalletTransaction(
          id: 'tx_${type.wireValue}',
          type: type,
          amountPaisa: paisa,
          walletId: 'wallet_bkash',
          countsTowardBudget: budget,
          occurredAt: now,
          createdAt: now,
        );
      }

      expect(
        FirestoreLoanRepository.walletReversalDeltaForTransaction(
          makeTx(TransactionType.loanOut, 5000),
        ),
        5000,
      );
      expect(
        FirestoreLoanRepository.walletReversalDeltaForTransaction(
          makeTx(TransactionType.repaymentOut, 15000),
        ),
        15000,
      );
      expect(
        FirestoreLoanRepository.walletReversalDeltaForTransaction(
          makeTx(TransactionType.loanIn, 10000),
        ),
        -10000,
      );
      expect(
        FirestoreLoanRepository.walletReversalDeltaForTransaction(
          makeTx(TransactionType.repaymentIn, 20000),
        ),
        -20000,
      );
      expect(
        FirestoreLoanRepository.walletReversalDeltaForTransaction(
          makeTx(TransactionType.expense, 5000, budget: true),
        ),
        0,
      );
    });

    test('InMemoryHostelStore.softDeleteEntry reverses wallet balance, cleans linked transactions, and preserves seeded entries', () async {
      final now = DateTime(2026, 12, 10, 15, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;
      final contacts = await store.watchContacts(uid).first;
      final rakib = contacts.firstWhere((c) => c.id == 'c_rakib');

      final initialCash = (await store.watchWallets(uid).first)
          .firstWhere((w) => w.id == 'wallet_cash')
          .balancePaisa;
      final initialBkash = (await store.watchWallets(uid).first)
          .firstWhere((w) => w.id == 'wallet_bkash')
          .balancePaisa;
      final initialTxCount = (await store.watchTransactions(uid).first).length;

      // 1. Lend ৳50 from bKash -> bKash drops 5000 paisa and linked tx is added.
      final lentEntry = await store.recordLoan(
        currentUid: uid,
        contact: rakib,
        currentUserIsLender: true,
        amountPaisa: Money.fromTaka(50),
        walletId: 'wallet_bkash',
        note: 'UNDO test tea',
        occurredAt: now,
      );
      expect(
        (await store.watchWallets(uid).first)
            .firstWhere((w) => w.id == 'wallet_bkash')
            .balancePaisa,
        initialBkash - 5000,
      );
      expect((await store.watchTransactions(uid).first).length, initialTxCount + 1);

      // Soft-delete (UNDO) -> bKash restores to initialBkash and linked tx disappears.
      await store.softDeleteEntry(currentUid: uid, entry: lentEntry);
      // Calling softDeleteEntry a second time must be idempotent (no double-restore).
      await store.softDeleteEntry(currentUid: uid, entry: lentEntry);

      expect(
        (await store.watchWallets(uid).first)
            .firstWhere((w) => w.id == 'wallet_bkash')
            .balancePaisa,
        initialBkash,
      );
      final txsAfterUndo = await store.watchTransactions(uid).first;
      expect(txsAfterUndo.length, initialTxCount);
      expect(txsAfterUndo.any((t) => t.linkedLoanEntryId == lentEntry.id), isFalse);
      expect(
        (await store.watchAllLoanEntries(uid).first)
            .firstWhere((e) => e.id == lentEntry.id)
            .isDeleted,
        isTrue,
      );

      // 2. Borrow ৳100 into Hand Cash -> softDeleteEntry deducts back 10000 paisa.
      final borrowedEntry = await store.recordLoan(
        currentUid: uid,
        contact: rakib,
        currentUserIsLender: false,
        amountPaisa: Money.fromTaka(100),
        walletId: 'wallet_cash',
        occurredAt: now,
      );
      await store.softDeleteEntry(currentUid: uid, entry: borrowedEntry);
      expect(
        (await store.watchWallets(uid).first)
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa,
        initialCash,
      );

      // 3. Seeded entry with no linked WalletTransaction keeps Hand Cash at ৳640.
      final seededEntry = (await store.watchAllLoanEntries(uid).first)
          .firstWhere((e) => e.id.startsWith('seed_rakib_'));
      await store.softDeleteEntry(currentUid: uid, entry: seededEntry);
      expect(
        (await store.watchWallets(uid).first)
            .firstWhere((w) => w.id == 'wallet_cash')
            .balancePaisa,
        initialCash,
      );
    });

    test('FirestoreContactRepository.buildContactUpdatePayload validates, normalizes BD phones, clears blanks, and protects synced fields', () {
      final offlinePayload =
          FirestoreContactRepository.buildContactUpdatePayload(
        displayName: '  Tong Mama  ',
        phone: '+880 1711-223344',
        bkashNumber: '',
        nagadNumber: '01811223344',
        roleTag: '  ',
        isPinned: true,
        isSyncedContact: false,
      );
      expect(offlinePayload['displayName'], 'Tong Mama');
      expect(offlinePayload['phoneNormalized'], '01711223344');
      expect(offlinePayload['bkashNumber'], isNull);
      expect(offlinePayload['nagadNumber'], '01811223344');
      expect(offlinePayload['roleTag'], isNull);
      expect(offlinePayload['isPinned'], isTrue);

      final syncedPayload =
          FirestoreContactRepository.buildContactUpdatePayload(
        displayName: 'Ignored Name',
        phone: '01711223344',
        bkashNumber: '01711223344',
        roleTag: 'Room 402',
        isPinned: false,
        isSyncedContact: true,
      );
      expect(syncedPayload.keys, containsAll(<String>['roleTag', 'isPinned']));
      expect(syncedPayload.containsKey('displayName'), isFalse);
      expect(syncedPayload.containsKey('phoneNormalized'), isFalse);
      expect(syncedPayload['roleTag'], 'Room 402');
      expect(syncedPayload['isPinned'], isFalse);

      expect(
        () => FirestoreContactRepository.buildContactUpdatePayload(
          displayName: '   ',
        ),
        throwsArgumentError,
      );
    });
  });
}
