import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/default_categories.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/wallet.dart';
import '../../domain/models/wallet_transaction.dart';
import '../../domain/repositories/wallet_repository.dart';

/// Pure batch calculation result for wallet-to-wallet transfers & Cash-Out fees.
class WalletTransferPlan {
  const WalletTransferPlan({
    required this.fromDeltaPaisa,
    required this.toDeltaPaisa,
    required this.transferTx,
    this.feeTx,
  });

  final int fromDeltaPaisa;
  final int toDeltaPaisa;
  final WalletTransaction transferTx;
  final WalletTransaction? feeTx;
}

/// Live Firestore implementation of [WalletRepository].
///
/// Uses atomic [WriteBatch] commits with [FieldValue.increment] so offline
/// hostel expenses, allowances, and Cash-Out fees stay consistent.
class FirestoreWalletRepository implements WalletRepository {
  FirestoreWalletRepository({
    FirebaseFirestore? firestore,
    Uuid? uuid,
  })  : _firestoreOverride = firestore,
        _uuidOverride = uuid;

  final FirebaseFirestore? _firestoreOverride;
  final Uuid? _uuidOverride;

  static final Expando<bool> _persistenceConfigured =
      Expando<bool>('walletPersistence');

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

  /// Pure builder for personal expense transactions (`countsTowardBudget: true`).
  static WalletTransaction buildExpenseTransaction({
    required String txId,
    required String walletId,
    required int amountPaisa,
    required String categoryId,
    required DateTime occurredAt,
    required DateTime createdAt,
    String note = '',
  }) {
    if (amountPaisa <= 0) {
      throw ArgumentError('Expense amount must be positive.');
    }
    return WalletTransaction(
      id: txId,
      type: TransactionType.expense,
      amountPaisa: amountPaisa,
      walletId: walletId,
      categoryId: categoryId,
      note: note,
      countsTowardBudget: true,
      occurredAt: occurredAt,
      createdAt: createdAt,
    );
  }

  /// Pure builder for income/allowance transactions (`countsTowardBudget: false`).
  static WalletTransaction buildIncomeTransaction({
    required String txId,
    required String walletId,
    required int amountPaisa,
    required DateTime occurredAt,
    required DateTime createdAt,
    String note = '',
  }) {
    if (amountPaisa <= 0) {
      throw ArgumentError('Income amount must be positive.');
    }
    return WalletTransaction(
      id: txId,
      type: TransactionType.income,
      amountPaisa: amountPaisa,
      walletId: walletId,
      note: note,
      countsTowardBudget: false,
      occurredAt: occurredAt,
      createdAt: createdAt,
    );
  }

  /// Pure builder for wallet transfer + optional Cash-Out fee split.
  static WalletTransferPlan buildTransferPlan({
    required String transferTxId,
    required String feeTxId,
    required String fromWalletId,
    required String toWalletId,
    required int transferAmountPaisa,
    required int feePaisa,
    required DateTime occurredAt,
    required DateTime createdAt,
    String note = '',
  }) {
    if (fromWalletId == toWalletId) {
      throw ArgumentError('Source and destination wallets must differ.');
    }
    if (transferAmountPaisa <= 0 || feePaisa < 0) {
      throw ArgumentError('Invalid transfer or fee amount.');
    }

    final transferTx = WalletTransaction(
      id: transferTxId,
      type: TransactionType.transfer,
      amountPaisa: transferAmountPaisa,
      walletId: fromWalletId,
      toWalletId: toWalletId,
      note: note.isEmpty ? 'Wallet transfer / Cash-Out' : note,
      countsTowardBudget: false,
      occurredAt: occurredAt,
      createdAt: createdAt,
    );

    final feeTx = feePaisa > 0
        ? WalletTransaction(
            id: feeTxId,
            type: TransactionType.transferFee,
            amountPaisa: feePaisa,
            walletId: fromWalletId,
            categoryId: DefaultCategories.feesCategoryId,
            note: note.isEmpty ? 'Cash-Out fee' : '$note (fee)',
            countsTowardBudget: true,
            occurredAt: occurredAt,
            createdAt: createdAt,
          )
        : null;

    return WalletTransferPlan(
      fromDeltaPaisa: -(transferAmountPaisa + feePaisa),
      toDeltaPaisa: transferAmountPaisa,
      transferTx: transferTx,
      feeTx: feeTx,
    );
  }

  @override
  Stream<List<Wallet>> watchWallets(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('wallets')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => Wallet.fromMap({...doc.data(), 'id': doc.id}))
              .toList(),
        );
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('transactions')
        .orderBy('occurredAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) =>
                    WalletTransaction.fromMap({...doc.data(), 'id': doc.id}),
              )
              .toList(),
        );
  }

  @override
  Future<void> saveInitialWallets({
    required String uid,
    required List<Wallet> wallets,
  }) async {
    if (wallets.isEmpty) return;
    final now = DateTime.now();
    final batch = _db.batch();
    final col = _db.collection('users').doc(uid).collection('wallets');
    for (final wallet in wallets) {
      batch.set(
        col.doc(wallet.id),
        wallet.copyWith(updatedAt: now).toMap(),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  @override
  Future<Wallet> createCustomWallet({
    required String uid,
    required String name,
    String? accountNumber,
    int initialBalancePaisa = 0,
    int? customColorValue,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Wallet name cannot be empty.');
    }

    final trimmedAccount = accountNumber?.trim();
    final wallet = Wallet(
      id: 'wallet_${_uuid.v4().substring(0, 8)}',
      name: trimmedName,
      type: WalletType.custom,
      balancePaisa: initialBalancePaisa,
      accountNumber:
          trimmedAccount != null && trimmedAccount.isNotEmpty
              ? trimmedAccount
              : null,
      customColorValue: customColorValue,
      updatedAt: DateTime.now(),
    );

    await _db
        .collection('users')
        .doc(uid)
        .collection('wallets')
        .doc(wallet.id)
        .set(wallet.toMap());

    return wallet;
  }

  @override
  Future<void> logExpense({
    required String uid,
    required String walletId,
    required int amountPaisa,
    required String categoryId,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = DateTime.now();
    final tx = buildExpenseTransaction(
      txId: 'tx_${_uuid.v4()}',
      walletId: walletId,
      amountPaisa: amountPaisa,
      categoryId: categoryId,
      occurredAt: occurredAt ?? now,
      createdAt: now,
      note: note,
    );

    final userDoc = _db.collection('users').doc(uid);
    final batch = _db.batch();
    batch.update(userDoc.collection('wallets').doc(walletId), {
      'balancePaisa': FieldValue.increment(-amountPaisa),
      'updatedAt': Timestamp.fromDate(now),
    });
    batch.set(userDoc.collection('transactions').doc(tx.id), tx.toMap());
    await batch.commit();
  }

  @override
  Future<void> logIncome({
    required String uid,
    required String walletId,
    required int amountPaisa,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = DateTime.now();
    final tx = buildIncomeTransaction(
      txId: 'tx_${_uuid.v4()}',
      walletId: walletId,
      amountPaisa: amountPaisa,
      occurredAt: occurredAt ?? now,
      createdAt: now,
      note: note,
    );

    final userDoc = _db.collection('users').doc(uid);
    final batch = _db.batch();
    batch.update(userDoc.collection('wallets').doc(walletId), {
      'balancePaisa': FieldValue.increment(amountPaisa),
      'updatedAt': Timestamp.fromDate(now),
    });
    batch.set(userDoc.collection('transactions').doc(tx.id), tx.toMap());
    await batch.commit();
  }

  @override
  Future<void> transferBetweenWallets({
    required String uid,
    required String fromWalletId,
    required String toWalletId,
    required int transferAmountPaisa,
    int feePaisa = 0,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = DateTime.now();
    final plan = buildTransferPlan(
      transferTxId: 'tx_${_uuid.v4()}',
      feeTxId: 'tx_${_uuid.v4()}',
      fromWalletId: fromWalletId,
      toWalletId: toWalletId,
      transferAmountPaisa: transferAmountPaisa,
      feePaisa: feePaisa,
      occurredAt: occurredAt ?? now,
      createdAt: now,
      note: note,
    );

    final userDoc = _db.collection('users').doc(uid);
    final batch = _db.batch();
    batch.update(userDoc.collection('wallets').doc(fromWalletId), {
      'balancePaisa': FieldValue.increment(plan.fromDeltaPaisa),
      'updatedAt': Timestamp.fromDate(now),
    });
    batch.update(userDoc.collection('wallets').doc(toWalletId), {
      'balancePaisa': FieldValue.increment(plan.toDeltaPaisa),
      'updatedAt': Timestamp.fromDate(now),
    });
    batch.set(
      userDoc.collection('transactions').doc(plan.transferTx.id),
      plan.transferTx.toMap(),
    );
    if (plan.feeTx != null) {
      batch.set(
        userDoc.collection('transactions').doc(plan.feeTx!.id),
        plan.feeTx!.toMap(),
      );
    }
    await batch.commit();
  }
}
