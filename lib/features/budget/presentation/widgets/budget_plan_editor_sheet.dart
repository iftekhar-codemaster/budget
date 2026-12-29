import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/default_categories.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/providers/repository_providers.dart';
import '../../../../domain/models/app_user.dart';
import '../../../../domain/models/budget_plan.dart';
import '../../../../domain/services/ledger_calculator.dart';

/// Modal bottom sheet for editing the monthly budget cap, cycle start day (`1..28`),
/// and optional per-category spending sub-limits across [DefaultCategories.all].
class BudgetPlanEditorSheet extends ConsumerStatefulWidget {
  const BudgetPlanEditorSheet({
    super.key,
    required this.initialPlan,
    required this.initialCycleStartDay,
  });

  final BudgetPlan initialPlan;
  final int initialCycleStartDay;

  static Future<void> show(
    BuildContext context, {
    required BudgetPlan plan,
    required int cycleStartDay,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (ctx) => BudgetPlanEditorSheet(
        initialPlan: plan,
        initialCycleStartDay: cycleStartDay,
      ),
    );
  }

  @override
  ConsumerState<BudgetPlanEditorSheet> createState() =>
      _BudgetPlanEditorSheetState();
}

class _BudgetPlanEditorSheetState extends ConsumerState<BudgetPlanEditorSheet> {
  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late final TextEditingController _totalLimitCtrl;
  late final Map<String, TextEditingController> _categoryCtrls;
  final Map<String, String> _categoryErrors = <String, String>{};
  late int _cycleStartDay;
  String? _totalLimitError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _cycleStartDay = widget.initialCycleStartDay.clamp(1, 28);
    _totalLimitCtrl = TextEditingController(
      text: _formatPaisaForInput(widget.initialPlan.totalLimitPaisa),
    );
    _categoryCtrls = <String, TextEditingController>{
      for (final cat in DefaultCategories.all)
        cat.id: TextEditingController(
          text: widget.initialPlan.categoryLimitsPaisa[cat.id] != null
              ? _formatPaisaForInput(
                  widget.initialPlan.categoryLimitsPaisa[cat.id]!,
                )
              : '',
        ),
    };
  }

  static String _formatPaisaForInput(int paisa) {
    if (paisa <= 0) return '';
    if (paisa % Money.paisaPerTaka == 0) {
      return (paisa ~/ Money.paisaPerTaka).toString();
    }
    return Money.toDecimalTaka(paisa).toStringAsFixed(2);
  }

  static String _formatShortDate(DateTime dt) {
    return '${_monthNames[dt.month - 1]} ${dt.day}';
  }

  @override
  void dispose() {
    _totalLimitCtrl.dispose();
    for (final ctrl in _categoryCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final accentColor = AppColors.accentFor(brightness);
    final hairline = AppColors.hairlineFor(brightness);
    final previewWindow = LedgerCalculator.activeCycleWindow(
      referenceDate: DateTime.now(),
      cycleStartDay: _cycleStartDay,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accentColor.withAlpha(24),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Edit Budget & Cycle',
                        style: AppTheme.textStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                          letterSpacing: -0.35,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: hairline),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerFor(brightness),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: hairline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey('budget_total_limit_field'),
                            controller: _totalLimitCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: AppTheme.textStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                              fontFeatures: AppColors.tabularFigures,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Monthly Cap (৳ Tk)',
                              prefixText: '৳ ',
                              fillColor: isDark
                                  ? AppColors.darkCard
                                  : AppColors.lightSurface,
                              errorText: _totalLimitError,
                            ),
                            onChanged: (_) {
                              if (_totalLimitError != null) {
                                setState(() => _totalLimitError = null);
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            key: ValueKey('cycle_start_day_$_cycleStartDay'),
                            initialValue: _cycleStartDay,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Budget Cycle Reset Day (1–28)',
                              fillColor: isDark
                                  ? AppColors.darkCard
                                  : AppColors.lightSurface,
                              helperText:
                                  'Active cycle: ${_formatShortDate(previewWindow.startDate)} – ${_formatShortDate(previewWindow.endDate)}',
                            ),
                            items: [
                              for (var day = 1; day <= 28; day++)
                                DropdownMenuItem<int>(
                                  value: day,
                                  child: Text(
                                    day == 1
                                        ? 'Day 1 (1st of month)'
                                        : 'Day $day of month',
                                  ),
                                ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _cycleStartDay = val);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Category Sub-Limits (Optional)',
                      style: AppTheme.textStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Set soft caps for categories like Tea & Snacks or Meal & Dining. Leave blank to clear.',
                      style: AppTheme.textStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final cat in DefaultCategories.all)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: cat.color.withAlpha(isDark ? 38 : 26),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  cat.icon,
                                  size: 18,
                                  color: cat.color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                key: ValueKey('cat_limit_${cat.id}'),
                                controller: _categoryCtrls[cat.id],
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                style: AppTheme.textStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface,
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                                decoration: InputDecoration(
                                  labelText: cat.label,
                                  prefixText: '৳ ',
                                  hintText: 'No sub-limit',
                                  errorText: _categoryErrors[cat.id],
                                  suffixIcon:
                                      _categoryCtrls[cat.id]!.text.isNotEmpty
                                          ? IconButton(
                                              key: ValueKey(
                                                'clear_cat_limit_${cat.id}',
                                              ),
                                              tooltip:
                                                  'Clear ${cat.label} limit',
                                              onPressed: () {
                                                _categoryCtrls[cat.id]!.clear();
                                                setState(() {
                                                  _categoryErrors
                                                      .remove(cat.id);
                                                });
                                              },
                                              icon: const Icon(
                                                Icons.clear_rounded,
                                              ),
                                            )
                                          : null,
                                ),
                                onChanged: (_) {
                                  setState(() {
                                    _categoryErrors.remove(cat.id);
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed:
                            _isSaving ? null : () => Navigator.of(ctx).pop(),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Cancel'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: FilledButton(
                        key: const ValueKey('save_budget_plan_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? AppColors.indigoStart
                              : AppColors.obsidian,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: _isSaving ? null : _save,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_isSaving)
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              else
                                const Icon(Icons.check_rounded, size: 18),
                              const SizedBox(width: 8),
                              const Text('Save Budget Plan'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _save() async {
    final parsedTotal = Money.tryParseInputToPaisa(_totalLimitCtrl.text);
    if (parsedTotal == null || parsedTotal <= 0) {
      setState(() {
        _totalLimitError = 'Enter a valid monthly cap greater than ৳0';
      });
      return;
    }

    final nextCategoryLimits = <String, int>{};
    final nextCategoryErrors = <String, String>{};

    for (final cat in DefaultCategories.all) {
      final raw = _categoryCtrls[cat.id]!.text.trim();
      if (raw.isEmpty) continue;
      final parsed = Money.tryParseInputToPaisa(raw);
      if (parsed == null || parsed <= 0) {
        nextCategoryErrors[cat.id] = 'Enter a valid amount > ৳0 or clear';
      } else {
        nextCategoryLimits[cat.id] = parsed;
      }
    }

    if (nextCategoryErrors.isNotEmpty) {
      setState(() {
        _categoryErrors
          ..clear()
          ..addAll(nextCategoryErrors);
      });
      return;
    }

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final uid = ref.read(activeUidProvider);
      final authRepo = ref.read(authRepositoryProvider);
      final AppUser? currentUser = authRepo.currentUserSync ??
          switch (ref.read(currentUserProvider)) {
            AsyncData(:final value) => value,
            _ => null,
          };

      if (currentUser != null &&
          currentUser.budgetCycleStartDay != _cycleStartDay) {
        await authRepo.updateProfile(
          currentUser.copyWith(budgetCycleStartDay: _cycleStartDay),
        );
      }

      final window = LedgerCalculator.activeCycleWindow(
        referenceDate: DateTime.now(),
        cycleStartDay: _cycleStartDay,
      );

      final updatedPlan = BudgetPlan(
        cycleKey: window.cycleKey,
        totalLimitPaisa: parsedTotal,
        startDate: window.startDate,
        endDate: window.endDate,
        categoryLimitsPaisa: nextCategoryLimits,
      );

      await ref.read(budgetRepositoryProvider).saveBudgetPlan(
            uid: uid,
            plan: updatedPlan,
          );

      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message:
              'Budget cap updated to ${Money.format(parsedTotal)} · Resets Day $_cycleStartDay',
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        final msg = switch (e) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') &&
                  !message.toLowerCase().contains('postgres') =>
            message.trim(),
          _ => 'Could not save budget plan. Please try again.',
        };
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}
