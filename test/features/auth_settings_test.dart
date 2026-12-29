import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/notifications/reminder_service.dart';
import 'package:hisab_mate/core/utils/id_generator.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/features/auth/presentation/profile_settings_screen.dart';
import 'package:hisab_mate/features/auth/presentation/qr_scan_screen.dart';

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
}
