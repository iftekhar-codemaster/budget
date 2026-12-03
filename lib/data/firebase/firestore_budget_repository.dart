import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/budget_plan.dart';
import '../../domain/repositories/budget_repository.dart';
import '../../domain/services/ledger_calculator.dart';

/// Live Firestore implementation of [BudgetRepository].
class FirestoreBudgetRepository implements BudgetRepository {
  FirestoreBudgetRepository({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  final FirebaseFirestore? _firestoreOverride;

  static final Expando<bool> _persistenceConfigured =
      Expando<bool>('budgetPersistence');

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

  /// Maps a `/users/{uid}/budgets/{cycleKey}` snapshot to [BudgetPlan], yielding
  /// a zero-cap default [BudgetPlan] when the document does not yet exist.
  static BudgetPlan mapBudgetSnapshot({
    required Map<String, dynamic>? data,
    required bool exists,
    required ({String cycleKey, DateTime startDate, DateTime endDate}) window,
  }) {
    if (!exists || data == null) {
      return BudgetPlan(
        cycleKey: window.cycleKey,
        totalLimitPaisa: 0,
        startDate: window.startDate,
        endDate: window.endDate,
      );
    }

    final rawKey = data['cycleKey'] as String?;
    return BudgetPlan.fromMap({
      ...data,
      'cycleKey':
          rawKey != null && rawKey.isNotEmpty ? rawKey : window.cycleKey,
    });
  }

  @override
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  }) {
    final window = LedgerCalculator.activeCycleWindow(
      referenceDate: DateTime.now(),
      cycleStartDay: cycleStartDay,
    );

    return _db
        .collection('users')
        .doc(uid)
        .collection('budgets')
        .doc(window.cycleKey)
        .snapshots()
        .map(
          (snap) => mapBudgetSnapshot(
            data: snap.data(),
            exists: snap.exists,
            window: window,
          ),
        );
  }

  @override
  Future<void> saveBudgetPlan({
    required String uid,
    required BudgetPlan plan,
  }) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('budgets')
        .doc(plan.cycleKey)
        .set(plan.toMap(), SetOptions(merge: true));
  }
}
