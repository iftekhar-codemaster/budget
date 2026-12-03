import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/models/wallet_transaction.dart';
import '../../domain/repositories/loan_repository.dart';

/// Pure batch plan for recording a loan or repayment with Smart Wallet Coupling.
class LoanWritePlan {
  const LoanWritePlan({
    required this.entry,
    required this.walletDeltaPaisa,
    this.walletTransaction,
  });

  final LoanEntry entry;
  final int walletDeltaPaisa;
  final WalletTransaction? walletTransaction;
}

/// Pure batch plan for resolving a counterparty's synced loan entry.
class CounterpartyResolutionPlan {
  const CounterpartyResolutionPlan({
    required this.walletDeltaPaisa,
    this.targetWalletId,
    this.walletTransaction,
  });

  final int walletDeltaPaisa;
  final String? targetWalletId;
  final WalletTransaction? walletTransaction;
}

/// Live Firestore implementation of [LoanRepository].
///
/// Combines `/shared_loans` (2-way synced 1-on-1 entries) and
/// `/users/{uid}/local_loans` (offline contacts) using a pure Dart
/// [StreamController] combiner and commits wallet coupling atomically via
/// [WriteBatch].
class FirestoreLoanRepository implements LoanRepository {
  FirestoreLoanRepository({
    FirebaseFirestore? firestore,
    Uuid? uuid,
  })  : _firestoreOverride = firestore,
        _uuidOverride = uuid;

  final FirebaseFirestore? _firestoreOverride;
  final Uuid? _uuidOverride;

  static final Expando<bool> _persistenceConfigured =
      Expando<bool>('loanPersistence');

  FirebaseFirestore get _db {
    final db = _firestoreOverride ?? FirebaseFirestore.instance;
    if (_persistenceConfigured[db] != true) {
      _persistenceConfigured[db] = true;
      try {
        if (db.settings.persistenceEnabled != true) {
          db.settings = const Settings(persistenceEnabled: true);
        }
      } catch (_) {
        // Ignore if settings are already locked or in a test environment.
      }
    }
    return db;
  }

  Uuid get _uuid => _uuidOverride ?? const Uuid();

  /// Returns the wallet balance delta required to reverse [tx] when its linked
  /// [LoanEntry] is soft-deleted.
  ///
  /// Only non-budget-counting loan/repayment wallet movements adjust wallet
  /// balances (`loanOut` / `repaymentOut` -> `+amountPaisa`; `loanIn` /
  /// `repaymentIn` -> `-amountPaisa`). `expenseLogged` entries never modified
  /// a wallet (`countsTowardBudget == true`) and return `0`.
  static int walletReversalDeltaForTransaction(WalletTransaction tx) {
    if (tx.countsTowardBudget) return 0;
    return switch (tx.type) {
      TransactionType.loanOut || TransactionType.repaymentOut => tx.amountPaisa,
      TransactionType.loanIn || TransactionType.repaymentIn => -tx.amountPaisa,
      _ => 0,
    };
  }

  /// Merges `/shared_loans` and `/users/{uid}/local_loans`, deduplicates by
  /// `id` (shared entries take precedence), and sorts descending by `occurredAt`.
  static List<LoanEntry> mergeAndSortLoanLists(
    List<LoanEntry> shared,
    List<LoanEntry> local,
  ) {
    final byId = <String, LoanEntry>{};
    for (final entry in local) {
      byId[entry.id] = entry;
    }
    for (final entry in shared) {
      byId[entry.id] = entry;
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return List.unmodifiable(merged);
  }

  /// Pure builder for [recordLoan] matching Smart Wallet Coupling & `firestore.rules`.
  static LoanWritePlan buildLoanWritePlan({
    required String entryId,
    required String txId,
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserIsLender,
    required int amountPaisa,
    required DateTime now,
    String? walletId,
    String note = '',
    DateTime? occurredAt,
  }) {
    if (amountPaisa <= 0) {
      throw ArgumentError('Loan amount must be positive.');
    }
    if (contact.isSyncedAppUser && contact.linkedUid == currentUid) {
      throw ArgumentError('Cannot record a synced loan with yourself.');
    }

    final ts = occurredAt ?? now;
    final counterpartyKey =
        contact.isSyncedAppUser ? contact.linkedUid! : 'local:${contact.id}';
    final participants = contact.isSyncedAppUser
        ? ([currentUid, contact.linkedUid!]..sort())
        : const <String>[];

    final entry = LoanEntry(
      id: entryId,
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: participants,
      lenderId: currentUserIsLender ? currentUid : counterpartyKey,
      borrowerId: currentUserIsLender ? counterpartyKey : currentUid,
      createdByUid: currentUid,
      entryType: LoanEntryType.loan,
      amountPaisa: amountPaisa,
      note: note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: contact.isSyncedAppUser
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: contact.isSyncedAppUser,
      occurredAt: ts,
      createdAt: now,
      updatedAt: now,
    );

    if (walletId != null && walletId.isNotEmpty) {
      final walletDelta = currentUserIsLender ? -amountPaisa : amountPaisa;
      final tx = WalletTransaction(
        id: txId,
        type: currentUserIsLender
            ? TransactionType.loanOut
            : TransactionType.loanIn,
        amountPaisa: amountPaisa,
        walletId: walletId,
        note: note.isEmpty
            ? '${currentUserIsLender ? "Lent to" : "Borrowed from"} ${contact.displayName}'
            : note,
        linkedLoanEntryId: entry.id,
        contactNameSnapshot: contact.displayName,
        countsTowardBudget: false,
        occurredAt: ts,
        createdAt: now,
      );
      return LoanWritePlan(
        entry: entry,
        walletDeltaPaisa: walletDelta,
        walletTransaction: tx,
      );
    }

    return LoanWritePlan(entry: entry, walletDeltaPaisa: 0);
  }

  /// Pure builder for [recordRepayment] matching Smart Wallet Coupling & `firestore.rules`.
  static LoanWritePlan buildRepaymentWritePlan({
    required String entryId,
    required String txId,
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserPaidBack,
    required int amountPaisa,
    required DateTime now,
    String? walletId,
    bool isFullSettlement = false,
    String note = '',
    DateTime? occurredAt,
  }) {
    if (amountPaisa <= 0) {
      throw ArgumentError('Repayment amount must be positive.');
    }
    if (contact.isSyncedAppUser && contact.linkedUid == currentUid) {
      throw ArgumentError('Cannot record a synced repayment with yourself.');
    }

    final ts = occurredAt ?? now;
    final counterpartyKey =
        contact.isSyncedAppUser ? contact.linkedUid! : 'local:${contact.id}';
    final participants = contact.isSyncedAppUser
        ? ([currentUid, contact.linkedUid!]..sort())
        : const <String>[];

    final entry = LoanEntry(
      id: entryId,
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: participants,
      lenderId: currentUserPaidBack ? counterpartyKey : currentUid,
      borrowerId: currentUserPaidBack ? currentUid : counterpartyKey,
      createdByUid: currentUid,
      entryType:
          isFullSettlement ? LoanEntryType.settlement : LoanEntryType.repayment,
      amountPaisa: amountPaisa,
      note: note.isEmpty
          ? (isFullSettlement ? 'Settled up' : 'Repayment')
          : note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: contact.isSyncedAppUser
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: contact.isSyncedAppUser,
      occurredAt: ts,
      createdAt: now,
      updatedAt: now,
    );

    if (walletId != null && walletId.isNotEmpty) {
      final walletDelta = currentUserPaidBack ? -amountPaisa : amountPaisa;
      final tx = WalletTransaction(
        id: txId,
        type: currentUserPaidBack
            ? TransactionType.repaymentOut
            : TransactionType.repaymentIn,
        amountPaisa: amountPaisa,
        walletId: walletId,
        note: entry.note,
        linkedLoanEntryId: entry.id,
        contactNameSnapshot: contact.displayName,
        countsTowardBudget: false,
        occurredAt: ts,
        createdAt: now,
      );
      return LoanWritePlan(
        entry: entry,
        walletDeltaPaisa: walletDelta,
        walletTransaction: tx,
      );
    }

    return LoanWritePlan(entry: entry, walletDeltaPaisa: 0);
  }

  /// Pure builder for [resolveCounterpartyImpact] matching `InMemoryHostelStore`.
  static CounterpartyResolutionPlan buildCounterpartyResolutionPlan({
    required String txId,
    required String currentUid,
    required LoanEntry entry,
    required CounterpartyResolution resolution,
    required DateTime now,
    String? targetWalletId,
    String? expenseCategoryId,
  }) {
    if (resolution == CounterpartyResolution.walletApplied &&
        targetWalletId != null &&
        targetWalletId.isNotEmpty) {
      final bool receivedMoney = switch (entry.entryType) {
        LoanEntryType.loan => entry.borrowerId == currentUid,
        LoanEntryType.repayment || LoanEntryType.settlement =>
          entry.lenderId == currentUid,
      };
      final delta = receivedMoney ? entry.amountPaisa : -entry.amountPaisa;
      final txType = switch (entry.entryType) {
        LoanEntryType.loan =>
          receivedMoney ? TransactionType.loanIn : TransactionType.loanOut,
        LoanEntryType.repayment || LoanEntryType.settlement => receivedMoney
            ? TransactionType.repaymentIn
            : TransactionType.repaymentOut,
      };

      return CounterpartyResolutionPlan(
        walletDeltaPaisa: delta,
        targetWalletId: targetWalletId,
        walletTransaction: WalletTransaction(
          id: txId,
          type: txType,
          amountPaisa: entry.amountPaisa,
          walletId: targetWalletId,
          note: entry.note.isEmpty ? 'Synced friend entry' : entry.note,
          linkedLoanEntryId: entry.id,
          countsTowardBudget: false,
          occurredAt: entry.occurredAt,
          createdAt: now,
        ),
      );
    }

    if (resolution == CounterpartyResolution.expenseLogged) {
      return CounterpartyResolutionPlan(
        walletDeltaPaisa: 0,
        walletTransaction: WalletTransaction(
          id: txId,
          type: TransactionType.expense,
          amountPaisa: entry.amountPaisa,
          walletId: targetWalletId ?? 'paid_on_credit',
          categoryId: expenseCategoryId ?? 'tong_snacks',
          note: entry.note.isEmpty
              ? 'Paid on my behalf (credit)'
              : '${entry.note} (paid by friend)',
          linkedLoanEntryId: entry.id,
          countsTowardBudget: true,
          occurredAt: entry.occurredAt,
          createdAt: now,
        ),
      );
    }

    return const CounterpartyResolutionPlan(walletDeltaPaisa: 0);
  }

  DocumentReference<Map<String, dynamic>> _loanDocRef(
    String currentUid,
    LoanEntry entry,
  ) {
    if (entry.isSharedSynced) {
      return _db.collection('shared_loans').doc(entry.id);
    }
    return _db
        .collection('users')
        .doc(currentUid)
        .collection('local_loans')
        .doc(entry.id);
  }

  @override
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid) {
    late final StreamController<List<LoanEntry>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sharedSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? localSub;

    var sharedEntries = const <LoanEntry>[];
    var localEntries = const <LoanEntry>[];

    void emitMerged() {
      if (!controller.isClosed) {
        controller.add(mergeAndSortLoanLists(sharedEntries, localEntries));
      }
    }

    controller = StreamController<List<LoanEntry>>(
      onListen: () {
        sharedSub = _db
            .collection('shared_loans')
            .where('participantIds', arrayContains: uid)
            .orderBy('occurredAt', descending: true)
            .snapshots()
            .listen(
              (snap) {
                sharedEntries = snap.docs
                    .map(
                      (doc) => LoanEntry.fromMap({
                        ...doc.data(),
                        'id': doc.id,
                      }),
                    )
                    .toList();
                emitMerged();
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!controller.isClosed) {
                  controller.addError(error, stackTrace);
                }
              },
            );

        localSub = _db
            .collection('users')
            .doc(uid)
            .collection('local_loans')
            .snapshots()
            .listen(
              (snap) {
                localEntries = snap.docs
                    .map(
                      (doc) => LoanEntry.fromMap({
                        ...doc.data(),
                        'id': doc.id,
                      }),
                    )
                    .toList();
                emitMerged();
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!controller.isClosed) {
                  controller.addError(error, stackTrace);
                }
              },
            );
      },
      onCancel: () async {
        await sharedSub?.cancel();
        await localSub?.cancel();
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );

    return controller.stream;
  }

  @override
  Future<LoanEntry> recordLoan({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserIsLender,
    required int amountPaisa,
    String? walletId,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = DateTime.now();
    final plan = buildLoanWritePlan(
      entryId: 'loan_${_uuid.v4()}',
      txId: 'tx_${_uuid.v4()}',
      currentUid: currentUid,
      contact: contact,
      currentUserIsLender: currentUserIsLender,
      amountPaisa: amountPaisa,
      now: now,
      walletId: walletId,
      note: note,
      occurredAt: occurredAt,
    );

    final batch = _db.batch();
    batch.set(_loanDocRef(currentUid, plan.entry), plan.entry.toMap());

    if (walletId != null &&
        walletId.isNotEmpty &&
        plan.walletTransaction != null) {
      final userDoc = _db.collection('users').doc(currentUid);
      batch.update(userDoc.collection('wallets').doc(walletId), {
        'balancePaisa': FieldValue.increment(plan.walletDeltaPaisa),
        'updatedAt': Timestamp.fromDate(now),
      });
      batch.set(
        userDoc.collection('transactions').doc(plan.walletTransaction!.id),
        plan.walletTransaction!.toMap(),
      );
    }

    await batch.commit();
    return plan.entry;
  }

  @override
  Future<LoanEntry> recordRepayment({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserPaidBack,
    required int amountPaisa,
    String? walletId,
    bool isFullSettlement = false,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = DateTime.now();
    final plan = buildRepaymentWritePlan(
      entryId: 'rep_${_uuid.v4()}',
      txId: 'tx_${_uuid.v4()}',
      currentUid: currentUid,
      contact: contact,
      currentUserPaidBack: currentUserPaidBack,
      amountPaisa: amountPaisa,
      now: now,
      walletId: walletId,
      isFullSettlement: isFullSettlement,
      note: note,
      occurredAt: occurredAt,
    );

    final batch = _db.batch();
    batch.set(_loanDocRef(currentUid, plan.entry), plan.entry.toMap());

    if (walletId != null &&
        walletId.isNotEmpty &&
        plan.walletTransaction != null) {
      final userDoc = _db.collection('users').doc(currentUid);
      batch.update(userDoc.collection('wallets').doc(walletId), {
        'balancePaisa': FieldValue.increment(plan.walletDeltaPaisa),
        'updatedAt': Timestamp.fromDate(now),
      });
      batch.set(
        userDoc.collection('transactions').doc(plan.walletTransaction!.id),
        plan.walletTransaction!.toMap(),
      );
    }

    await batch.commit();
    return plan.entry;
  }

  @override
  Future<void> resolveCounterpartyImpact({
    required String currentUid,
    required LoanEntry entry,
    required CounterpartyResolution resolution,
    String? targetWalletId,
    String? expenseCategoryId,
  }) async {
    final now = DateTime.now();
    final plan = buildCounterpartyResolutionPlan(
      txId: 'tx_${_uuid.v4()}',
      currentUid: currentUid,
      entry: entry,
      resolution: resolution,
      now: now,
      targetWalletId: targetWalletId,
      expenseCategoryId: expenseCategoryId,
    );

    final batch = _db.batch();
    batch.update(_loanDocRef(currentUid, entry), {
      'counterpartyResolution': resolution.wireValue,
      'updatedAt': Timestamp.fromDate(now),
    });

    final userDoc = _db.collection('users').doc(currentUid);
    if (plan.targetWalletId != null && plan.walletDeltaPaisa != 0) {
      batch.update(userDoc.collection('wallets').doc(plan.targetWalletId), {
        'balancePaisa': FieldValue.increment(plan.walletDeltaPaisa),
        'updatedAt': Timestamp.fromDate(now),
      });
    }
    if (plan.walletTransaction != null) {
      batch.set(
        userDoc.collection('transactions').doc(plan.walletTransaction!.id),
        plan.walletTransaction!.toMap(),
      );
    }

    await batch.commit();
  }

  @override
  Future<void> flagDispute({
    required String currentUid,
    required LoanEntry entry,
    required String reason,
  }) async {
    await _loanDocRef(currentUid, entry).update({
      'isDisputed': true,
      'disputeReason': reason.trim(),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> softDeleteEntry({
    required String currentUid,
    required LoanEntry entry,
  }) async {
    if (entry.isDeleted) return;
    final now = DateTime.now();
    final userDoc = _db.collection('users').doc(currentUid);
    final linkedTxSnap = await userDoc
        .collection('transactions')
        .where('linkedLoanEntryId', isEqualTo: entry.id)
        .get();

    final batch = _db.batch();
    batch.update(_loanDocRef(currentUid, entry), {
      'isDeleted': true,
      'updatedAt': Timestamp.fromDate(now),
    });

    for (final doc in linkedTxSnap.docs) {
      final tx = WalletTransaction.fromMap({...doc.data(), 'id': doc.id});
      final delta = walletReversalDeltaForTransaction(tx);
      if (delta != 0 && tx.walletId.isNotEmpty) {
        batch.update(userDoc.collection('wallets').doc(tx.walletId), {
          'balancePaisa': FieldValue.increment(delta),
          'updatedAt': Timestamp.fromDate(now),
        });
      }
      batch.delete(doc.reference);
    }

    await batch.commit();
  }
}
