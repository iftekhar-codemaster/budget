import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/wallet.dart';
import '../constants/default_categories.dart';
import '../constants/quick_presets.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import 'animated_primitives.dart';
import 'app_toast.dart';

enum QuickLogMode { loan, expense, repayment }

/// Canonical 3-Mode Quick-Log Bottom Sheet (`1-on-1 Loan`, `My Expense`,
/// `Repayment`) styled in R1 tokens with live amount validation, `+20/+40/+50/+100`
/// bumps, preset chips, coupled wallet selector, 1-tap note chips, and `AppToast`
/// confirmation (`UNDO` attached to loan/repayment entries).
class QuickLogSheet extends ConsumerStatefulWidget {
  const QuickLogSheet({
    super.key,
    this.initialMode = QuickLogMode.loan,
    this.initialContactId,
    this.initialWalletId,
  });

  final QuickLogMode initialMode;
  final String? initialContactId;
  final String? initialWalletId;

  static Future<void> show(
    BuildContext context, {
    QuickLogMode initialMode = QuickLogMode.loan,
    String? initialContactId,
    String? initialWalletId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (ctx) => QuickLogSheet(
        initialMode: initialMode,
        initialContactId: initialContactId,
        initialWalletId: initialWalletId,
      ),
    );
  }

  @override
  ConsumerState<QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends ConsumerState<QuickLogSheet> {
  static const List<String> _noteChips = <String>[
    'Tong tea',
    'Rickshaw',
    'Photocopy',
    'Meal',
    'Recharge',
  ];
  static const List<int> _bumpTakaOptions = <int>[20, 40, 50, 100];

  late QuickLogMode _mode;
  bool _iLentMoney = true;
  bool _iPaidBack = true;
  bool _isSubmitting = false;
  bool _walletManuallyChosen = false;
  String? _selectedContactId;
  late String _selectedWalletId;
  String _selectedCategoryId = DefaultCategories.all[1].id;
  DateTime? _customOccurredAt;
  final _noteCtrl = TextEditingController();
  final _customAmountCtrl = TextEditingController(text: '50');

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _selectedContactId = widget.initialContactId;
    _selectedWalletId = widget.initialWalletId ?? 'wallet_cash';
    _walletManuallyChosen = widget.initialWalletId != null;
  }

  int? get _validAmountPaisa {
    final parsed = Money.tryParseInputToPaisa(_customAmountCtrl.text);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _customOccurredAt ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    var combined = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current.hour,
      current.minute,
    );
    if (combined.isAfter(now)) combined = now;
    setState(() => _customOccurredAt = combined);
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final current = _customOccurredAt ?? now;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) return;
    var combined = DateTime(
      current.year,
      current.month,
      current.day,
      picked.hour,
      picked.minute,
    );
    if (combined.isAfter(now)) combined = now;
    setState(() => _customOccurredAt = combined);
  }

  void _bumpAmountBy(int addTaka) {
    final currentPaisa = _validAmountPaisa ?? 0;
    final nextPaisa = currentPaisa + Money.fromTaka(addTaka);
    final wholeTaka = nextPaisa ~/ Money.paisaPerTaka;
    final rem = nextPaisa % Money.paisaPerTaka;
    setState(() {
      _customAmountCtrl.text = rem == 0
          ? '$wholeTaka'
          : (nextPaisa / Money.paisaPerTaka).toStringAsFixed(2);
    });
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _customAmountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final contactsAsync = ref.watch(contactsStreamProvider);
    final contacts = switch (contactsAsync) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };
    if (contactsAsync is AsyncData) {
      if (contacts.isEmpty) {
        _selectedContactId = null;
      } else if (_selectedContactId == null ||
          !contacts.any((c) => c.id == _selectedContactId)) {
        _selectedContactId = contacts.first.id;
      }
    }
    if (!_walletManuallyChosen && currentUser != null) {
      final preferred = currentUser.defaultWalletId;
      if (wallets.any((w) => w.id == preferred)) {
        _selectedWalletId = preferred;
      }
    }
    if (wallets.isNotEmpty &&
        !wallets.any((w) => w.id == _selectedWalletId)) {
      _selectedWalletId = wallets.first.id;
    }

    final needsContact =
        _mode == QuickLogMode.loan || _mode == QuickLogMode.repayment;
    final hasContactRequiredError = needsContact && contacts.isEmpty;
    final selectedWallet =
        wallets.where((w) => w.id == _selectedWalletId).firstOrNull;
    final now = DateTime.now();
    final isBeforeWalletSetup = needsContact &&
        _customOccurredAt != null &&
        selectedWallet != null &&
        _customOccurredAt!.isBefore(selectedWallet.createdAt);

    final validAmountPaisa = _validAmountPaisa;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final paboColor = AppColors.paboFor(brightness);
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    final (modeCaption, modeColor) = switch (_mode) {
      QuickLogMode.loan => _iLentMoney
          ? ('Lending • Pabo', paboColor)
          : ('Borrowing • Debo', deboColor),
      QuickLogMode.expense => ('Personal Expense • Budgeted', warningColor),
      QuickLogMode.repayment => _iPaidBack
          ? ('Paying Back Debt', deboColor)
          : ('Receiving Repayment', paboColor),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 540,
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: accentColor.withAlpha(24),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.bolt_rounded,
                        size: 16,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SmoothSizeSwitcher(
                        alignment: Alignment.centerLeft,
                        duration: AppMotion.snappy,
                        child: Text(
                          modeCaption,
                          key: ValueKey<String>(modeCaption),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.textStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: modeColor,
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () {
                              setState(() => _customAmountCtrl.clear());
                            },
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<QuickLogMode>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: QuickLogMode.loan,
                      label: Text(
                        '1-on-1 Loan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.swap_horiz_rounded, size: 17),
                    ),
                    ButtonSegment(
                      value: QuickLogMode.expense,
                      label: Text(
                        'My Expense',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.receipt_long_rounded, size: 17),
                    ),
                    ButtonSegment(
                      value: QuickLogMode.repayment,
                      label: Text(
                        'Repayment',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.handshake_outlined, size: 17),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: _isSubmitting
                      ? null
                      : (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 12),
                AnimatedContainer(
                  duration: AppMotion.durationFor(context, AppMotion.snappy),
                  curve: AppMotion.decelerate,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: modeColor.withAlpha(
                      brightness == Brightness.light ? 16 : 24,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: modeColor.withAlpha(70),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _customAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTheme.textStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount (৳ Tk)',
                          prefixText: '৳ ',
                          isDense: true,
                          fillColor: brightness == Brightness.light
                              ? AppColors.lightSurface
                              : AppColors.darkCard,
                          errorText: validAmountPaisa == null
                              ? 'Enter an amount greater than ৳0'
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (var i = 0; i < _bumpTakaOptions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: PressScale(
                                enabled: !_isSubmitting,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    backgroundColor:
                                        brightness == Brightness.light
                                            ? AppColors.lightSurface
                                            : AppColors.darkCard,
                                    side: BorderSide(
                                      color: AppColors.hairlineFor(brightness),
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: _isSubmitting
                                      ? null
                                      : () =>
                                          _bumpAmountBy(_bumpTakaOptions[i]),
                                  child: Text(
                                    '+${_bumpTakaOptions[i]}',
                                    style: AppTheme.textStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurface,
                                      fontFeatures: AppColors.tabularFigures,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in QuickPresets.microAmountsPaisa)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          Money.format(preset),
                          style: const TextStyle(
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                        selected: validAmountPaisa == preset,
                        onSelected: _isSubmitting
                            ? null
                            : (_) {
                                setState(() {
                                  _customAmountCtrl.text =
                                      (preset ~/ Money.paisaPerTaka).toString();
                                });
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SmoothSizeSwitcher(
                  child: KeyedSubtree(
                    key: ValueKey<QuickLogMode>(_mode),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_mode == QuickLogMode.loan) ...[
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: true,
                                label: Text(
                                  'I Lent (Pabo)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text(
                                  'I Borrowed (Debo)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            selected: {_iLentMoney},
                            onSelectionChanged: _isSubmitting
                                ? null
                                : (s) =>
                                    setState(() => _iLentMoney = s.first),
                          ),
                          const SizedBox(height: 10),
                          _buildContactDropdown(contacts),
                        ] else if (_mode == QuickLogMode.repayment) ...[
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: true,
                                label: Text(
                                  'I Paid Back',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text(
                                  'Friend Paid Me',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            selected: {_iPaidBack},
                            onSelectionChanged: _isSubmitting
                                ? null
                                : (s) => setState(() => _iPaidBack = s.first),
                          ),
                          const SizedBox(height: 10),
                          _buildContactDropdown(contacts),
                        ] else ...[
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _selectedCategoryId,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              isDense: true,
                            ),
                            items: [
                              for (final cat in DefaultCategories.all)
                                DropdownMenuItem(
                                  value: cat.id,
                                  child: Row(
                                    children: [
                                      Icon(cat.icon,
                                          size: 17, color: cat.color),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          cat.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            onChanged: _isSubmitting
                                ? null
                                : (v) {
                                    if (v != null) {
                                      setState(() => _selectedCategoryId = v);
                                    }
                                  },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: wallets.isEmpty ? null : _selectedWalletId,
                  decoration: const InputDecoration(
                    labelText: 'Wallet',
                    isDense: true,
                  ),
                  items: [
                    for (final w in wallets)
                      DropdownMenuItem(
                        value: w.id,
                        child: Row(
                          children: [
                            Icon(w.type.icon, size: 17, color: w.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${w.name} (${Money.format(w.balancePaisa)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() {
                              _walletManuallyChosen = true;
                              _selectedWalletId = v;
                            });
                          }
                        },
                ),
                if (needsContact) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_log_date_button'),
                          onPressed: _isSubmitting ? null : _pickDate,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 15,
                          ),
                          label: Text(
                            (_customOccurredAt == null ||
                                    _isSameDay(_customOccurredAt!, now))
                                ? 'Today (${DateFormat('d MMM').format(now)})'
                                : DateFormat('d MMM yyyy')
                                    .format(_customOccurredAt!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_log_time_button'),
                          onPressed: _isSubmitting ? null : _pickTime,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                          ),
                          label: Text(
                            _customOccurredAt == null
                                ? 'Now'
                                : DateFormat('h:mm a')
                                    .format(_customOccurredAt!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_customOccurredAt != null) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          key: const Key('quick_log_reset_datetime_button'),
                          tooltip: 'Reset to now',
                          visualDensity: VisualDensity.compact,
                          onPressed: _isSubmitting
                              ? null
                              : () => setState(() => _customOccurredAt = null),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ],
                  ),
                  if (isBeforeWalletSetup) ...[
                    const SizedBox(height: 8),
                    Container(
                      key: const Key('quick_log_pre_wallet_notice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryContainerFor(brightness),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 16,
                            color:
                                AppColors.onSecondaryContainerFor(brightness),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Before ${selectedWallet.name} was set up — adds to Khata only so current ${selectedWallet.name} (${Money.format(selectedWallet.balancePaisa)}) stays unchanged.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSecondaryContainerFor(
                                  brightness,
                                ),
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final notePreset in _noteChips)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(notePreset),
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                setState(() {
                                  _noteCtrl.text = notePreset;
                                });
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Short Note (e.g., Tong tea, Rickshaw)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 14),
                PressScale(
                  scale: 0.98,
                  enabled: validAmountPaisa != null &&
                      !hasContactRequiredError &&
                      !_isSubmitting,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: brightness == Brightness.light
                          ? AppColors.obsidian
                          : AppColors.indigoStart,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                    ),
                    onPressed:
                        (validAmountPaisa == null ||
                            hasContactRequiredError ||
                            _isSubmitting)
                        ? null
                        : () => _submit(context),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline_rounded),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: AnimatedSwitcher(
                        duration:
                            AppMotion.durationFor(context, AppMotion.snappy),
                        switchInCurve: AppMotion.decelerate,
                        switchOutCurve: AppMotion.exit,
                        child: hasContactRequiredError
                            ? Text(
                                'Add a friend in Khata first',
                                key: const ValueKey<String>('cta_no_contact'),
                                style: AppTheme.textStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  fontFeatures: AppColors.tabularFigures,
                                ),
                              )
                            : (validAmountPaisa == null
                                ? Text(
                                    'Enter valid amount',
                                    key: const ValueKey<String>('cta_invalid'),
                                    style: AppTheme.textStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      fontFeatures: AppColors.tabularFigures,
                                    ),
                                  )
                                : AnimatedPaisaText(
                                    key: const ValueKey<String>('cta_save'),
                                    paisa: validAmountPaisa,
                                    prefix: 'Save ',
                                    style: AppTheme.textStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      fontFeatures: AppColors.tabularFigures,
                                    ),
                                  )),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactDropdown(List<ContactPerson> contacts) {
    if (contacts.isEmpty) {
      final theme = Theme.of(context);
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warningFor(theme.brightness).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.warningFor(theme.brightness).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.person_add_alt_1_rounded,
              size: 18,
              color: AppColors.warningFor(theme.brightness),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No hostel contacts yet. Add a friend in Khata first to log a loan or repayment.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _selectedContactId,
      decoration: const InputDecoration(
        labelText: 'Hostel Friend / Contact',
        isDense: true,
      ),
      items: [
        for (final c in contacts)
          DropdownMenuItem(
            value: c.id,
            child: Text(
              c.isSyncedAppUser
                  ? '${c.displayName} (Synced)'
                  : '${c.displayName} (Offline)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _isSubmitting
          ? null
          : (v) => setState(() => _selectedContactId = v),
    );
  }

  Future<void> _submit(BuildContext context) async {
    final amountPaisa = _validAmountPaisa;
    if (amountPaisa == null || amountPaisa <= 0 || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final uid = ref.read(activeUidProvider);
    final loanRepo = ref.read(loanRepositoryProvider);
    final walletRepo = ref.read(walletRepositoryProvider);
    final note = _noteCtrl.text.trim();

    try {
      if (_mode == QuickLogMode.loan || _mode == QuickLogMode.repayment) {
        final contacts = switch (ref.read(contactsStreamProvider)) {
          AsyncData(:final value) => value,
          _ => const <ContactPerson>[],
        };
        final target =
            contacts.where((c) => c.id == _selectedContactId).firstOrNull;
        if (target == null) return;

        final wallets = switch (ref.read(walletsStreamProvider)) {
          AsyncData(:final value) => value,
          _ => const <Wallet>[],
        };
        final selectedWallet =
            wallets.where((w) => w.id == _selectedWalletId).firstOrNull;
        final effectiveOccurredAt = _customOccurredAt ?? DateTime.now();
        final skipWalletCoupling = _customOccurredAt != null &&
            selectedWallet != null &&
            effectiveOccurredAt.isBefore(selectedWallet.createdAt);
        final coupledWalletId = skipWalletCoupling ? null : _selectedWalletId;

        final entry = _mode == QuickLogMode.loan
            ? await loanRepo.recordLoan(
                currentUid: uid,
                contact: target,
                currentUserIsLender: _iLentMoney,
                amountPaisa: amountPaisa,
                walletId: coupledWalletId,
                note: note,
                occurredAt: effectiveOccurredAt,
              )
            : await loanRepo.recordRepayment(
                currentUid: uid,
                contact: target,
                currentUserPaidBack: _iPaidBack,
                amountPaisa: amountPaisa,
                walletId: coupledWalletId,
                note: note,
                occurredAt: effectiveOccurredAt,
              );

        final baseToastText = _mode == QuickLogMode.loan
            ? (_iLentMoney
                ? 'Lent ${Money.format(amountPaisa)} to ${target.displayName}'
                : 'Borrowed ${Money.format(amountPaisa)} from ${target.displayName}')
            : (_iPaidBack
                ? 'Paid ${Money.format(amountPaisa)} back to ${target.displayName}'
                : 'Received ${Money.format(amountPaisa)} from ${target.displayName}');
        final toastText = skipWalletCoupling
            ? '$baseToastText (${selectedWallet.name} unchanged)'
            : baseToastText;

        if (messenger != null) {
          AppToast.showWithMessenger(
            messenger,
            message: toastText,
            undoLabel: 'UNDO',
            onUndo: () {
              unawaited(
                loanRepo.softDeleteEntry(currentUid: uid, entry: entry),
              );
            },
          );
        }
      } else {
        await walletRepo.logExpense(
          uid: uid,
          walletId: _selectedWalletId,
          amountPaisa: amountPaisa,
          categoryId: _selectedCategoryId,
          note: note,
        );

        if (messenger != null) {
          AppToast.showWithMessenger(
            messenger,
            message: 'Logged ${Money.format(amountPaisa)} personal expense',
          );
        }
      }

      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (messenger != null) {
        final msg = _friendlyErrorMessage(
          e,
          fallback: 'Could not save entry. Please try again.',
        );
        AppToast.showWithMessenger(
          messenger,
          message: msg,
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}

String _friendlyErrorMessage(Object error, {required String fallback}) {
  return switch (error) {
    ArgumentError(:final message)
        when message is String &&
            message.trim().isNotEmpty &&
            !message.toLowerCase().contains('http') &&
            !message.toLowerCase().contains('neon') =>
      message.trim(),
    _ => fallback,
  };
}
