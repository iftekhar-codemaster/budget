import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/notifications/reminder_service.dart';
import 'package:hisab_mate/core/services/app_update_service.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/utils/id_generator.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/neon/neon_sync_store.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/repositories/auth_repository.dart';
import 'package:hisab_mate/domain/repositories/contact_repository.dart';
import 'package:hisab_mate/features/about/presentation/about_screen.dart';
import 'package:hisab_mate/features/auth/presentation/auth_screen.dart';
import 'package:hisab_mate/features/auth/presentation/profile_settings_screen.dart';
import 'package:hisab_mate/features/auth/presentation/qr_scan_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  group('ConnectQrParser', () {
    test('parses valid hisabmate://connect QR payload', () {
      final raw = IdGenerator.buildConnectQrPayload(
        uid: 'uid_nayeem_305',
        shortCode: 'HM305A',
        displayName: 'Nayeem (Room 305)',
      );

      final parsed = ConnectQrParser.tryParse(raw);
      expect(parsed, isNotNull);
      expect(parsed!.uid, 'uid_nayeem_305');
      expect(parsed.shortCode, 'HM305A');
      expect(parsed.displayName, 'Nayeem (Room 305)');
    });

    test('normalizes lowercase code and rejects invalid URIs', () {
      final parsed = ConnectQrParser.tryParse(
        'hisabmate://connect?uid=u1&code=hm305a',
      );
      expect(parsed, isNotNull);
      expect(parsed!.shortCode, 'HM305A');
      expect(parsed.displayName, isNull);

      expect(ConnectQrParser.tryParse(''), isNull);
      expect(
        ConnectQrParser.tryParse(
          'https://example.com/connect?uid=u1&code=HM305A',
        ),
        isNull,
      );
      expect(
        ConnectQrParser.tryParse('hisabmate://other?uid=u1&code=HM305A'),
        isNull,
      );
      expect(
        ConnectQrParser.tryParse('hisabmate://connect?uid=&code=HM305A'),
        isNull,
      );
      expect(ConnectQrParser.tryParse('hisabmate://connect?uid=u1'), isNull);
    });
  });

  group('ReminderService', () {
    test(
      'computes next schedule date in local timezone and runs safely without native plugins',
      () async {
        final service = ReminderService();
        service.ensureTimeZonesInitialized();

        final nextDate = service.computeNextScheduleDate(hour: 22, minute: 0);
        expect(nextDate.hour, 22);
        expect(nextDate.minute, 0);
        expect(nextDate.timeZoneOffset, DateTime.now().timeZoneOffset);

        final dhaka = service.resolveLocationForOffset(const Duration(hours: 6));
        expect(dhaka.name, 'Asia/Dhaka');
        expect(dhaka.currentTimeZone.offset, const Duration(hours: 6));

        await service.syncWithUser(HostelSeedData.demoUser);
        expect(service.lastSyncedEnabled, isTrue);
        expect(service.lastSyncedHour, 22);
        expect(service.lastSyncedMinute, 0);

        await service.syncWithUser(
          HostelSeedData.demoUser.copyWith(nightlyReminderEnabled: false),
        );
        expect(service.lastSyncedEnabled, isFalse);
      },
    );

    test(
      'deduplicates identical syncWithUser calls unless force or clearSyncedSession is used',
      () async {
        final service = ReminderService();

        await service.syncWithUser(HostelSeedData.demoUser);
        expect(service.syncInvocationCount, 1);
        expect(service.lastSyncedUid, HostelSeedData.demoUser.uid);
        expect(service.lastSyncedEnabled, isTrue);
        expect(service.lastSyncedHour, 22);
        expect(service.lastSyncedMinute, 0);

        // Identical repeated calls should be deduplicated
        await service.syncWithUser(HostelSeedData.demoUser);
        await service.syncWithUser(HostelSeedData.demoUser);
        expect(service.syncInvocationCount, 1);

        // force: true bypasses deduplication
        await service.syncWithUser(HostelSeedData.demoUser, force: true);
        expect(service.syncInvocationCount, 2);

        // clearSyncedSession resets uid tracking so next sync executes
        service.clearSyncedSession();
        expect(service.lastSyncedUid, isNull);
        await service.syncWithUser(HostelSeedData.demoUser);
        expect(service.syncInvocationCount, 3);
        expect(service.lastSyncedUid, HostelSeedData.demoUser.uid);

        // Changing reminder time or enabled state re-syncs
        await service.syncWithUser(
          HostelSeedData.demoUser.copyWith(
            nightlyReminderHour: 21,
            nightlyReminderMinute: 30,
          ),
        );
        expect(service.syncInvocationCount, 4);
        expect(service.lastSyncedHour, 21);
        expect(service.lastSyncedMinute, 30);

        await service.syncWithUser(
          HostelSeedData.demoUser.copyWith(
            nightlyReminderEnabled: false,
            nightlyReminderHour: 21,
            nightlyReminderMinute: 30,
          ),
        );
        expect(service.syncInvocationCount, 5);
        expect(service.lastSyncedEnabled, isFalse);
      },
    );
  });

  group('QrScanScreen & ProfileSettingsScreen', () {
    testWidgets(
      'links Nayeem (HM305A) via QR payload / shortCode and rejects self-QR',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: const MaterialApp(
              home: QrScanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Reject self QR first
        final selfUri = IdGenerator.buildConnectQrPayload(
          uid: HostelSeedData.demoUser.uid,
          shortCode: HostelSeedData.demoUser.shortCode,
          displayName: HostelSeedData.demoUser.displayName,
        );
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), selfUri);
        final linkBtn = find.text('Find & Link Roommate');
        await tester.ensureVisible(linkBtn);
        await tester.pumpAndSettle();
        await tester.tap(linkBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('You cannot link with your own Hostel QR.'),
          findsOneWidget,
        );

        // Link Nayeem (HM305A)
        final nayeemUri = IdGenerator.buildConnectQrPayload(
          uid: 'uid_nayeem_305',
          shortCode: 'HM305A',
          displayName: 'Nayeem (Room 305)',
        );
        await tester.enterText(find.byType(TextField), nayeemUri);
        await tester.ensureVisible(linkBtn);
        await tester.pumpAndSettle();
        await tester.tap(linkBtn);
        await tester.pumpAndSettle();

        final contacts =
            await store.watchContacts(HostelSeedData.demoUser.uid).first;
        expect(
          contacts.any(
            (c) => c.linkedUid == 'uid_nayeem_305' && c.shortCode == 'HM305A',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'edits bKash receipt number and toggles nightly reminder safely',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: const MaterialApp(
              home: ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Toggle nightly reminder switch off then back on without plugin crash
        final switchTile = find.byType(SwitchListTile);
        expect(switchTile, findsOneWidget);
        await tester.ensureVisible(switchTile);
        await tester.pumpAndSettle();
        await tester.tap(switchTile);
        await tester.pumpAndSettle();
        expect(store.currentUserSync?.nightlyReminderEnabled, isFalse);

        await tester.tap(switchTile);
        await tester.pumpAndSettle();
        expect(store.currentUserSync?.nightlyReminderEnabled, isTrue);

        // Open Edit Profile & Payment Numbers sheet
        final editButton = find.text('Edit Profile & Payment Numbers');
        await tester.ensureVisible(editButton);
        await tester.pumpAndSettle();
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        final bkashField = find.widgetWithText(
          TextFormField,
          'Receipt bKash Number',
        );
        await tester.enterText(bkashField, '+8801755667788');
        final saveButton = find.text('Save Profile');
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(store.currentUserSync?.bkashNumber, '01755667788');
        expect(find.text('01755667788'), findsWidgets);
      },
    );
  });

  group('Auth Gate & Demo Mode Bypass', () {
    testWidgets(
      'redirects signed-out firebaseLive session to /auth and enters /dashboard via Demo Mode',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(
                const AppEnvironment(
                  backendMode: BackendMode.firebaseLive,
                  isFirebaseInitialized: false,
                ),
              ),
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: const HisabMateApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome to HisabMate'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();

        expect(find.text('Continue with Google'), findsOneWidget);
        final demoButton = find.text('Try Instant Hostel Demo Mode');
        expect(demoButton, findsOneWidget);

        await tester.ensureVisible(demoButton);
        await tester.pumpAndSettle();
        await tester.tap(demoButton);
        await tester.pumpAndSettle();

        expect(find.text('HisabMate'), findsOneWidget);
        expect(find.text('৳2,910'), findsOneWidget);
      },
    );
  });

  group('HisabMateApp Startup Reminder Wiring', () {
    testWidgets(
      'automatically syncs ReminderService on launch and clears session on sign-out',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final reminderService = ReminderService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              reminderServiceProvider.overrideWithValue(reminderService),
            ],
            child: const HisabMateApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Dashboard loads directly without opening ProfileSettingsScreen,
        // yet startup sync has already occurred for the demo user.
        expect(find.text('HisabMate'), findsOneWidget);
        expect(reminderService.syncInvocationCount, 1);
        expect(reminderService.lastSyncedUid, HostelSeedData.demoUser.uid);
        expect(reminderService.lastSyncedEnabled, isTrue);
        expect(reminderService.lastSyncedHour, 22);
        expect(reminderService.lastSyncedMinute, 0);

        // Rebuilding does not re-trigger scheduling due to deduplication.
        await tester.pump();
        expect(reminderService.syncInvocationCount, 1);

        // Signing out (currentUserProvider -> AsyncData(null)) clears the
        // synced session and cancels pending reminders.
        await store.signOut();
        await tester.pumpAndSettle();
        expect(reminderService.lastSyncedUid, isNull);
        expect(reminderService.lastSyncedEnabled, isFalse);

        // Signing back in re-syncs cleanly.
        await store.signInWithGoogle();
        await tester.pumpAndSettle();
        expect(reminderService.syncInvocationCount, 2);
        expect(reminderService.lastSyncedUid, HostelSeedData.demoUser.uid);
        expect(reminderService.lastSyncedEnabled, isTrue);
      },
    );

    testWidgets(
      'defers reminder sync while signed out on /auth and syncs upon entering Demo Mode',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.signOut();
        final reminderService = ReminderService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appEnvironmentProvider.overrideWithValue(
                const AppEnvironment(
                  backendMode: BackendMode.firebaseLive,
                  isFirebaseInitialized: false,
                ),
              ),
              inMemoryStoreProvider.overrideWithValue(store),
              reminderServiceProvider.overrideWithValue(reminderService),
            ],
            child: const HisabMateApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome to HisabMate'), findsOneWidget);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();

        expect(find.text('Continue with Google'), findsOneWidget);
        expect(reminderService.syncInvocationCount, 0);
        expect(reminderService.lastSyncedUid, isNull);

        final demoButton = find.text('Try Instant Hostel Demo Mode');
        await tester.ensureVisible(demoButton);
        await tester.pumpAndSettle();
        await tester.tap(demoButton);
        await tester.pumpAndSettle();

        expect(find.text('HisabMate'), findsOneWidget);
        expect(reminderService.syncInvocationCount, 1);
        expect(reminderService.lastSyncedUid, HostelSeedData.demoUser.uid);
        expect(reminderService.lastSyncedEnabled, isTrue);
      },
    );
  });

  group('ProfileSettingsScreen Production Redesign & Regressions', () {
    test('AppUser.copyWith clears optional numbers when clear flags are true', () {
      const user = AppUser(
        uid: 'u_clear',
        displayName: 'Clear Test',
        shortCode: 'HM1234',
        phoneNormalized: '01711223344',
        bkashNumber: '01811223344',
        nagadNumber: '01911223344',
        onboardingCompleted: true,
      );

      final cleared = user.copyWith(
        clearPhone: true,
        clearBkash: true,
        clearNagad: true,
      );

      expect(cleared.phoneNormalized, isNull);
      expect(cleared.bkashNumber, isNull);
      expect(cleared.nagadNumber, isNull);
      expect(cleared.onboardingCompleted, isTrue);

      final unchanged = user.copyWith(displayName: 'Renamed');
      expect(unchanged.phoneNormalized, '01711223344');
      expect(unchanged.bkashNumber, '01811223344');
      expect(unchanged.nagadNumber, '01911223344');
      expect(unchanged.onboardingCompleted, isTrue);
    });

    testWidgets(
      'preserves onboardingCompleted when saving Edit Profile and supports clearing optional numbers',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.updateProfile(
          HostelSeedData.demoUser.copyWith(
            phoneNormalized: '01711001100',
            bkashNumber: '01722002200',
            nagadNumber: '01733003300',
            onboardingCompleted: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open Edit Profile sheet and clear all optional numbers.
        final editButton = find.text('Edit Profile & Payment Numbers');
        await tester.ensureVisible(editButton);
        await tester.pumpAndSettle();
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Display Name'),
          'Iftekhar Updated',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'BD Phone Number'),
          '',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt bKash Number'),
          '',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Receipt Nagad Number'),
          '',
        );

        final saveButton = find.text('Save Profile');
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        final saved = store.currentUserSync!;
        expect(saved.displayName, 'Iftekhar Updated');
        expect(saved.onboardingCompleted, isTrue);
        expect(saved.phoneNormalized, isNull);
        expect(saved.bkashNumber, isNull);
        expect(saved.nagadNumber, isNull);
      },
    );

    testWidgets(
      'rejects invalid BD phone input instead of silently erasing saved number',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.updateProfile(
          HostelSeedData.demoUser.copyWith(
            phoneNormalized: '01711001100',
            onboardingCompleted: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final editButton = find.text('Edit Profile & Payment Numbers');
        await tester.ensureVisible(editButton);
        await tester.pumpAndSettle();
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'BD Phone Number'),
          '12345',
        );
        final saveButton = find.text('Save Profile');
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(
          find.text('Enter a valid BD phone number (01XXXXXXXXX)'),
          findsOneWidget,
        );
        expect(store.currentUserSync?.phoneNormalized, '01711001100');
        expect(store.currentUserSync?.onboardingCompleted, isTrue);
      },
    );

    testWidgets(
      'removes dev surfaces, keeps single SwitchListTile, and updates setup label',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SwitchListTile), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('send_test_notification_tile')),
          findsNothing,
        );
        expect(find.text('Send Test Notification'), findsNothing);
        expect(find.textContaining('Neon'), findsNothing);
        expect(find.textContaining('Active Mode:'), findsNothing);
        expect(find.textContaining('Build 8'), findsNothing);
        expect(find.text('Re-run Setup Wizard'), findsNothing);
        expect(find.text('Update Wallet & Budget Setup'), findsOneWidget);
      },
    );

    testWidgets(
      'opens enlarged QR pass modal sheet and Default Wallet picker sheet',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Inline thumbnail QR is present immediately.
        expect(find.byType(QrImageView), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('profile_qr_thumbnail')),
        );
        await tester.pumpAndSettle();

        // Enlarged modal QR sheet renders a second QrImageView + Copy/Scan actions.
        expect(find.byType(QrImageView), findsNWidgets(2));
        expect(
          find.text('Ask a roommate to scan this code to link 1-on-1'),
          findsOneWidget,
        );
        // Close QR modal sheet.
        Navigator.of(
          tester.element(find.text('Copy Code')),
        ).pop();
        await tester.pumpAndSettle();

        // Open Default Wallet picker and pick bKash.
        final walletTile = find.byKey(
          const ValueKey<String>('profile_default_wallet_tile'),
        );
        await tester.ensureVisible(walletTile);
        await tester.pumpAndSettle();
        await tester.tap(walletTile);
        await tester.pumpAndSettle();

        final bkashOption = find.byKey(
          const ValueKey<String>('default_wallet_wallet_bkash'),
        );
        expect(bkashOption, findsOneWidget);
        await tester.tap(bkashOption);
        await tester.pumpAndSettle();

        expect(store.currentUserSync?.defaultWalletId, 'wallet_bkash');
      },
    );

    testWidgets(
      'renders cleanly with zero overflow at 320x640, 360x800, and 840x900 in Light & Dark',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = InMemoryHostelStore();
        final sizes = <Size>[
          const Size(320, 640),
          const Size(360, 800),
          const Size(840, 900),
        ];

        for (final size in sizes) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  inMemoryStoreProvider.overrideWithValue(store),
                ],
                child: MaterialApp(
                  key: ValueKey<String>(
                    'profile_${theme.brightness.name}_${size.width.toInt()}',
                  ),
                  theme: theme,
                  home: const MediaQuery(
                    data: MediaQueryData(disableAnimations: true),
                    child: ProfileSettingsScreen(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Unexpected error/overflow at ${size.width}x${size.height} (${theme.brightness.name})',
            );
            expect(find.byType(SwitchListTile), findsOneWidget);
          }
        }
      },
    );
  });

  group('M5B Remediation Regressions', () {
    testWidgets(
      'manual sync toast reflects SyncState.synced, offlinePending, error, and AsyncError honestly',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        final statusController =
            StreamController<SyncStatusSnapshot>.broadcast();
        addTearDown(statusController.close);

        Future<void> pumpWithLiveSync() async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appEnvironmentProvider.overrideWithValue(
                  const AppEnvironment(
                    backendMode: BackendMode.neonLive,
                    isFirebaseInitialized: false,
                    isNeonConfigured: true,
                  ),
                ),
                inMemoryStoreProvider.overrideWithValue(store),
                currentUserProvider.overrideWith(
                  (_) => Stream<AppUser?>.value(
                    HostelSeedData.demoUser.copyWith(
                      onboardingCompleted: true,
                    ),
                  ),
                ),
                syncStatusProvider.overrideWith((_) => statusController.stream),
                syncRefreshProvider.overrideWithValue(() async {}),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const ProfileSettingsScreen(),
              ),
            ),
          );
          await tester.pump();
        }

        await pumpWithLiveSync();

        // SyncState.synced
        statusController.add(
          const SyncStatusSnapshot(state: SyncState.synced),
        );
        await tester.pumpAndSettle();
        final syncTile = find.byKey(
          const ValueKey<String>('profile_sync_status_tile'),
        );
        await tester.ensureVisible(syncTile);
        await tester.tap(syncTile);
        await tester.pumpAndSettle();
        expect(find.text('All changes synced'), findsOneWidget);

        // SyncState.offlinePending (plural & singular)
        statusController.add(
          const SyncStatusSnapshot(
            state: SyncState.offlinePending,
            pendingMutations: 1,
          ),
        );
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(tester.element(syncTile)).clearSnackBars();
        await tester.tap(syncTile);
        await tester.pumpAndSettle();
        expect(find.text('Offline · 1 pending change'), findsWidgets);

        statusController.add(
          const SyncStatusSnapshot(
            state: SyncState.offlinePending,
            pendingMutations: 3,
          ),
        );
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(tester.element(syncTile)).clearSnackBars();
        await tester.tap(syncTile);
        await tester.pumpAndSettle();
        expect(find.text('Offline · 3 pending changes'), findsWidgets);

        // SyncState.error must NOT claim 'All changes synced'
        statusController.add(
          const SyncStatusSnapshot(
            state: SyncState.error,
            errorMessage: 'HTTP 500 internal postgres error',
          ),
        );
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(tester.element(syncTile)).clearSnackBars();
        await tester.tap(syncTile);
        await tester.pumpAndSettle();
        expect(
          find.text('Could not sync right now. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('All changes synced'), findsNothing);
        expect(find.textContaining('postgres'), findsNothing);

        // Stream AsyncError must NOT show 'Up to date'
        statusController.addError(Exception('stream failed'));
        await tester.pumpAndSettle();
        expect(find.text('Up to date'), findsNothing);
        expect(
          find.text('Could not check status · Tap to retry'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(tester.element(syncTile)).clearSnackBars();
        await tester.tap(syncTile);
        await tester.pumpAndSettle();
        expect(
          find.text('Could not check backup status. Please try again.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders emoji display name safely in _UserAvatar without UTF-16 crash',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.updateProfile(
          HostelSeedData.demoUser.copyWith(
            displayName: '😎 Hostel',
            onboardingCompleted: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('😎H'), findsOneWidget);
      },
    );

    testWidgets(
      'disables Reminder Time tap when reminder is paused',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.updateProfile(
          HostelSeedData.demoUser.copyWith(
            nightlyReminderEnabled: false,
            onboardingCompleted: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final reminderTile = find.byKey(
          const ValueKey<String>('profile_reminder_time_tile'),
        );
        await tester.ensureVisible(reminderTile);
        await tester.tap(reminderTile, warnIfMissed: false);
        await tester.pumpAndSettle();

        expect(find.byType(TimePickerDialog), findsNothing);
      },
    );

    testWidgets(
      'tightened BD phone validator rejects noise & invalid prefixes and accepts valid formats',
      (WidgetTester tester) async {
        final store = InMemoryHostelStore();
        await store.updateProfile(
          HostelSeedData.demoUser.copyWith(
            phoneNormalized: '01711001100',
            onboardingCompleted: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ProfileSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final editButton = find.text('Edit Profile & Payment Numbers');
        await tester.ensureVisible(editButton);
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        final phoneField = find.widgetWithText(
          TextFormField,
          'BD Phone Number',
        );
        final saveButton = find.text('Save Profile');

        for (final bad in <String>['abc01711223344xyz', '01211223344', '+01711223344']) {
          await tester.enterText(phoneField, bad);
          await tester.ensureVisible(saveButton);
          await tester.tap(saveButton);
          await tester.pumpAndSettle();
          expect(
            find.text('Enter a valid BD phone number (01XXXXXXXXX)'),
            findsOneWidget,
            reason: 'Expected "$bad" to be rejected',
          );
          expect(store.currentUserSync?.phoneNormalized, '01711001100');
        }

        for (final good in <String>[
          '+8801711223344',
          '8801711223344',
          '01711-223344',
          '01711 223 344',
        ]) {
          await tester.enterText(phoneField, good);
          await tester.ensureVisible(saveButton);
          await tester.tap(saveButton);
          await tester.pumpAndSettle();
          expect(
            store.currentUserSync?.phoneNormalized,
            '01711223344',
            reason: 'Expected "$good" to normalize to 01711223344',
          );

          // Re-open for the next valid input check.
          if (good != '01711 223 344') {
            await tester.ensureVisible(editButton);
            await tester.tap(editButton);
            await tester.pumpAndSettle();
          }
        }
      },
    );

    testWidgets(
      'AuthScreen survives rapid login <-> register (16ms) and optional toggle (6x @ 30ms) with zero duplicate key errors',
      (WidgetTester tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        try {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                initialAuthIntroStateProvider.overrideWithValue(
                  const AuthIntroState(hasSeenIntro: true),
                ),
                inMemoryStoreProvider.overrideWithValue(InMemoryHostelStore()),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const AuthScreen(initialStage: AuthFlowStage.login),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Rapid login -> register -> login -> register at 16ms intervals.
          final toRegister1 = tester.widget<InkWell>(
            find.byKey(const ValueKey<String>('auth_switch_to_register_btn')),
          );
          toRegister1.onTap!();
          await tester.pump(const Duration(milliseconds: 16));

          final toLogin1 = tester.widget<InkWell>(
            find.byKey(const ValueKey<String>('auth_switch_to_login_btn')),
          );
          toLogin1.onTap!();
          await tester.pump(const Duration(milliseconds: 16));

          final toRegister2 = tester.widget<InkWell>(
            find.byKey(const ValueKey<String>('auth_switch_to_register_btn')),
          );
          toRegister2.onTap!();
          await tester.pump(const Duration(milliseconds: 16));

          final toLogin2 = tester.widget<InkWell>(
            find.byKey(const ValueKey<String>('auth_switch_to_login_btn')),
          );
          toLogin2.onTap!();
          await tester.pump(const Duration(milliseconds: 16));

          final toRegister3 = tester.widget<InkWell>(
            find.byKey(const ValueKey<String>('auth_switch_to_register_btn')),
          );
          toRegister3.onTap!();
          await tester.pumpAndSettle();

          // Rapid optional numbers toggle 6x @ 30ms.
          final optBtn = find.byKey(
            const ValueKey<String>('auth_toggle_optional_numbers_btn'),
          );
          for (var i = 0; i < 6; i++) {
            final widget = tester.widget<FilledButton>(optBtn);
            widget.onPressed!();
            await tester.pump(const Duration(milliseconds: 30));
          }
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'AuthScreen sanitizes arbitrary DB/IP errors on both Google & Email sign-in',
      (WidgetTester tester) async {
        final fakeAuth = _ThrowingAuthRepository(
          Exception(
            'Connection reset by peer during postgres query 10.0.0.5:5432',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initialAuthIntroStateProvider.overrideWithValue(
                const AuthIntroState(hasSeenIntro: true),
              ),
              authRepositoryProvider.overrideWithValue(fakeAuth),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AuthScreen(initialStage: AuthFlowStage.login),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Google error
        final googleBtn = find.text('Continue with Google');
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('postgres'), findsNothing);
        expect(find.textContaining('10.0.0.5'), findsNothing);
        expect(
          find.text('Unable to sign in with Google. Please try again.'),
          findsOneWidget,
        );

        // Email error
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'student@hostel.edu.bd',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'secret123',
        );
        final emailBtn = find.text('Sign in with Email');
        await tester.ensureVisible(emailBtn);
        await tester.tap(emailBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('postgres'), findsNothing);
        expect(find.textContaining('10.0.0.5'), findsNothing);
        expect(
          find.text(
            'Could not sign in. Please check your details and try again.',
          ),
          findsOneWidget,
        );

        // Allowlisted message maps to safe copy without leaking extra text
        fakeAuth.errorToThrow = Exception(
          'Invalid email or password postgres 10.0.0.5',
        );
        await tester.tap(emailBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('postgres'), findsNothing);
        expect(find.textContaining('10.0.0.5'), findsNothing);
        expect(
          find.text('Incorrect email or password. Please try again.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'QrScanScreen sanitizes raw link errors and displays Profile & Settings copy',
      (WidgetTester tester) async {
        final fakeContacts = _ThrowingContactRepository(
          Exception('NeonApiException: HTTP 500 internal postgres error'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              contactRepositoryProvider.overrideWithValue(fakeContacts),
            ],
            child: const MaterialApp(
              home: QrScanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Hostel ID & Settings'), findsNothing);
        expect(find.textContaining('Profile & Settings'), findsOneWidget);

        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'HM305A');
        final linkBtn = find.text('Find & Link Roommate');
        await tester.ensureVisible(linkBtn);
        await tester.pumpAndSettle();
        await tester.tap(linkBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('NeonApiException'), findsNothing);
        expect(find.textContaining('postgres'), findsNothing);
        expect(
          find.text('Could not link roommate. Please try again.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AboutScreen sanitizes non-AppUpdateException errors and preserves AppUpdateException copy',
      (WidgetTester tester) async {
        final fakeService = _ThrowingUpdateService(
          Exception('NeonApiException: HTTP 500 internal postgres error'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appUpdateServiceProvider.overrideWithValue(fakeService),
            ],
            child: const MaterialApp(
              home: AboutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkBtn = find.text('Check for Updates');
        await tester.tap(checkBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('NeonApiException'), findsNothing);
        expect(find.textContaining('postgres'), findsNothing);
        expect(
          find.text('Could not check for updates. Please try again.'),
          findsOneWidget,
        );

        fakeService.errorToThrow = const AppUpdateException(
          'Could not reach GitHub Releases. Please check your internet connection.',
        );
        await tester.tap(checkBtn);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Could not reach GitHub Releases. Please check your internet connection.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}

class _ThrowingAuthRepository implements AuthRepository {
  _ThrowingAuthRepository(this.errorToThrow);

  Object errorToThrow;

  @override
  AppUser? get currentUserSync => null;

  @override
  Stream<AppUser?> watchCurrentUser() => const Stream<AppUser?>.empty();

  @override
  Future<AppUser> signInWithGoogle() async => throw errorToThrow;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      throw errorToThrow;

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) async =>
      throw errorToThrow;

  @override
  Future<void> updateProfile(AppUser updatedUser) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() async {}
}

class _ThrowingContactRepository implements ContactRepository {
  _ThrowingContactRepository(this.errorToThrow);

  final Object errorToThrow;

  @override
  Stream<List<ContactPerson>> watchContacts(String uid) =>
      const Stream<List<ContactPerson>>.empty();

  @override
  Future<ContactPerson> addOfflineContact({
    required String uid,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? roleTag,
    bool isPinned = false,
  }) async =>
      throw errorToThrow;

  @override
  Future<AppUser?> lookupAppUserByCodeOrPhone(String query) async =>
      throw errorToThrow;

  @override
  Future<ContactPerson> linkAppUserContact({
    required AppUser currentUser,
    required AppUser targetUser,
    bool isPinned = true,
    String? roleTag,
  }) async =>
      throw errorToThrow;

  @override
  Future<void> togglePin({
    required String uid,
    required String contactId,
    required bool isPinned,
  }) async {}

  @override
  Future<ContactPerson> updateContact({
    required String uid,
    required String contactId,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? nagadNumber,
    String? roleTag,
    bool? isPinned,
  }) async =>
      throw errorToThrow;

  @override
  Future<void> deleteContact({
    required String uid,
    required String contactId,
  }) async =>
      throw errorToThrow;
}

class _ThrowingUpdateService extends AppUpdateService {
  _ThrowingUpdateService(this.errorToThrow);

  Object errorToThrow;

  @override
  Future<UpdateCheckResult> checkForUpdate({String? currentVersion}) async =>
      throw errorToThrow;
}
