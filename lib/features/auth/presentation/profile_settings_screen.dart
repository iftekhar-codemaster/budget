import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_build_info.dart';
import '../../../core/notifications/reminder_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/neon/neon_sync_store.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/app_user.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';

/// Unified Profile & Settings Hub (5th bottom navigation tab at `/profile`):
/// - Hostel ID (`shortCode`) & 1-on-1 QR Friend Connect
/// - Appearance (persisted Light / Dark / System ThemeMode)
/// - Preferences (Default Wallet, Budget & Cycle, Re-run Setup Wizard)
/// - Nightly Anti-Forgetting Reminder toggle & time picker
/// - Profile & Receipt Payment Numbers
/// - Neon Cloud Sync Status / Demo Mode CTA & Sign Out confirmation dialog
/// - About, Updates, JSON Ledger Backup, Legal Docs & Account Deletion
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
    final reminder = ref.read(reminderServiceProvider);
    final updated = user.copyWith(nightlyReminderEnabled: enabled);
    await ref.read(authRepositoryProvider).updateProfile(updated);
    if (enabled) {
      final granted = await reminder.requestPermissions();
      if (!granted && context.mounted) {
        AppToast.show(
          context,
          message:
              'Notification permission is turned off in Android Settings.',
          isError: true,
          clearFloatingNav: true,
        );
      }
    }
    await reminder.syncWithUser(updated, force: enabled);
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
        clearFloatingNav: true,
      );
    }
  }

  Future<void> _sendTestNotification(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final sent = await ref.read(reminderServiceProvider).sendTestNotification();
    if (!context.mounted) return;
    AppToast.show(
      context,
      message: sent
          ? 'Test notification sent!'
          : 'Enable notifications in Android Settings first',
      isError: !sent,
      clearFloatingNav: true,
    );
  }

  Future<void> _selectDefaultWallet(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
    Wallet wallet,
  ) async {
    if (user.defaultWalletId == wallet.id) return;
    final updated = user.copyWith(defaultWalletId: wallet.id);
    await ref.read(authRepositoryProvider).updateProfile(updated);
    if (context.mounted) {
      AppToast.show(
        context,
        message: 'Default wallet set to ${wallet.name}',
        clearFloatingNav: true,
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
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => _EditProfileSheet(user: user),
    );
  }

  Future<void> _confirmAndSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign Out of HisabMate?'),
        content: const Text(
          'Your synced Neon ledger stays safe in the cloud. You can sign back in anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
    await ref.read(authRepositoryProvider).signOut();
    if (context.mounted) {
      context.go('/auth');
    }
  }

  Future<void> _exportBackupJson(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final wallets = switch (ref.read(walletsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <Wallet>[],
    };
    final transactions = switch (ref.read(transactionsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <WalletTransaction>[],
    };
    final contacts = switch (ref.read(contactsStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <ContactPerson>[],
    };
    final loans = switch (ref.read(allLoanEntriesStreamProvider)) {
      AsyncData(:final value) => value,
      _ => const <LoanEntry>[],
    };
    final budgetPlan = switch (ref.read(activeBudgetStreamProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };

    final payload = <String, dynamic>{
      'app': AppBuildInfo.appName,
      'version': AppBuildInfo.version,
      'buildNumber': AppBuildInfo.buildNumber,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'user': user.toPrivateSettingsMap(),
      'wallets': wallets.map((w) => w.toMap()).toList(),
      'transactions': transactions.map((t) => t.toMap()).toList(),
      'contacts': contacts.map((c) => c.toMap()).toList(),
      'loans': loans.map((l) => l.toMap()).toList(),
      'budgetPlan': budgetPlan?.toMap(),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: jsonStr,
          subject: 'HisabMate Backup (${AppBuildInfo.displayVersion})',
        ),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Ledger backup JSON copied to clipboard',
          clearFloatingNav: true,
        );
      }
    }
  }

  Future<void> _confirmAndDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final deboColor = AppColors.deboFor(Theme.of(context).brightness);
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Account & Cloud Data?'),
        content: const Text(
          'This permanently deletes your HisabMate account, wallets, transactions, contacts, loans, and budgets from Neon Cloud. Export a JSON backup first if you want to keep a copy. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: deboColor),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
      await ref.read(authRepositoryProvider).deleteAccount();
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
        context.go('/auth');
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Could not delete account: $e',
          isError: true,
          clearFloatingNav: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final demoOverride = ref.watch(demoModeOverrideProvider);
    final isDemoActive = env.isDemoMode || demoOverride;
    final themeMode = ref.watch(themeModeProvider);
    final syncStatus = switch (ref.watch(syncStatusProvider)) {
      AsyncData(:final value) => value,
      _ => const SyncStatusSnapshot(),
    };
    final wallets = switch (ref.watch(walletsStreamProvider)) {
      AsyncData(:final value) => value.where((w) => !w.isArchived).toList(),
      _ => const <Wallet>[],
    };

    final authUser = switch (ref.watch(currentUserProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };

    if (authUser == null && !isDemoActive) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile & Settings')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Sign in to manage your HisabMate profile & sync.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => context.go('/auth'),
                  child: const Text('Sign In with Neon'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final user = authUser ?? HostelSeedData.demoUser;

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

    final syncSubtitle = switch (syncStatus.state) {
      SyncState.syncing => 'Syncing with Neon Cloud...',
      SyncState.synced => 'Synced with Neon Cloud',
      SyncState.offlinePending =>
        'Offline (${syncStatus.pendingMutations} pending change${syncStatus.pendingMutations == 1 ? '' : 's'})',
      SyncState.error => syncStatus.errorMessage ?? 'Sync attention needed',
      SyncState.idle =>
        isDemoActive ? 'Local seeded Hostel Demo data' : 'Connected to Neon Cloud',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = math.max(
              16.0,
              (constraints.maxWidth - 680.0) / 2,
            );

            return RefreshIndicator(
              onRefresh: () => ref.read(syncRefreshProvider)(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  12,
                  horizontalPadding,
                  116,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  const _SettingsSectionLabel('HOSTEL ID & QR'),
                  const SizedBox(height: 6),
                  // 1. Hostel ID & QR Connect Card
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
                                    clearFloatingNav: true,
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: Text('Copy Code (${user.shortCode})'),
                              ),
                              FilledButton.icon(
                                onPressed: () =>
                                    context.push('/profile/scan-qr'),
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

                  // 2. Appearance (Persisted Theme Mode)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Appearance',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ThemeMode>(
                              showSelectedIcon: false,
                              segments: const <ButtonSegment<ThemeMode>>[
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.light,
                                  label: Text(
                                    'Light',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: Icon(
                                    Icons.light_mode_outlined,
                                    size: 16,
                                  ),
                                ),
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.dark,
                                  label: Text(
                                    'Dark',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: Icon(
                                    Icons.dark_mode_outlined,
                                    size: 16,
                                  ),
                                ),
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.system,
                                  label: Text(
                                    'System',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: Icon(
                                    Icons.settings_brightness_outlined,
                                    size: 16,
                                  ),
                                ),
                              ],
                              selected: <ThemeMode>{themeMode},
                              onSelectionChanged: (selection) {
                                ref
                                    .read(themeModeProvider.notifier)
                                    .setThemeMode(selection.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  const _SettingsSectionLabel('PREFERENCES & REMINDER'),
                  const SizedBox(height: 6),
                  // 3. Preferences: Default Wallet, Budget & Cycle, Setup Wizard
                  Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Default Wallet',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Pre-selected when opening Quick Log or 2-Tap Lend.',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 10),
                              if (wallets.isEmpty)
                                Text(
                                  'No active wallets yet.',
                                  style: theme.textTheme.bodySmall,
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final wallet in wallets)
                                      ChoiceChip(
                                        key: ValueKey<String>(
                                          'default_wallet_${wallet.id}',
                                        ),
                                        label: Text(wallet.name),
                                        selected:
                                            user.defaultWalletId == wallet.id,
                                        onSelected: (_) => _selectDefaultWallet(
                                          context,
                                          ref,
                                          user,
                                          wallet,
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.pie_chart_outline_rounded,
                            color: accentColor,
                          ),
                          title: const Text('Budget & Cycle Settings'),
                          subtitle: Text(
                            'Cycle resets on Day ${user.budgetCycleStartDay} of each month',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.go('/budget'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.auto_fix_high_rounded,
                            color: accentColor,
                          ),
                          title: const Text('Re-run Setup Wizard'),
                          subtitle: const Text(
                            'Update profile, wallet opening balances, and budget',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
                            context.go('/setup?rerun=true');
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Nightly Anti-Forgetting Reminder (single SwitchListTile)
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
                        const Divider(height: 1),
                        ListTile(
                          key: const ValueKey<String>('send_test_notification_tile'),
                          leading: Icon(
                            Icons.notifications_active_outlined,
                            color: accentColor,
                          ),
                          title: const Text('Send Test Notification'),
                          subtitle: const Text(
                            'Verify Android notification permission right now',
                          ),
                          trailing: const Icon(Icons.send_rounded, size: 18),
                          onTap: () => _sendTestNotification(context, ref),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  const _SettingsSectionLabel('ACCOUNT & PAYMENT NUMBERS'),
                  const SizedBox(height: 6),
                  // 5. Profile & Receipt Payment Numbers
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
                  const SizedBox(height: 16),

                  const _SettingsSectionLabel('CLOUD SYNC & LEGAL'),
                  const SizedBox(height: 6),
                  // 6. Neon Cloud Sync & Account Actions
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                isDemoActive
                                    ? Icons.science_outlined
                                    : Icons.cloud_done_outlined,
                                color: isDemoActive ? warningColor : accentColor,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isDemoActive
                                          ? 'Active Mode: Hostel Demo Mode'
                                          : 'Active Mode: Neon Cloud Sync',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      syncSubtitle,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (!isDemoActive)
                                TextButton.icon(
                                  onPressed: () async {
                                    await ref.read(syncRefreshProvider)();
                                    if (context.mounted) {
                                      AppToast.show(
                                        context,
                                        message: 'Neon sync complete',
                                        clearFloatingNav: true,
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.sync_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Sync Now'),
                                ),
                            ],
                          ),
                          if (isDemoActive) ...[
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                              onPressed: () {
                                ref
                                    .read(demoModeOverrideProvider.notifier)
                                    .setEnabled(false);
                                context.go('/auth');
                              },
                              icon: const Icon(Icons.cloud_upload_outlined),
                              label: const Text('Sign In with Neon'),
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _confirmAndSignOut(context, ref),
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
                  const SizedBox(height: 14),

                  // 7. About, Backup & Legal (ListTiles only — no SwitchListTile)
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.info_outline_rounded,
                            color: accentColor,
                          ),
                          title: const Text('About HisabMate & Updates'),
                          subtitle: Text(
                            '${AppBuildInfo.displayVersion} • Check for new APK releases',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/about'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.download_outlined,
                            color: accentColor,
                          ),
                          title: const Text('Export Ledger Backup (JSON)'),
                          subtitle: const Text(
                            'Save or share a full copy of your wallets, loans & budget',
                          ),
                          trailing: const Icon(Icons.share_outlined, size: 20),
                          onTap: () => _exportBackupJson(context, ref, user),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.description_outlined),
                          title: const Text('Terms & Conditions'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/legal/terms'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.privacy_tip_outlined),
                          title: const Text('Privacy Policy'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/legal/privacy'),
                        ),
                        if (!isDemoActive) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: Icon(
                              Icons.delete_forever_outlined,
                              color: deboColor,
                            ),
                            title: Text(
                              'Delete Account & Cloud Data',
                              style: TextStyle(
                                color: deboColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: const Text(
                              'Permanently remove your account from Neon Cloud',
                            ),
                            onTap: () => _confirmAndDeleteAccount(context, ref),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                ),
              ),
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

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        label,
        style: AppTheme.textStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
