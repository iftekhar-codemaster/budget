import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/notifications/reminder_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/enums/ledger_enums.dart';
import '../../../domain/models/app_user.dart';
import '../../../domain/models/budget_plan.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/services/ledger_calculator.dart';

/// 4-step First-Time Setup Wizard (`/setup`) and Re-run flow (`/setup?rerun=true`):
///   Step 1: Profile & Hostel Connect Code
///   Step 2: Wallets & Opening Balances (`Hand Cash`, `bKash`, `Nagad`, optional Custom)
///   Step 3: Monthly Budget Cap, Cycle Reset Day & Nightly Reminder
///   Step 4: Summary & Atomic Save -> `/dashboard`
class SetupWizardScreen extends ConsumerStatefulWidget {
  const SetupWizardScreen({
    super.key,
    this.isRerun = false,
  });

  final bool isRerun;

  @override
  ConsumerState<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends ConsumerState<SetupWizardScreen> {
  static const int _totalSteps = 4;

  final _step1FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();
  final _step3FormKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bkashCtrl = TextEditingController();
  final _nagadCtrl = TextEditingController();

  final _cashBalCtrl = TextEditingController();
  final _bkashBalCtrl = TextEditingController();
  final _nagadBalCtrl = TextEditingController();

  final _customWalletNameCtrl = TextEditingController();
  final _customWalletBalCtrl = TextEditingController();

  final _budgetLimitCtrl = TextEditingController();

  int _previousStep = 0;
  int _currentStep = 0;
  String _defaultWalletId = 'wallet_cash';
  bool _includeCustomWallet = false;
  int _cycleStartDay = 1;
  bool _nightlyReminderEnabled = true;
  int _reminderHour = 22;
  int _reminderMinute = 30;
  bool _initializedFromState = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bkashCtrl.dispose();
    _nagadCtrl.dispose();
    _cashBalCtrl.dispose();
    _bkashBalCtrl.dispose();
    _nagadBalCtrl.dispose();
    _customWalletNameCtrl.dispose();
    _customWalletBalCtrl.dispose();
    _budgetLimitCtrl.dispose();
    super.dispose();
  }

  void _initializeFromProviders({
    required AppUser? user,
    required List<Wallet> wallets,
    required BudgetPlan? budgetPlan,
  }) {
    if (_initializedFromState) return;
    _initializedFromState = true;

    final effectiveUser = user ?? HostelSeedData.demoUser;
    _nameCtrl.text = effectiveUser.displayName;
    _phoneCtrl.text = effectiveUser.phoneNormalized ?? '';
    _bkashCtrl.text = effectiveUser.bkashNumber ?? '';
    _nagadCtrl.text = effectiveUser.nagadNumber ?? '';
    _defaultWalletId = effectiveUser.defaultWalletId;
    _cycleStartDay = effectiveUser.budgetCycleStartDay.clamp(1, 28);
    _nightlyReminderEnabled = effectiveUser.nightlyReminderEnabled;
    _reminderHour = effectiveUser.nightlyReminderHour;
    _reminderMinute = effectiveUser.nightlyReminderMinute;

    String formatInitialPaisa(int paisa) {
      if (paisa <= 0) return '0';
      if (paisa % 100 == 0) return (paisa ~/ 100).toString();
      return (paisa / 100).toStringAsFixed(2);
    }

    int findWalletBalance(String walletId) {
      for (final w in wallets) {
        if (w.id == walletId) return w.balancePaisa;
      }
      return 0;
    }

    if (widget.isRerun) {
      _cashBalCtrl.text = formatInitialPaisa(findWalletBalance('wallet_cash'));
      _bkashBalCtrl.text = formatInitialPaisa(findWalletBalance('wallet_bkash'));
      _nagadBalCtrl.text = formatInitialPaisa(findWalletBalance('wallet_nagad'));
    } else {
      _cashBalCtrl.text = '0';
      _bkashBalCtrl.text = '0';
      _nagadBalCtrl.text = '0';
    }

    final initialCapPaisa = budgetPlan?.totalLimitPaisa ?? 600000;
    _budgetLimitCtrl.text = formatInitialPaisa(
      initialCapPaisa > 0 ? initialCapPaisa : 600000,
    );
  }

  int? _parseNonNegativePaisa(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    final parsed = Money.tryParseInputToPaisa(trimmed);
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  int? _parsePositivePaisa(String raw) {
    final parsed = Money.tryParseInputToPaisa(raw.trim());
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  void _handleBack() {
    if (_isSaving) return;
    if (_currentStep > 0) {
      setState(() {
        _errorMessage = null;
        _previousStep = _currentStep;
        _currentStep -= 1;
      });
      return;
    }
    if (widget.isRerun) {
      context.go('/profile');
    }
  }

  void _handleContinue() {
    setState(() => _errorMessage = null);

    if (_currentStep == 0) {
      if (!(_step1FormKey.currentState?.validate() ?? false)) return;
      setState(() {
        _previousStep = _currentStep;
        _currentStep = 1;
      });
      return;
    }

    if (_currentStep == 1) {
      if (!(_step2FormKey.currentState?.validate() ?? false)) return;
      setState(() {
        _previousStep = _currentStep;
        _currentStep = 2;
      });
      return;
    }

    if (_currentStep == 2) {
      if (!(_step3FormKey.currentState?.validate() ?? false)) return;
      setState(() {
        _previousStep = _currentStep;
        _currentStep = 3;
      });
      return;
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _reminderHour = picked.hour;
      _reminderMinute = picked.minute;
    });
  }

  Future<void> _completeSetup({
    required AppUser baseUser,
    required List<Wallet> existingWallets,
    required BudgetPlan? existingBudget,
  }) async {
    if (_isSaving) return;

    final cashPaisa = _parseNonNegativePaisa(_cashBalCtrl.text);
    final bkashPaisa = _parseNonNegativePaisa(_bkashBalCtrl.text);
    final nagadPaisa = _parseNonNegativePaisa(_nagadBalCtrl.text);
    final budgetPaisa = _parsePositivePaisa(_budgetLimitCtrl.text);

    if (cashPaisa == null || bkashPaisa == null || nagadPaisa == null) {
      setState(() {
        _previousStep = _currentStep;
        _currentStep = 1;
        _errorMessage = 'Please enter valid non-negative wallet balances.';
      });
      return;
    }
    if (budgetPaisa == null) {
      setState(() {
        _previousStep = _currentStep;
        _currentStep = 2;
        _errorMessage = 'Please enter a monthly budget greater than ৳0.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final now = DateTime.now();
      final existingById = <String, Wallet>{
        for (final w in existingWallets) w.id: w,
      };

      final customName = _customWalletNameCtrl.text.trim();
      final customPaisa = _parseNonNegativePaisa(_customWalletBalCtrl.text) ?? 0;
      const customWalletId = 'wallet_custom_setup';
      final hasCustom = _includeCustomWallet && customName.isNotEmpty;

      final effectiveDefaultId =
          (!hasCustom && _defaultWalletId == customWalletId)
              ? 'wallet_cash'
              : _defaultWalletId;

      final wallets = <Wallet>[
        (existingById['wallet_cash'] ??
                Wallet(
                  id: 'wallet_cash',
                  name: 'Hand Cash',
                  type: WalletType.handCash,
                  balancePaisa: cashPaisa,
                  createdAt: now,
                  updatedAt: now,
                ))
            .copyWith(
              balancePaisa: cashPaisa,
              isDefault: effectiveDefaultId == 'wallet_cash',
              createdAt: now,
              updatedAt: now,
            ),
        (existingById['wallet_bkash'] ??
                Wallet(
                  id: 'wallet_bkash',
                  name: 'bKash',
                  type: WalletType.bkash,
                  balancePaisa: bkashPaisa,
                  createdAt: now,
                  updatedAt: now,
                ))
            .copyWith(
              balancePaisa: bkashPaisa,
              accountNumber: IdGenerator.normalizeBdPhone(_bkashCtrl.text),
              isDefault: effectiveDefaultId == 'wallet_bkash',
              createdAt: now,
              updatedAt: now,
            ),
        (existingById['wallet_nagad'] ??
                Wallet(
                  id: 'wallet_nagad',
                  name: 'Nagad',
                  type: WalletType.nagad,
                  balancePaisa: nagadPaisa,
                  createdAt: now,
                  updatedAt: now,
                ))
            .copyWith(
              balancePaisa: nagadPaisa,
              accountNumber: IdGenerator.normalizeBdPhone(_nagadCtrl.text),
              isDefault: effectiveDefaultId == 'wallet_nagad',
              createdAt: now,
              updatedAt: now,
            ),
        if (hasCustom)
          Wallet(
            id: customWalletId,
            name: customName,
            type: WalletType.custom,
            balancePaisa: customPaisa,
            isDefault: effectiveDefaultId == customWalletId,
            createdAt: now,
            updatedAt: now,
          ),
      ];

      final window = LedgerCalculator.activeCycleWindow(
        referenceDate: now,
        cycleStartDay: _cycleStartDay,
      );
      final budgetPlan = BudgetPlan(
        cycleKey: window.cycleKey,
        totalLimitPaisa: budgetPaisa,
        startDate: window.startDate,
        endDate: window.endDate,
        categoryLimitsPaisa:
            existingBudget?.categoryLimitsPaisa ?? const <String, int>{},
      );

      final normalizedPhone = IdGenerator.normalizeBdPhone(_phoneCtrl.text);
      final normalizedBkash = IdGenerator.normalizeBdPhone(_bkashCtrl.text);
      final normalizedNagad = IdGenerator.normalizeBdPhone(_nagadCtrl.text);

      final updatedUser = AppUser(
        uid: baseUser.uid,
        displayName: _nameCtrl.text.trim().isEmpty
            ? baseUser.displayName
            : _nameCtrl.text.trim(),
        shortCode: baseUser.shortCode,
        email: baseUser.email,
        phoneNormalized: normalizedPhone,
        bkashNumber: normalizedBkash,
        nagadNumber: normalizedNagad,
        photoUrl: baseUser.photoUrl,
        defaultWalletId: effectiveDefaultId,
        budgetCycleStartDay: _cycleStartDay,
        nightlyReminderEnabled: _nightlyReminderEnabled,
        nightlyReminderHour: _reminderHour,
        nightlyReminderMinute: _reminderMinute,
        onboardingCompleted: true,
      );

      await ref.read(completeSetupWizardProvider)(
        updatedUser: updatedUser,
        wallets: wallets,
        budgetPlan: budgetPlan,
      );

      try {
        await ref.read(reminderServiceProvider).syncWithUser(updatedUser);
      } catch (_) {
        // Notification plugin may be unavailable in headless tests.
      }

      if (!mounted) return;
      AppToast.show(
        context,
        message: widget.isRerun
            ? 'Setup preferences updated'
            : 'Welcome to HisabMate! You are all set.',
      );
      context.go('/dashboard');
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = switch (err) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') &&
                  !message.toLowerCase().contains('postgres') =>
            message.trim(),
          _ => 'Could not finish setup. Please try again.',
        };
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final budgetPlan = switch (ref.watch(activeBudgetStreamProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };

    _initializeFromProviders(
      user: user,
      wallets: wallets,
      budgetPlan: budgetPlan,
    );

    final effectiveUser = user ?? HostelSeedData.demoUser;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 360;

    return PopScope(
      canPop: widget.isRerun && _currentStep == 0 && !_isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          leading: (_currentStep > 0 || widget.isRerun)
              ? IconButton(
                  tooltip: 'Back',
                  onPressed: _isSaving ? null : _handleBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: Text(
            widget.isRerun ? 'Update Setup' : 'Quick Hostel Setup',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.indigoStart.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: SingleChildFade(
                    duration: AppMotion.snappy,
                    child: Text(
                      'Step ${_currentStep + 1} of $_totalSteps',
                      key: ValueKey<int>(_currentStep),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.indigoStart,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      isCompact ? 12 : 20,
                      6,
                      isCompact ? 12 : 20,
                      10,
                    ),
                    child: _StepProgressHeader(
                      currentStep: _currentStep,
                      isCompact: isCompact,
                      isDark: isDark,
                    ),
                  ),
                  SmoothSizeSwitcher(
                    child: _errorMessage == null
                        ? const SizedBox.shrink(
                            key: ValueKey<String>('wizard_no_error'),
                          )
                        : Padding(
                            key: ValueKey<String>(
                              'wizard_error_${_errorMessage!}',
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: isCompact ? 12 : 20,
                              vertical: 4,
                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.coralNegative
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.coralNegative
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: AppColors.coralNegative,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 12 : 20,
                        8,
                        isCompact ? 12 : 20,
                        28,
                      ),
                      child: DirectionalStepSwitcher(
                        isForward: _currentStep > _previousStep,
                        child: KeyedSubtree(
                          key: ValueKey<int>(_currentStep),
                          child: switch (_currentStep) {
                            0 => _buildStep1Profile(
                                effectiveUser,
                                theme,
                                isDark,
                              ),
                            1 => _buildStep2Wallets(theme, isDark),
                            2 => _buildStep3Budget(context, theme, isDark),
                            _ => _buildStep4Summary(
                                effectiveUser,
                                theme,
                                isDark,
                              ),
                          },
                        ),
                      ),
                    ),
                  ),
                  _buildBottomActionBar(
                    context: context,
                    baseUser: effectiveUser,
                    existingWallets: wallets,
                    existingBudget: budgetPlan,
                    isCompact: isCompact,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Profile(AppUser user, ThemeData theme, bool isDark) {
    return Form(
      key: _step1FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WizardStepHero(
            icon: Icons.badge_rounded,
            title: 'Your Hostel Profile',
            subtitle:
                'Set how roommates recognize you in 1-on-1 Khata and receipts.',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color:
                  AppColors.indigoStart.withValues(alpha: isDark ? 0.18 : 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.indigoStart.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.qr_code_2_rounded,
                  color: AppColors.indigoStart,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your Hostel Connect Code',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.indigoStart,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.shortCode,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Display Name',
              hintText: 'e.g., Iftekhar (Room 304)',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Display name cannot be empty';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'BD Phone Number (Optional)',
              hintText: '017XXXXXXXX',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _bkashCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Receipt bKash Number (Optional)',
              hintText: '017XXXXXXXX',
              prefixIcon: Icon(Icons.account_balance_wallet_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nagadCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Receipt Nagad Number (Optional)',
              hintText: '018XXXXXXXX',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2Wallets(ThemeData theme, bool isDark) {
    final customLabel = _customWalletNameCtrl.text.trim().isEmpty
        ? 'Custom Wallet'
        : _customWalletNameCtrl.text.trim();

    final todayLabel = DateFormat('d MMM yyyy').format(DateTime.now());
    final tipBg = AppColors.secondaryContainerFor(theme.brightness);
    final tipFg = AppColors.onSecondaryContainerFor(theme.brightness);

    return Form(
      key: _step2FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WizardStepHero(
            icon: Icons.account_balance_wallet_rounded,
            title: 'Wallets & Opening Balances',
            subtitle:
                'Enter the money in your Hand Cash, bKash, and Nagad as of today ($todayLabel) — ৳0 is okay.',
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tipBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 17, color: tipFg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tip: Set what you actually hold today ($todayLabel). Older loans logged with an earlier date won\'t deduct from today\'s balance.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tipFg,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _cashBalCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Hand Cash Balance (৳)',
              hintText: '0',
              prefixIcon: Icon(Icons.payments_rounded),
              prefixText: '৳ ',
            ),
            validator: (v) => _parseNonNegativePaisa(v ?? '') == null
                ? 'Enter ৳0 or a valid non-negative amount'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _bkashBalCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'bKash Balance (৳)',
              hintText: '0',
              prefixIcon: Icon(Icons.phone_android_rounded),
              prefixText: '৳ ',
            ),
            validator: (v) => _parseNonNegativePaisa(v ?? '') == null
                ? 'Enter ৳0 or a valid non-negative amount'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nagadBalCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Nagad Balance (৳)',
              hintText: '0',
              prefixIcon: Icon(Icons.smartphone_rounded),
              prefixText: '৳ ',
            ),
            validator: (v) => _parseNonNegativePaisa(v ?? '') == null
                ? 'Enter ৳0 or a valid non-negative amount'
                : null,
          ),
          const SizedBox(height: 18),
          Text(
            'Default Wallet for Quick Log',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Hand Cash'),
                selected: _defaultWalletId == 'wallet_cash',
                onSelected: (_) =>
                    setState(() => _defaultWalletId = 'wallet_cash'),
              ),
              ChoiceChip(
                label: const Text('bKash'),
                selected: _defaultWalletId == 'wallet_bkash',
                onSelected: (_) =>
                    setState(() => _defaultWalletId = 'wallet_bkash'),
              ),
              ChoiceChip(
                label: const Text('Nagad'),
                selected: _defaultWalletId == 'wallet_nagad',
                onSelected: (_) =>
                    setState(() => _defaultWalletId = 'wallet_nagad'),
              ),
              if (_includeCustomWallet)
                ChoiceChip(
                  label: Text(customLabel),
                  selected: _defaultWalletId == 'wallet_custom_setup',
                  onSelected: (_) =>
                      setState(() => _defaultWalletId = 'wallet_custom_setup'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _includeCustomWallet = !_includeCustomWallet;
                if (!_includeCustomWallet &&
                    _defaultWalletId == 'wallet_custom_setup') {
                  _defaultWalletId = 'wallet_cash';
                }
              });
            },
            icon: Icon(
              _includeCustomWallet
                  ? Icons.remove_circle_outline_rounded
                  : Icons.add_circle_outline_rounded,
            ),
            label: Text(
              _includeCustomWallet
                  ? 'Remove Optional Custom Wallet'
                  : 'Add Optional Custom Wallet (DBBL / Rocket)',
            ),
          ),
          if (_includeCustomWallet) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _customWalletNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Custom Wallet Name',
                hintText: 'e.g., Rocket, DBBL, Tuition Savings',
                prefixIcon: Icon(Icons.savings_outlined),
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (!_includeCustomWallet) return null;
                if (v == null || v.trim().isEmpty) {
                  return 'Enter a name for your custom wallet';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _customWalletBalCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Custom Wallet Balance (৳)',
                hintText: '0',
                prefixIcon: Icon(Icons.account_balance_outlined),
                prefixText: '৳ ',
              ),
              validator: (v) {
                if (!_includeCustomWallet) return null;
                return _parseNonNegativePaisa(v ?? '') == null
                    ? 'Enter ৳0 or a valid non-negative amount'
                    : null;
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep3Budget(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final reminderTimeLabel = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );
    final borderColor = isDark
        ? AppColors.darkHairlineBorder
        : AppColors.lightHairlineBorder;

    return Form(
      key: _step3FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WizardStepHero(
            icon: Icons.pie_chart_rounded,
            title: 'Monthly Budget & Reminder',
            subtitle:
                'Set your personal spending cap. Roommate loans never count against your budget!',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _budgetLimitCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monthly Budget Cap (৳)',
              hintText: '6000',
              prefixIcon: Icon(Icons.track_changes_rounded),
              prefixText: '৳ ',
            ),
            validator: (v) => _parsePositivePaisa(v ?? '') == null
                ? 'Enter a monthly budget greater than ৳0'
                : null,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <int>[4000, 6000, 8000, 10000].map((taka) {
              return ActionChip(
                label: Text('৳$taka'),
                onPressed: () {
                  setState(() {
                    _budgetLimitCtrl.text = '$taka';
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Builder(
            builder: (context) {
              final todayDay = DateTime.now().day.clamp(1, 28);
              final previewWindow = LedgerCalculator.activeCycleWindow(
                referenceDate: DateTime.now(),
                cycleStartDay: _cycleStartDay,
              );
              final todayStart = DateTime(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
              );
              final endDayStart = DateTime(
                previewWindow.endDate.year,
                previewWindow.endDate.month,
                previewWindow.endDate.day,
              );
              final daysLeft = todayStart.isAfter(endDayStart)
                  ? 1
                  : endDayStart.difference(todayStart).inDays + 1;
              final capPaisa = _parsePositivePaisa(_budgetLimitCtrl.text) ?? 600000;
              final safeDaily = capPaisa ~/ daysLeft;
              const months = <String>[
                'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
              ];
              final rangeLabel =
                  '${months[previewWindow.startDate.month - 1]} ${previewWindow.startDate.day} – ${months[previewWindow.endDate.month - 1]} ${previewWindow.endDate.day}';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Start Today (Day $todayDay)'),
                        selected: _cycleStartDay == todayDay,
                        onSelected: (_) =>
                            setState(() => _cycleStartDay = todayDay),
                      ),
                      ChoiceChip(
                        label: const Text('1st of Month (Day 1)'),
                        selected: _cycleStartDay == 1,
                        onSelected: (_) => setState(() => _cycleStartDay = 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    key: ValueKey<int>(_cycleStartDay),
                    isExpanded: true,
                    initialValue: _cycleStartDay,
                    decoration: InputDecoration(
                      labelText: 'Budget Cycle Reset Day',
                      prefixIcon: const Icon(Icons.calendar_today_rounded),
                      helperText:
                          '$rangeLabel • $daysLeft ${daysLeft == 1 ? 'day' : 'days'} left • Safe pace: ${Money.format(safeDaily)}/day',
                      helperMaxLines: 2,
                    ),
                    items: List<DropdownMenuItem<int>>.generate(28, (idx) {
                      final day = idx + 1;
                      return DropdownMenuItem<int>(
                        value: day,
                        child: Text(
                          'Day $day of every month',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _cycleStartDay = value);
                      }
                    },
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Material(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  value: _nightlyReminderEnabled,
                  onChanged: (val) =>
                      setState(() => _nightlyReminderEnabled = val),
                  title: const Text(
                    'Nightly Anti-Forgetting Reminder',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Gentle nightly nudge to log today’s tea & rickshaw loans',
                  ),
                ),
                if (_nightlyReminderEnabled)
                  ListTile(
                    leading: const Icon(Icons.schedule_rounded),
                    title: const Text('Reminder Time'),
                    trailing: TextButton(
                      onPressed: _pickReminderTime,
                      child: Text(reminderTimeLabel),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4Summary(AppUser user, ThemeData theme, bool isDark) {
    final cashPaisa = _parseNonNegativePaisa(_cashBalCtrl.text) ?? 0;
    final bkashPaisa = _parseNonNegativePaisa(_bkashBalCtrl.text) ?? 0;
    final nagadPaisa = _parseNonNegativePaisa(_nagadBalCtrl.text) ?? 0;
    final customName = _customWalletNameCtrl.text.trim();
    final customPaisa = (_includeCustomWallet && customName.isNotEmpty)
        ? (_parseNonNegativePaisa(_customWalletBalCtrl.text) ?? 0)
        : 0;
    final totalOpeningPaisa =
        cashPaisa + bkashPaisa + nagadPaisa + customPaisa;
    final budgetPaisa = _parsePositivePaisa(_budgetLimitCtrl.text) ?? 600000;

    final defaultWalletLabel = switch (_defaultWalletId) {
      'wallet_bkash' => 'bKash',
      'wallet_nagad' => 'Nagad',
      'wallet_custom_setup' =>
        customName.isNotEmpty ? customName : 'Custom Wallet',
      _ => 'Hand Cash',
    };

    final reminderTimeLabel = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WizardStepHero(
          icon: Icons.rocket_launch_rounded,
          title: 'Ready to Track!',
          subtitle:
              'Review your hostel setup below. You can change any of these anytime from Profile.',
          isDark: isDark,
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Profile & Hostel ID',
          isDark: isDark,
          rows: [
            _SummaryRow(
              label: 'Display Name',
              value: _nameCtrl.text.trim().isEmpty
                  ? user.displayName
                  : _nameCtrl.text.trim(),
            ),
            _SummaryRow(label: 'Hostel Code', value: user.shortCode),
            if (_bkashCtrl.text.trim().isNotEmpty)
              _SummaryRow(label: 'Receipt bKash', value: _bkashCtrl.text.trim()),
            if (_nagadCtrl.text.trim().isNotEmpty)
              _SummaryRow(label: 'Receipt Nagad', value: _nagadCtrl.text.trim()),
          ],
        ),
        const SizedBox(height: 12),
        _SummaryCard(
          title: 'Opening Wallets',
          isDark: isDark,
          rows: [
            _SummaryRow(label: 'Hand Cash', value: Money.format(cashPaisa)),
            _SummaryRow(label: 'bKash', value: Money.format(bkashPaisa)),
            _SummaryRow(label: 'Nagad', value: Money.format(nagadPaisa)),
            if (_includeCustomWallet && customName.isNotEmpty)
              _SummaryRow(label: customName, value: Money.format(customPaisa)),
            _SummaryRow(
              label: 'Total Starting Balance',
              value: Money.format(totalOpeningPaisa),
              highlight: true,
            ),
            _SummaryRow(label: 'Default Wallet', value: defaultWalletLabel),
          ],
        ),
        const SizedBox(height: 12),
        _SummaryCard(
          title: 'Budget & Reminder',
          isDark: isDark,
          rows: [
            _SummaryRow(
              label: 'Monthly Cap',
              value: Money.format(budgetPaisa),
              highlight: true,
            ),
            _SummaryRow(
              label: 'Cycle Reset Day',
              value: 'Day $_cycleStartDay of month',
            ),
            _SummaryRow(
              label: 'Nightly Reminder',
              value: _nightlyReminderEnabled
                  ? 'On at $reminderTimeLabel'
                  : 'Off',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomActionBar({
    required BuildContext context,
    required AppUser baseUser,
    required List<Wallet> existingWallets,
    required BudgetPlan? existingBudget,
    required bool isCompact,
    required bool isDark,
  }) {
    final isLastStep = _currentStep == _totalSteps - 1;
    final borderColor = isDark
        ? AppColors.darkHairlineBorder
        : AppColors.lightHairlineBorder;

    return Container(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 12 : 20,
        12,
        isCompact ? 12 : 20,
        16,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: [
          SmoothSizeSwitcher(
            alignment: Alignment.centerLeft,
            child: _currentStep > 0
                ? Padding(
                    key: const ValueKey<String>('wizard_back_visible'),
                    padding: const EdgeInsets.only(right: 12),
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : _handleBack,
                      child: const Text('Back'),
                    ),
                  )
                : const SizedBox.shrink(
                    key: ValueKey<String>('wizard_back_hidden'),
                  ),
          ),
          Expanded(
            child: FilledButton(
              onPressed: _isSaving
                  ? null
                  : () {
                      if (isLastStep) {
                        _completeSetup(
                          baseUser: baseUser,
                          existingWallets: existingWallets,
                          existingBudget: existingBudget,
                        );
                      } else {
                        _handleContinue();
                      }
                    },
              child: SingleChildFade(
                duration: AppMotion.snappy,
                child: _isSaving
                    ? const SizedBox(
                        key: ValueKey<String>('wizard_cta_saving'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        isLastStep ? 'Start Tracking' : 'Continue',
                        key: ValueKey<String>(
                          isLastStep ? 'wizard_cta_submit' : 'wizard_cta_next',
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepProgressHeader extends StatelessWidget {
  const _StepProgressHeader({
    required this.currentStep,
    required this.isCompact,
    required this.isDark,
  });

  final int currentStep;
  final bool isCompact;
  final bool isDark;

  static const _labels = <String>['Profile', 'Wallets', 'Budget', 'Summary'];

  @override
  Widget build(BuildContext context) {
    final secondaryColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final inactiveColor = isDark
        ? AppColors.darkHairlineBorder
        : AppColors.lightHairlineBorder;

    return Row(
      children: List<Widget>.generate(_labels.length, (idx) {
        final isCompleted = idx < currentStep;
        final isActive = idx == currentStep;
        const activeColor = AppColors.indigoStart;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: idx == _labels.length - 1 ? 0 : 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: AppMotion.durationFor(context, AppMotion.state),
                  curve: AppMotion.decelerate,
                  height: 6,
                  decoration: BoxDecoration(
                    color: (isCompleted || isActive)
                        ? activeColor
                        : inactiveColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 5),
                AnimatedDefaultTextStyle(
                  duration: AppMotion.durationFor(context, AppMotion.state),
                  curve: AppMotion.decelerate,
                  style: TextStyle(
                    fontSize: isCompact ? 10 : 11,
                    fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                    color: isActive ? activeColor : secondaryColor,
                  ),
                  child: Text(
                    _labels[idx],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _WizardStepHero extends StatelessWidget {
  const _WizardStepHero({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = isDark
        ? AppColors.darkHairlineBorder
        : AppColors.lightHairlineBorder;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.indigoStart.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.indigoStart, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.rows,
    required this.isDark,
  });

  final String title;
  final List<_SummaryRow> rows;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? AppColors.darkHairlineBorder
        : AppColors.lightHairlineBorder;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.indigoStart,
            ),
          ),
          const SizedBox(height: 8),
          ...rows,
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: highlight ? FontWeight.w900 : FontWeight.w700,
                color: highlight ? AppColors.indigoStart : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
