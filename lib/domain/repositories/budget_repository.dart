import '../models/budget_plan.dart';

abstract class BudgetRepository {
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  });

  Future<void> saveBudgetPlan({
    required String uid,
    required BudgetPlan plan,
  });
}
