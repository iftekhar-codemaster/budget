import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/default_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../data/providers/repository_providers.dart';

/// Monthly Hostel Budget, Daily Safe-to-Spend & Category Sub-Limits.
/// (Owned for full expansion by Agent Task `TASK_05`).
class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(budgetStatusProvider);

    if (status == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Monthly Budget')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Budget & Spending'),
        actions: [
          IconButton(
            tooltip: 'Edit Monthly Cap',
            onPressed: () => _showEditBudgetCap(context, ref, status.plan.totalLimitPaisa),
            icon: const Icon(Icons.edit_calendar_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Safe to Spend Per Day (${status.remainingDaysInCycle} days left)',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${Money.format(status.safeToSpendTodayPaisa)} / day',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: status.isOverBudget
                              ? AppColors.deboCoral
                              : AppColors.paboGreen,
                        ),
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: status.progressRatio.clamp(0.0, 1.0),
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                    color: status.isOverBudget
                        ? AppColors.deboCoral
                        : AppColors.accentTeal,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Spent: ${Money.format(status.spentThisCyclePaisa)}'),
                      Text('Target: ${Money.format(status.plan.totalLimitPaisa)}'),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Note: Loans (Pabo/Debo) never inflate your personal spending!',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Where You Used Money (By Category)',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final cat in DefaultCategories.all)
            Builder(
              builder: (context) {
                final spent = status.categorySpentPaisa[cat.id] ?? 0;
                final subLimit = status.plan.categoryLimitsPaisa[cat.id];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cat.color.withAlpha(32),
                        child: Icon(cat.icon, color: cat.color),
                      ),
                      title: Text(
                        cat.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: subLimit != null
                          ? Text('Sub-limit: ${Money.format(subLimit)}')
                          : const Text('No sub-limit set'),
                      trailing: Text(
                        Money.format(spent),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: (subLimit != null && spent > subLimit)
                              ? AppColors.deboCoral
                              : null,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  void _showEditBudgetCap(
    BuildContext context,
    WidgetRef ref,
    int currentLimitPaisa,
  ) {
    final ctrl = TextEditingController(
      text: (currentLimitPaisa ~/ Money.paisaPerTaka).toString(),
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Monthly Budget Target'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Monthly Cap (৳ Tk)',
            prefixText: '৳ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final parsed = Money.tryParseInputToPaisa(ctrl.text);
              final plan = switch (ref.read(activeBudgetStreamProvider)) {
                AsyncData(:final value) => value,
                _ => null,
              };
              if (parsed != null && parsed > 0 && plan != null) {
                await ref.read(budgetRepositoryProvider).saveBudgetPlan(
                      uid: ref.read(activeUidProvider),
                      plan: plan.copyWith(totalLimitPaisa: parsed),
                    );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
