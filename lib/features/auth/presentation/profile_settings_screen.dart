import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/notifications/reminder_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/app_user.dart';

/// Hostel ID (`shortCode`), 1-on-1 QR Friend Connect, Receipt Numbers,
/// Nightly Local Reminder, and Account Sign-Out settings.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  String _formatTimeOfDay(BuildContext context, int hour, int minute) {
    final tod = TimeOfDay(hour: hour, minute: minute);
    return MaterialLocalizations.of(context).formatTimeOfDay(tod);
  }

  Future<void> _toggleReminder(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
    bool enabled,
  ) async {
    final updated = user.copyWith(nightlyReminderEnabled: enabled);
    await ref.read(authRepositoryProvider).updateProfile(updated);
    await ref.read(reminderServiceProvider).syncWithUser(updated);
  }

  Future<void> _pickReminderTime(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: user.nightlyReminderHour,
        minute: user.nightlyReminderMinute,
      ),
    );
    if (picked == null) return;

    final updated = user.copyWith(
      nightlyReminderHour: picked.hour,
      nightlyReminderMinute: picked.minute,
    );
    await ref.read(authRepositoryProvider).updateProfile(updated);
    await ref.read(reminderServiceProvider).syncWithUser(updated);

    if (context.mounted) {
      final label = _formatTimeOfDay(context, picked.hour, picked.minute);
      AppToast.show(
        context,
        message: 'Nightly reminder set for $label',
        clearFloatingNav: false,
      );
    }
  }

  Future<void> _openEditProfileSheet(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => _EditProfileSheet(user: user),
    );
  }

  Future<void> _handleSignOut(BuildContext context, WidgetRef ref) async {
    ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
    await ref.read(authRepositoryProvider).signOut();
    if (context.mounted) {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final demoOverride = ref.watch(demoModeOverrideProvider);
    final user = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) when value != null => value,
      _ => HostelSeedData.demoUser,
    };

    final qrPayload = IdGenerator.buildConnectQrPayload(
      uid: user.uid,
      shortCode: user.shortCode,
      displayName: user.displayName,
    );

    final reminderTimeLabel = _formatTimeOfDay(
      context,
      user.nightlyReminderHour,
      user.nightlyReminderMinute,
    );

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accentColor = AppColors.accentFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final deboColor = AppColors.deboFor(brightness);

    return Scaffold(
      appBar: AppBar(title: const Text('Hostel ID, QR & Reminders')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = math.max(
              16.0,
              (constraints.maxWidth - 680.0) / 2,
            );

            return ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                12,
                horizontalPadding,
                36,
              ),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          user.displayName,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: brightness == Brightness.light
                                ? AppColors.primaryContainerLight
                                : AppColors.primaryContainerDark,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: accentColor.withAlpha(75),
                            ),
                          ),
                          child: Text(
                            'Hostel Connect Code: ${user.shortCode}',
                            style: AppTheme.textStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppColors.tabularFigures,
                              color: accentColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: AppColors.lightHairlineBorder,
                            ),
                          ),
                          child: QrImageView(
                            data: qrPayload,
                            size: 176,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: user.shortCode),
                                );
                                AppToast.show(
                                  context,
                                  message:
                                      'Copied Hostel Code ${user.shortCode}',
                                  clearFloatingNav: false,
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: Text('Copy Code (${user.shortCode})'),
                            ),
                            FilledButton.icon(
                              onPressed: () =>
                                  context.push('/settings/scan-qr'),
                              icon: const Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 18,
                              ),
                              label: const Text('Scan Roommate QR'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: user.nightlyReminderEnabled,
                        title: const Text(
                          'Nightly Anti-Forgetting Reminder',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          user.nightlyReminderEnabled
                              ? 'Daily at $reminderTimeLabel: "Forgot any ৳40/৳50 today?"'
                              : 'Reminders paused — tap to enable daily check-in',
                        ),
                        onChanged: (enabled) =>
                            _toggleReminder(context, ref, user, enabled),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.schedule_rounded,
                          color: accentColor,
                        ),
                        title: const Text('Reminder Time'),
                        subtitle: Text(
                          reminderTimeLabel,
                          style: const TextStyle(
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () =>
                              _pickReminderTime(context, ref, user),
                          child: const Text('Change'),
                        ),
                        onTap: () => _pickReminderTime(context, ref, user),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.person_outline_rounded),
                          title: const Text('Display Name'),
                          subtitle: Text(
                            user.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.phone_outlined),
                          title: const Text('Phone Number'),
                          subtitle: Text(
                            user.phoneNormalized ?? 'Not set',
                            style: const TextStyle(
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.phone_android_rounded,
                            color: AppColors.bkashPink,
                          ),
                          title: const Text('Receipt bKash Number'),
                          subtitle: Text(
                            user.bkashNumber ?? 'Not set',
                            style: const TextStyle(
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.account_balance_wallet_outlined,
                            color: AppColors.nagadOrange,
                          ),
                          title: const Text('Receipt Nagad Number'),
                          subtitle: Text(
                            user.nagadNumber ?? 'Not set',
                            style: const TextStyle(
                              fontFeatures: AppColors.tabularFigures,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _openEditProfileSheet(context, ref, user),
                              icon: const Icon(Icons.edit_rounded),
                              label: const Text(
                                'Edit Profile & Payment Numbers',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              env.isDemoMode || demoOverride
                                  ? Icons.science_outlined
                                  : Icons.cloud_done_outlined,
                              color: env.isDemoMode || demoOverride
                                  ? warningColor
                                  : accentColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                env.isDemoMode || demoOverride
                                    ? 'Active Mode: Hostel Demo Mode'
                                    : 'Active Mode: Firebase Spark Sync',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => _handleSignOut(context, ref),
                          icon: Icon(
                            Icons.logout_rounded,
                            color: deboColor,
                          ),
                          label: Text(
                            'Sign Out',
                            style: TextStyle(
                              color: deboColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: deboColor.withAlpha(120),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({required this.user});

  final AppUser user;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _bkashCtrl;
  late final TextEditingController _nagadCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user.displayName);
    _phoneCtrl = TextEditingController(text: widget.user.phoneNormalized ?? '');
    _bkashCtrl = TextEditingController(text: widget.user.bkashNumber ?? '');
    _nagadCtrl = TextEditingController(text: widget.user.nagadNumber ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bkashCtrl.dispose();
    _nagadCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final normalizedPhone = IdGenerator.normalizeBdPhone(_phoneCtrl.text);
      final normalizedBkash = IdGenerator.normalizeBdPhone(_bkashCtrl.text);
      final normalizedNagad = IdGenerator.normalizeBdPhone(_nagadCtrl.text);

      final updated = AppUser(
        uid: widget.user.uid,
        displayName: _nameCtrl.text.trim(),
        shortCode: widget.user.shortCode,
        email: widget.user.email,
        phoneNormalized: normalizedPhone,
        bkashNumber: normalizedBkash,
        nagadNumber: normalizedNagad,
        photoUrl: widget.user.photoUrl,
        budgetCycleStartDay: widget.user.budgetCycleStartDay,
        defaultWalletId: widget.user.defaultWalletId,
        nightlyReminderEnabled: widget.user.nightlyReminderEnabled,
        nightlyReminderHour: widget.user.nightlyReminderHour,
        nightlyReminderMinute: widget.user.nightlyReminderMinute,
      );

      final messenger = ScaffoldMessenger.maybeOf(context);
      await ref.read(authRepositoryProvider).updateProfile(updated);

      if (messenger != null) {
        AppToast.showWithMessenger(
          messenger,
          message: 'Profile & payment numbers updated',
          clearFloatingNav: false,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          message: 'Could not update profile: $e',
          isError: true,
          clearFloatingNav: false,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edit Profile & Receipt Numbers',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Display Name',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) {
                        return 'Display name cannot be empty';
                      }
                      if (trimmed.length > 60) return 'Max 60 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'BD Phone Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bkashCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Receipt bKash Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.phone_android_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nagadCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Receipt Nagad Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(_saving ? 'Saving...' : 'Save Profile'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
