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
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/neon/neon_sync_store.dart';
import '../../../data/providers/repository_providers.dart';
import '../../../domain/models/app_user.dart';
import '../../../domain/models/contact_person.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/wallet.dart';
import '../../../domain/models/wallet_transaction.dart';

/// Unified Profile & Settings Hub (`/profile`):
/// - Identity Hero with avatar, email, Hostel Connect Code, inline QR pass
///   thumbnail (tap to enlarge), Copy Code & Scan Roommate QR actions
/// - Grouped tonal Material 3 sections: Account & Payments, Preferences,
///   Data & Sync, Support & Legal, and Account Actions
/// - Nightly Anti-Forgetting Reminder toggle (single `SwitchListTile`)
/// - Clean consumer copy and Reduce Motion–aware transitions throughout
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  String _formatTimeOfDay(BuildContext context, int hour, int minute) {
    final tod = TimeOfDay(hour: hour, minute: minute);
    return MaterialLocalizations.of(context).formatTimeOfDay(tod);
  }

  Future<void> _copyShortCode(BuildContext context, String shortCode) async {
    await HapticFeedback.lightImpact();
    await Clipboard.setData(ClipboardData(text: shortCode));
    if (!context.mounted) return;
    AppToast.show(
      context,
      message: 'Copied Hostel Code $shortCode',
      clearFloatingNav: true,
    );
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

  Future<void> _openDefaultWalletPicker(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
    List<Wallet> wallets,
  ) async {
    final selectedWallet = await showModalBottomSheet<Wallet>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (sheetContext) => _DefaultWalletPickerSheet(
        wallets: wallets,
        selectedWalletId: user.defaultWalletId,
      ),
    );
    if (selectedWallet == null || !context.mounted) return;
    await _selectDefaultWallet(context, ref, user, selectedWallet);
  }

  Future<void> _openQrPassSheet(
    BuildContext context,
    AppUser user,
    String qrPayload,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (sheetContext) => _QrPassSheet(
        user: user,
        qrPayload: qrPayload,
      ),
    );
  }

  Future<void> _openEditProfileSheet(
    BuildContext context,
    AppUser user,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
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
          'Your ledger stays safely backed up. You can sign back in anytime.',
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
      final result = await SharePlus.instance.share(
        ShareParams(
          text: jsonStr,
          subject: 'HisabMate Backup (Version ${AppBuildInfo.version})',
        ),
      );
      if (result.status == ShareResultStatus.unavailable) {
        await Clipboard.setData(ClipboardData(text: jsonStr));
        if (context.mounted) {
          AppToast.show(
            context,
            message: 'Share unavailable — backup copied to clipboard',
            clearFloatingNav: true,
          );
        }
      }
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Share unavailable — backup copied to clipboard',
          clearFloatingNav: true,
        );
      }
    } catch (_) {
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Could not export backup right now. Please try again.',
          isError: true,
          clearFloatingNav: true,
        );
      }
    }
  }

  Future<void> _confirmAndDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Account & Cloud Data?'),
        content: const Text(
          'This permanently deletes your HisabMate account, wallets, transactions, contacts, loans, and budgets. Export a backup first if you want to keep a copy. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.coralNegative,
              foregroundColor: Colors.white,
            ),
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
    } catch (_) {
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Could not delete account right now. Please try again.',
          isError: true,
          clearFloatingNav: true,
        );
      }
    }
  }

  Wallet? _resolveDefaultWallet(List<Wallet> wallets, String defaultWalletId) {
    for (final wallet in wallets) {
      if (wallet.id == defaultWalletId) return wallet;
    }
    return wallets.isNotEmpty ? wallets.first : null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final env = ref.watch(appEnvironmentProvider);
    final demoOverride = ref.watch(demoModeOverrideProvider);
    final isDemoActive = env.isDemoMode || demoOverride;
    final themeMode = ref.watch(themeModeProvider);
    final syncStatusAsync = ref.watch(syncStatusProvider);
    final hasSyncStreamError = syncStatusAsync.hasError && !isDemoActive;
    final isSyncStreamLoading =
        syncStatusAsync.isLoading && !syncStatusAsync.hasValue && !isDemoActive;
    final syncStatus = switch (syncStatusAsync) {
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

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final accentColor = AppColors.accentFor(brightness);
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);
    final paboColor = AppColors.paboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final destructiveColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);

    if (authUser == null && !isDemoActive) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile & Settings')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 28,
                      color: onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sign in to manage your HisabMate profile.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => context.go('/auth'),
                    child: const Text('Sign In'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final user = authUser ?? HostelSeedData.demoUser;
    final defaultWallet = _resolveDefaultWallet(wallets, user.defaultWalletId);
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

    final (syncTitle, syncSubtitle, syncIcon, syncTone, syncIconBg) =
        hasSyncStreamError
            ? (
                'Cloud Backup',
                'Could not check status · Tap to retry',
                Icons.error_outline_rounded,
                destructiveColor,
                destructiveColor.withAlpha(isDark ? 34 : 24),
              )
            : isSyncStreamLoading
                ? (
                    'Cloud Backup',
                    'Checking status...',
                    Icons.sync_rounded,
                    onPrimaryContainer,
                    primaryContainer,
                  )
                : switch (syncStatus.state) {
                SyncState.syncing => (
                    'Cloud Backup',
                    'Syncing changes...',
                    Icons.sync_rounded,
                    onPrimaryContainer,
                    primaryContainer,
                  ),
                SyncState.synced => (
                    'Cloud Backup',
                    'Up to date',
                    Icons.cloud_done_outlined,
                    paboColor,
                    isDark
                        ? AppColors.paboGreen.withAlpha(34)
                        : AppColors.mintSoft,
                  ),
                SyncState.offlinePending => (
                    'Cloud Backup',
                    'Offline · ${syncStatus.pendingMutations} pending change${syncStatus.pendingMutations == 1 ? '' : 's'}',
                    Icons.cloud_off_outlined,
                    warningColor,
                    AppColors.secondaryContainerFor(brightness),
                  ),
                SyncState.error => (
                    'Cloud Backup',
                    'Could not sync · Tap to retry',
                    Icons.error_outline_rounded,
                    destructiveColor,
                    destructiveColor.withAlpha(isDark ? 34 : 24),
                  ),
                SyncState.idle => isDemoActive
                    ? (
                        'Demo Mode',
                        'Data stays on this device only',
                        Icons.science_outlined,
                        warningColor,
                        AppColors.secondaryContainerFor(brightness),
                      )
                    : (
                        'Cloud Backup',
                        'Up to date',
                        Icons.cloud_done_outlined,
                        paboColor,
                        isDark
                            ? AppColors.paboGreen.withAlpha(34)
                            : AppColors.mintSoft,
                      ),
              };

    // Account for AppShellScreen's extendBody floating nav inset without
    // stacking SafeArea + fixed 116px dead space underneath.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomScrollPadding = bottomInset + 28.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isUltraCompact = constraints.maxWidth < 350;
          final horizontalPadding = isUltraCompact
              ? 12.0
              : math.max(16.0, (constraints.maxWidth - 680.0) / 2);
          final trailingMaxWidth = isUltraCompact ? 96.0 : 128.0;

          return RefreshIndicator(
            onRefresh: () => ref.read(syncRefreshProvider)(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                12,
                horizontalPadding,
                bottomScrollPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 0. Identity Hero & Compact QR Pass
                  _ProfileIdentityHero(
                    key: const ValueKey<String>('profile_identity_hero'),
                    user: user,
                    qrPayload: qrPayload,
                    isCompact: isUltraCompact,
                    onEditPressed: () => _openEditProfileSheet(context, user),
                    onQrPressed: () =>
                        _openQrPassSheet(context, user, qrPayload),
                    onCopyPressed: () =>
                        _copyShortCode(context, user.shortCode),
                    onScanPressed: () => context.push('/profile/scan-qr'),
                  ),

                  // 1. Account & Payments
                  const _SectionHeader('Account & Payments'),
                  _SettingsGroupCard(
                    children: [
                      _SettingsRow(
                        icon: Icons.phone_outlined,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'Phone Number',
                        trailingValue: user.phoneNormalized ?? 'Not set',
                        trailingIsMuted: user.phoneNormalized == null,
                        trailingTabular: true,
                        trailingMaxWidth: trailingMaxWidth,
                        onTap: () => _openEditProfileSheet(context, user),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.phone_android_rounded,
                        iconColor: AppColors.bkashPink,
                        iconBackground:
                            AppColors.bkashPink.withAlpha(isDark ? 38 : 24),
                        title: 'bKash Number',
                        trailingValue: user.bkashNumber ?? 'Not set',
                        trailingIsMuted: user.bkashNumber == null,
                        trailingTabular: true,
                        trailingMaxWidth: trailingMaxWidth,
                        onTap: () => _openEditProfileSheet(context, user),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.account_balance_wallet_outlined,
                        iconColor: AppColors.nagadOrange,
                        iconBackground:
                            AppColors.nagadOrange.withAlpha(isDark ? 38 : 24),
                        title: 'Nagad Number',
                        trailingValue: user.nagadNumber ?? 'Not set',
                        trailingIsMuted: user.nagadNumber == null,
                        trailingTabular: true,
                        trailingMaxWidth: trailingMaxWidth,
                        onTap: () => _openEditProfileSheet(context, user),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.edit_outlined,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'Edit Profile & Payment Numbers',
                        onTap: () => _openEditProfileSheet(context, user),
                      ),
                    ],
                  ),

                  // 2. Preferences
                  const _SectionHeader('Preferences'),
                  _SettingsGroupCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                _IconChip(
                                  icon: Icons.palette_outlined,
                                  color: onPrimaryContainer,
                                  backgroundColor: primaryContainer,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Appearance',
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SegmentedButton<ThemeMode>(
                              showSelectedIcon: false,
                              segments: <ButtonSegment<ThemeMode>>[
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.light,
                                  label: const Text(
                                    'Light',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: isUltraCompact
                                      ? null
                                      : const Icon(
                                          Icons.light_mode_outlined,
                                          size: 16,
                                        ),
                                ),
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.dark,
                                  label: const Text(
                                    'Dark',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: isUltraCompact
                                      ? null
                                      : const Icon(
                                          Icons.dark_mode_outlined,
                                          size: 16,
                                        ),
                                ),
                                ButtonSegment<ThemeMode>(
                                  value: ThemeMode.system,
                                  label: const Text(
                                    'System',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: isUltraCompact
                                      ? null
                                      : const Icon(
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
                          ],
                        ),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        key: const ValueKey<String>(
                          'profile_default_wallet_tile',
                        ),
                        icon: defaultWallet?.type.icon ??
                            Icons.account_balance_wallet_outlined,
                        iconColor: defaultWallet?.color ?? onPrimaryContainer,
                        iconBackground: defaultWallet != null
                            ? defaultWallet.color.withAlpha(isDark ? 38 : 24)
                            : primaryContainer,
                        title: 'Default Wallet',
                        trailingPillText: defaultWallet?.name ?? 'None',
                        trailingPillColor: defaultWallet?.color ?? accentColor,
                        trailingMaxWidth: trailingMaxWidth,
                        onTap: () => _openDefaultWalletPicker(
                          context,
                          ref,
                          user,
                          wallets,
                        ),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.pie_chart_outline_rounded,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'Budget & Cycle',
                        trailingValue: 'Day ${user.budgetCycleStartDay}',
                        trailingTabular: true,
                        trailingMaxWidth: trailingMaxWidth,
                        onTap: () => context.go('/budget'),
                      ),
                      const _InsetDivider(),
                      // Single SwitchListTile invariant across this screen.
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        secondary: _IconChip(
                          icon: user.nightlyReminderEnabled
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                          color: AppColors.onSecondaryContainerFor(brightness),
                          backgroundColor:
                              AppColors.secondaryContainerFor(brightness),
                        ),
                        value: user.nightlyReminderEnabled,
                        title: const Text(
                          'Nightly Anti-Forgetting Reminder',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          user.nightlyReminderEnabled
                              ? 'Daily at $reminderTimeLabel'
                              : 'Paused',
                          style: const TextStyle(
                            fontFeatures: AppColors.tabularFigures,
                          ),
                        ),
                        onChanged: (enabled) =>
                            _toggleReminder(context, ref, user, enabled),
                      ),
                      const _InsetDivider(),
                      AnimatedOpacity(
                        opacity: user.nightlyReminderEnabled ? 1.0 : 0.48,
                        duration: AppMotion.durationFor(
                          context,
                          AppMotion.state,
                        ),
                        curve: AppMotion.standard,
                        child: _SettingsRow(
                          key: const ValueKey<String>(
                            'profile_reminder_time_tile',
                          ),
                          icon: Icons.schedule_rounded,
                          iconColor: onPrimaryContainer,
                          iconBackground: primaryContainer,
                          title: 'Reminder Time',
                          trailingPillText: reminderTimeLabel,
                          trailingPillColor: accentColor,
                          trailingPillTextColor: onPrimaryContainer,
                          trailingPillBackgroundColor: primaryContainer,
                          trailingTabular: true,
                          trailingMaxWidth: trailingMaxWidth,
                          onTap: user.nightlyReminderEnabled
                              ? () => _pickReminderTime(context, ref, user)
                              : null,
                        ),
                      ),
                    ],
                  ),

                  // 3. Data & Sync
                  const _SectionHeader('Data & Sync'),
                  _SettingsGroupCard(
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: const ValueKey<String>(
                            'profile_sync_status_tile',
                          ),
                          onTap: isDemoActive
                              ? null
                              : () async {
                                  try {
                                    await ref.read(syncRefreshProvider)();
                                  } catch (_) {
                                    if (!context.mounted) return;
                                    AppToast.show(
                                      context,
                                      message:
                                          'Could not sync right now. Please try again.',
                                      isError: true,
                                      clearFloatingNav: true,
                                    );
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  final (toastMessage, isError) =
                                      switch (ref.read(syncStatusProvider)) {
                                    AsyncData(:final value) =>
                                      switch (value.state) {
                                        SyncState.synced => (
                                            'All changes synced',
                                            false,
                                          ),
                                        SyncState.offlinePending => (
                                            'Offline · ${value.pendingMutations} pending change${value.pendingMutations == 1 ? '' : 's'}',
                                            false,
                                          ),
                                        SyncState.error => (
                                            'Could not sync right now. Please try again.',
                                            true,
                                          ),
                                        SyncState.syncing => (
                                            'Syncing changes...',
                                            false,
                                          ),
                                        SyncState.idle => (
                                            'Could not check backup status. Please try again.',
                                            true,
                                          ),
                                      },
                                    _ => (
                                        'Could not check backup status. Please try again.',
                                        true,
                                      ),
                                  };
                                  AppToast.show(
                                    context,
                                    message: toastMessage,
                                    isError: isError,
                                    clearFloatingNav: true,
                                  );
                                },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                AnimatedSwitcher(
                                  duration: AppMotion.durationFor(
                                    context,
                                    AppMotion.snappy,
                                  ),
                                  switchInCurve: AppMotion.decelerate,
                                  switchOutCurve: AppMotion.exit,
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.88,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                  child: _IconChip(
                                    key: ValueKey<String>(
                                      '${hasSyncStreamError ? 'stream_error' : syncStatus.state.name}_$isDemoActive',
                                    ),
                                    icon: syncIcon,
                                    color: syncTone,
                                    backgroundColor: syncIconBg,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        syncTitle,
                                        style: theme.textTheme.bodyLarge
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        syncSubtitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: (hasSyncStreamError ||
                                                  syncStatus.state ==
                                                      SyncState.error)
                                              ? destructiveColor
                                              : theme.colorScheme
                                                  .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (isDemoActive)
                                  TextButton(
                                    onPressed: () {
                                      ref
                                          .read(
                                            demoModeOverrideProvider.notifier,
                                          )
                                          .setEnabled(false);
                                      context.go('/auth');
                                    },
                                    child: const Text('Sign In'),
                                  )
                                else
                                  Icon(
                                    Icons.refresh_rounded,
                                    size: 20,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.download_outlined,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'Export Ledger Backup (JSON)',
                        subtitle: 'Save or share a full copy of your data',
                        onTap: () => _exportBackupJson(context, ref, user),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.tune_rounded,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'Update Wallet & Budget Setup',
                        subtitle: 'Opening balances, default wallet & budget',
                        onTap: () {
                          ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
                          context.go('/setup?rerun=true');
                        },
                      ),
                    ],
                  ),

                  // 4. Support & Legal
                  const _SectionHeader('Support & Legal'),
                  _SettingsGroupCard(
                    children: [
                      _SettingsRow(
                        icon: Icons.info_outline_rounded,
                        iconColor: onPrimaryContainer,
                        iconBackground: primaryContainer,
                        title: 'About HisabMate & Updates',
                        subtitle:
                            'Version ${AppBuildInfo.version} • Check for updates',
                        onTap: () => context.push('/about'),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.description_outlined,
                        iconColor: theme.colorScheme.onSurfaceVariant,
                        iconBackground:
                            AppColors.surfaceContainerFor(brightness),
                        title: 'Terms & Conditions',
                        onTap: () => context.push('/legal/terms'),
                      ),
                      const _InsetDivider(),
                      _SettingsRow(
                        icon: Icons.privacy_tip_outlined,
                        iconColor: theme.colorScheme.onSurfaceVariant,
                        iconBackground:
                            AppColors.surfaceContainerFor(brightness),
                        title: 'Privacy Policy',
                        onTap: () => context.push('/legal/privacy'),
                      ),
                    ],
                  ),

                  // 5. Account Actions
                  const SizedBox(height: 24),
                  _SettingsGroupCard(
                    children: [
                      _SettingsRow(
                        key: const ValueKey<String>('profile_sign_out_tile'),
                        icon: Icons.logout_rounded,
                        iconColor: destructiveColor,
                        iconBackground:
                            destructiveColor.withAlpha(isDark ? 34 : 24),
                        title: 'Sign Out',
                        titleColor: destructiveColor,
                        titleWeight: FontWeight.w700,
                        showChevron: false,
                        onTap: () => _confirmAndSignOut(context, ref),
                      ),
                      if (!isDemoActive) ...[
                        const _InsetDivider(),
                        _SettingsRow(
                          key: const ValueKey<String>(
                            'profile_delete_account_tile',
                          ),
                          icon: Icons.delete_forever_outlined,
                          iconColor: destructiveColor,
                          iconBackground:
                              destructiveColor.withAlpha(isDark ? 34 : 24),
                          title: 'Delete Account & Cloud Data',
                          titleColor: destructiveColor,
                          subtitle:
                              'Permanently delete your account and all data',
                          onTap: () => _confirmAndDeleteAccount(context, ref),
                        ),
                      ],
                    ],
                  ),

                  // Subtle Footer
                  Padding(
                    padding: const EdgeInsets.only(top: 20, bottom: 4),
                    child: Text(
                      'HisabMate ${AppBuildInfo.version}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: AppColors.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileIdentityHero extends StatelessWidget {
  const _ProfileIdentityHero({
    super.key,
    required this.user,
    required this.qrPayload,
    required this.isCompact,
    required this.onEditPressed,
    required this.onQrPressed,
    required this.onCopyPressed,
    required this.onScanPressed,
  });

  final AppUser user;
  final String qrPayload;
  final bool isCompact;
  final VoidCallback onEditPressed;
  final VoidCallback onQrPressed;
  final VoidCallback onCopyPressed;
  final VoidCallback onScanPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);
    final accentColor = AppColors.accentFor(brightness);
    final hasEmail = user.email != null && user.email!.trim().isNotEmpty;

    return _SettingsGroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 14),
          child: Row(
            children: [
              _UserAvatar(
                displayName: user.displayName,
                photoUrl: user.photoUrl,
                size: isCompact ? 48 : 56,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (hasEmail) ...[
                      const SizedBox(height: 2),
                      Text(
                        user.email!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Profile',
                onPressed: onEditPressed,
                icon: Icon(
                  Icons.edit_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: AppColors.hairlineFor(brightness),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              PressScale(
                scale: 0.94,
                child: Semantics(
                  label: 'Show enlarged Hostel QR code',
                  button: true,
                  child: Tooltip(
                    message: 'Tap to enlarge QR code',
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey<String>('profile_qr_thumbnail'),
                        onTap: onQrPressed,
                        child: Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.lightHairlineBorder,
                            ),
                          ),
                          child: QrImageView(
                            data: qrPayload,
                            size: 56,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: accentColor.withAlpha(64),
                        ),
                      ),
                      child: Text(
                        'Hostel Connect Code: ${user.shortCode}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.textStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppColors.tabularFigures,
                          color: onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        PressScale(
                          child: OutlinedButton.icon(
                            key: const ValueKey<String>(
                              'profile_copy_code_button',
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.padded,
                            ),
                            onPressed: onCopyPressed,
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text('Copy Code (${user.shortCode})'),
                          ),
                        ),
                        PressScale(
                          child: FilledButton.icon(
                            key: const ValueKey<String>(
                              'profile_scan_qr_button',
                            ),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              tapTargetSize: MaterialTapTargetSize.padded,
                            ),
                            onPressed: onScanPressed,
                            icon: const Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 16,
                            ),
                            label: const Text('Scan Roommate QR'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({
    required this.displayName,
    required this.photoUrl,
    this.size = 56,
  });

  final String displayName;
  final String? photoUrl;
  final double size;

  String _initials() {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'H';
    final first = parts.first.characters.first;
    if (parts.length == 1) {
      return first.toUpperCase();
    }
    final last = parts.last.characters.first;
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.heroIndigoGradient,
      ),
      child: Center(
        child: Text(
          _initials(),
          style: AppTheme.textStyle(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );

    final url = photoUrl?.trim();
    if (url == null || url.isEmpty) {
      return SizedBox(width: size, height: size, child: fallback);
    }

    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  const _SettingsGroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isLight = brightness == Brightness.light;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isLight ? AppColors.lightSurface : AppColors.darkCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.hairlineFor(brightness)),
        boxShadow: isLight ? AppColors.lightCardShadow : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 8),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _InsetDivider extends StatelessWidget {
  const _InsetDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 68,
      endIndent: 16,
      color: AppColors.hairlineFor(Theme.of(context).brightness),
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({
    super.key,
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });

  final IconData icon;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    this.titleColor,
    this.titleWeight = FontWeight.w600,
    this.subtitle,
    this.trailingValue,
    this.trailingIsMuted = false,
    this.trailingTabular = false,
    this.trailingPillText,
    this.trailingPillColor,
    this.trailingPillTextColor,
    this.trailingPillBackgroundColor,
    this.trailingMaxWidth = 128,
    this.showChevron = true,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final Color? titleColor;
  final FontWeight titleWeight;
  final String? subtitle;
  final String? trailingValue;
  final bool trailingIsMuted;
  final bool trailingTabular;
  final String? trailingPillText;
  final Color? trailingPillColor;
  final Color? trailingPillTextColor;
  final Color? trailingPillBackgroundColor;
  final double trailingMaxWidth;
  final bool showChevron;
  final VoidCallback? onTap;

  static Color _pillInkFor(Color baseColor, bool isDark) {
    if (baseColor == AppColors.nagadOrange) {
      return isDark ? AppColors.nagadOrange : const Color(0xFF9A3412);
    }
    if (baseColor == AppColors.handCashEmerald) {
      return isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
    }
    if (baseColor == AppColors.bkashPink) {
      return isDark ? const Color(0xFFF472B6) : const Color(0xFF9D174D);
    }
    if (baseColor == AppColors.indigoStart ||
        baseColor == AppColors.indigoEnd) {
      return isDark
          ? AppColors.onPrimaryContainerDark
          : AppColors.onPrimaryContainerLight;
    }
    final surface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final bg = Color.alphaBlend(
      baseColor.withAlpha(isDark ? 38 : 22),
      surface,
    );
    var ink = baseColor;
    var hsl = HSLColor.fromColor(ink);
    for (var i = 0; i < 20; i++) {
      final l1 = ink.computeLuminance();
      final l2 = bg.computeLuminance();
      final ratio = (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
      if (ratio >= 4.6) break;
      final nextL = isDark
          ? (hsl.lightness + 0.04).clamp(0.0, 1.0)
          : (hsl.lightness - 0.04).clamp(0.0, 1.0);
      hsl = hsl.withLightness(nextL);
      ink = hsl.toColor();
    }
    return ink;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget? trailingWidget;
    if (trailingPillText != null) {
      final pillColor = trailingPillColor ?? theme.colorScheme.primary;
      final pillBg =
          trailingPillBackgroundColor ?? pillColor.withAlpha(isDark ? 38 : 22);
      final pillInk = trailingPillTextColor ?? _pillInkFor(pillColor, isDark);
      trailingWidget = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: trailingMaxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            trailingPillText!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.textStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: pillInk,
              fontFeatures: trailingTabular ? AppColors.tabularFigures : null,
            ),
          ),
        ),
      );
    } else if (trailingValue != null) {
      trailingWidget = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: trailingMaxWidth),
        child: Text(
          trailingValue!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontStyle: trailingIsMuted ? FontStyle.normal : null,
            fontFeatures: trailingTabular ? AppColors.tabularFigures : null,
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              _IconChip(
                icon: icon,
                color: iconColor,
                backgroundColor: iconBackground,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: titleWeight,
                        color: titleColor,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingWidget != null) ...[
                const SizedBox(width: 8),
                trailingWidget,
              ],
              if (showChevron) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QrPassSheet extends StatelessWidget {
  const _QrPassSheet({
    required this.user,
    required this.qrPayload,
  });

  final AppUser user;
  final String qrPayload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final primaryContainer = AppColors.primaryContainerFor(brightness);
    final onPrimaryContainer = AppColors.onPrimaryContainerFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    return SafeArea(
      top: false,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _UserAvatar(
                  displayName: user.displayName,
                  photoUrl: user.photoUrl,
                  size: 52,
                ),
                const SizedBox(height: 10),
                Text(
                  user.displayName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Ask a roommate to scan this code to link 1-on-1',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: AppColors.lightHairlineBorder,
                    ),
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    size: 220,
                    padding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accentColor.withAlpha(64)),
                  ),
                  child: Text(
                    'Hostel Connect Code: ${user.shortCode}',
                    style: AppTheme.textStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppColors.tabularFigures,
                      color: onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await HapticFeedback.lightImpact();
                          await Clipboard.setData(
                            ClipboardData(text: user.shortCode),
                          );
                          if (!context.mounted) return;
                          AppToast.show(
                            context,
                            message: 'Copied Hostel Code ${user.shortCode}',
                            clearFloatingNav: false,
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copy Code'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          context.push('/profile/scan-qr');
                        },
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                        ),
                        label: const Text('Scan QR'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DefaultWalletPickerSheet extends StatelessWidget {
  const _DefaultWalletPickerSheet({
    required this.wallets,
    required this.selectedWalletId,
  });

  final List<Wallet> wallets;
  final String selectedWalletId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = AppColors.accentFor(theme.brightness);

    return SafeArea(
      top: false,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Default Wallet',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pre-selected when opening Quick Log or 2-Tap Lend.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                if (wallets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'No active wallets yet.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  _SettingsGroupCard(
                    children: [
                      for (var i = 0; i < wallets.length; i++) ...[
                        if (i > 0) const _InsetDivider(),
                        Builder(
                          builder: (_) {
                            final wallet = wallets[i];
                            final isSelected = wallet.id == selectedWalletId;
                            return InkWell(
                              key: ValueKey<String>(
                                'default_wallet_${wallet.id}',
                              ),
                              onTap: () => Navigator.of(context).pop(wallet),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 56),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      _IconChip(
                                        icon: wallet.type.icon,
                                        color: wallet.color,
                                        backgroundColor: wallet.color
                                            .withAlpha(isDark ? 42 : 24),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              wallet.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodyLarge
                                                  ?.copyWith(
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                            if (wallet.accountNumber != null &&
                                                wallet.accountNumber!
                                                    .trim()
                                                    .isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                wallet.accountNumber!.trim(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                  fontFeatures:
                                                      AppColors.tabularFigures,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: accentColor,
                                          size: 22,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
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

  String? _validateOptionalBdPhone(String? raw, {required String fieldLabel}) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final cleaned = trimmed.replaceAll(RegExp(r'[\s\-()]'), '');
    if (!RegExp(r'^(?:\+?88)?01[3-9]\d{8}$').hasMatch(cleaned)) {
      return 'Enter a valid $fieldLabel (01XXXXXXXXX)';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final trimmedPhone = _phoneCtrl.text.trim();
      final trimmedBkash = _bkashCtrl.text.trim();
      final trimmedNagad = _nagadCtrl.text.trim();

      final normalizedPhone = trimmedPhone.isEmpty
          ? null
          : IdGenerator.normalizeBdPhone(trimmedPhone);
      final normalizedBkash = trimmedBkash.isEmpty
          ? null
          : IdGenerator.normalizeBdPhone(trimmedBkash);
      final normalizedNagad = trimmedNagad.isEmpty
          ? null
          : IdGenerator.normalizeBdPhone(trimmedNagad);

      // Use copyWith so onboardingCompleted and any future fields stay intact.
      final updated = widget.user.copyWith(
        displayName: _nameCtrl.text.trim(),
        phoneNormalized: normalizedPhone,
        clearPhone: trimmedPhone.isEmpty,
        bkashNumber: normalizedBkash,
        clearBkash: trimmedBkash.isEmpty,
        nagadNumber: normalizedNagad,
        clearNagad: trimmedNagad.isEmpty,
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
    } catch (_) {
      if (mounted) {
        AppToast.show(
          context,
          message: 'Could not save your profile. Please try again.',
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
                    textInputAction: TextInputAction.next,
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
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(
                      fontFeatures: AppColors.tabularFigures,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'BD Phone Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (value) => _validateOptionalBdPhone(
                      value,
                      fieldLabel: 'BD phone number',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bkashCtrl,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(
                      fontFeatures: AppColors.tabularFigures,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Receipt bKash Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(
                        Icons.phone_android_rounded,
                        color: AppColors.bkashPink,
                      ),
                    ),
                    validator: (value) => _validateOptionalBdPhone(
                      value,
                      fieldLabel: 'bKash number',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nagadCtrl,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _save(),
                    style: const TextStyle(
                      fontFeatures: AppColors.tabularFigures,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Receipt Nagad Number',
                      hintText: '017XXXXXXXX',
                      prefixIcon: Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.nagadOrange,
                      ),
                    ),
                    validator: (value) => _validateOptionalBdPhone(
                      value,
                      fieldLabel: 'Nagad number',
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
