import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../data/providers/repository_providers.dart';
import '../../domain/models/app_user.dart';

/// Offline-first local reminder service for HisabMate's Nightly 10:00 PM
/// anti-forgetting ping ("Forgot any ৳40/৳50 today?").
///
/// Wraps [FlutterLocalNotificationsPlugin] and `timezone` with defensive error
/// handling so headless widget tests and unsupported platforms never crash.
class ReminderService {
  ReminderService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int nightlyReminderId = 1001;
  static const int defaultHour = 22;
  static const int defaultMinute = 0;

  static const String androidChannelId = 'hisabmate_nightly_reminder';
  static const String androidChannelName = 'Nightly Hostel Reminder';
  static const String androidChannelDescription =
      'Daily reminder to quick-log small hostel loans and expenses.';

  static const String reminderTitle = 'Forgot any ৳40/৳50 today?';
  static const String reminderBody =
      'Tap to quick-log hostel tea, rickshaw, or friend loans in 2 seconds.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _timeZonesInitialized = false;
  bool _pluginInitialized = false;
  Future<void>? _initInFlight;
  int _syncGeneration = 0;
  int _syncInvocationCount = 0;

  String? _lastSyncedUid;
  bool? _lastSyncedEnabled;
  int? _lastSyncedHour;
  int? _lastSyncedMinute;

  String? get lastSyncedUid => _lastSyncedUid;
  bool? get lastSyncedEnabled => _lastSyncedEnabled;
  int? get lastSyncedHour => _lastSyncedHour;
  int? get lastSyncedMinute => _lastSyncedMinute;

  @visibleForTesting
  int get syncInvocationCount => _syncInvocationCount;

  /// Ensures timezone database is initialized once per process and binds
  /// [tz.local] to the device's local timezone offset (preferring `Asia/Dhaka`
  /// for UTC+6) instead of leaving it at `Etc/UTC`.
  void ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    tz_data.initializeTimeZones();
    tz.setLocalLocation(resolveLocationFor(DateTime.now()));
    _timeZonesInitialized = true;
  }

  /// Resolves the best matching IANA [tz.Location] for [localNow].
  @visibleForTesting
  tz.Location resolveLocationFor(DateTime localNow) {
    return resolveLocationForOffset(
      localNow.timeZoneOffset,
      targetName: localNow.timeZoneName,
    );
  }

  /// Resolves the best matching IANA [tz.Location] for [targetOffset].
  @visibleForTesting
  tz.Location resolveLocationForOffset(
    Duration targetOffset, {
    String? targetName,
  }) {
    final locations = tz.timeZoneDatabase.locations;

    if (targetOffset == const Duration(hours: 6) &&
        locations.containsKey('Asia/Dhaka')) {
      return locations['Asia/Dhaka']!;
    }

    tz.Location? firstOffsetMatch;
    for (final location in locations.values) {
      final zone = location.currentTimeZone;
      if (zone.offset == targetOffset) {
        if (targetName != null && zone.abbreviation == targetName) {
          return location;
        }
        firstOffsetMatch ??= location;
      }
    }

    return firstOffsetMatch ?? tz.UTC;
  }

  /// Computes the next local [tz.TZDateTime] occurrence for [hour]:[minute].
  tz.TZDateTime computeNextScheduleDate({
    required int hour,
    required int minute,
    tz.TZDateTime? now,
  }) {
    ensureTimeZonesInitialized();
    final reference = now ?? tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      reference.year,
      reference.month,
      reference.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(reference)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// Initializes the underlying local notifications plugin safely.
  Future<void> ensureInitialized() async {
    ensureTimeZonesInitialized();
    if (_pluginInitialized) return;
    final inFlight = _initInFlight;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _performInitialize();
    _initInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_initInFlight, future)) {
        _initInFlight = null;
      }
    }
  }

  Future<void> _performInitialize() async {
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_wallet'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
        linux: LinuxInitializationSettings(
          defaultActionName: 'Open HisabMate',
        ),
      );
      await _plugin.initialize(settings: settings);
      _pluginInitialized = true;
    } on MissingPluginException {
      // Headless tests or environments without native plugin registration.
    } on UnimplementedError {
      // Unsupported target platform implementation.
    } catch (_) {
      // Never block UI or settings flow if notification init fails.
    }
  }

  /// Checks and requests OS notification permissions cleanly on Android 13+/iOS/macOS.
  Future<bool> requestPermissions() async {
    await ensureInitialized();
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl == null) return false;
        final alreadyEnabled = await androidImpl.areNotificationsEnabled();
        if (alreadyEnabled == true) return true;
        await androidImpl.requestNotificationsPermission();
        return (await androidImpl.areNotificationsEnabled()) ?? false;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final iosImpl = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return (await iosImpl?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            false;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
        final macImpl = _plugin.resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin>();
        return (await macImpl?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            false;
      }
      return true;
    } on MissingPluginException {
      return true;
    } on UnimplementedError {
      return true;
    } catch (_) {
      return false;
    }
  }

  static const NotificationDetails _defaultDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      androidChannelId,
      androidChannelName,
      channelDescription: androidChannelDescription,
      icon: 'ic_stat_wallet',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
  );

  /// Fires an immediate test notification after verifying OS permission.
  Future<bool> sendTestNotification() async {
    final granted = await requestPermissions();
    if (!granted) return false;
    try {
      await _plugin.show(
        id: 1002,
        title: 'HisabMate Reminder Active!',
        body:
            'Nightly check-ins will remind you to log ৳40/৳50 hostel loans.',
        notificationDetails: _defaultDetails,
        payload: 'test_ping',
      );
      return true;
    } on MissingPluginException {
      return true;
    } on UnimplementedError {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Schedules the recurring daily local notification at [hour]:[minute].
  Future<void> scheduleNightlyReminder({
    int hour = defaultHour,
    int minute = defaultMinute,
  }) async {
    final myGeneration = ++_syncGeneration;
    _lastSyncedEnabled = true;
    _lastSyncedHour = hour;
    _lastSyncedMinute = minute;

    await requestPermissions();
    if (_syncGeneration != myGeneration) return;

    final scheduledDate = computeNextScheduleDate(hour: hour, minute: minute);

    try {
      await _plugin.cancel(id: nightlyReminderId);
      if (_syncGeneration != myGeneration) return;

      await _plugin.zonedSchedule(
        id: nightlyReminderId,
        scheduledDate: scheduledDate,
        notificationDetails: _defaultDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: reminderTitle,
        body: reminderBody,
        payload: 'nightly_quick_log',
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    } on UnimplementedError {
      // Safe no-op on platforms without zonedSchedule support.
    } catch (_) {
      // Guard platform/permission failures gracefully.
    }
  }

  /// Cancels the recurring nightly reminder notification.
  Future<void> cancelNightlyReminder() async {
    final myGeneration = ++_syncGeneration;
    _lastSyncedEnabled = false;
    try {
      await _plugin.cancel(id: nightlyReminderId);
      if (_syncGeneration != myGeneration) return;
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    } on UnimplementedError {
      // Safe no-op on unsupported platforms.
    } catch (_) {
      // Guard platform failures gracefully.
    }
  }

  /// Clears cached session identity so sign-out / account switches re-sync cleanly.
  void clearSyncedSession() {
    _lastSyncedUid = null;
    _syncGeneration++;
  }

  /// Synchronizes scheduled notifications with the user's persisted preferences.
  Future<void> syncWithUser(AppUser user, {bool force = false}) async {
    if (!force &&
        _lastSyncedUid == user.uid &&
        _lastSyncedEnabled == user.nightlyReminderEnabled &&
        _lastSyncedHour == user.nightlyReminderHour &&
        _lastSyncedMinute == user.nightlyReminderMinute) {
      return;
    }

    _syncInvocationCount++;
    _lastSyncedUid = user.uid;
    _lastSyncedEnabled = user.nightlyReminderEnabled;
    _lastSyncedHour = user.nightlyReminderHour;
    _lastSyncedMinute = user.nightlyReminderMinute;

    if (user.nightlyReminderEnabled) {
      await scheduleNightlyReminder(
        hour: user.nightlyReminderHour,
        minute: user.nightlyReminderMinute,
      );
    } else {
      await cancelNightlyReminder();
    }
  }
}

final reminderServiceProvider = Provider<ReminderService>((ref) {
  return ReminderService();
});

final reminderStartupSyncProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<AppUser?>>(
    currentUserProvider,
    (_, next) {
      final reminder = ref.read(reminderServiceProvider);
      switch (next) {
        case AsyncData(:final value) when value != null:
          unawaited(reminder.syncWithUser(value));
        case AsyncData(:final value) when value == null:
          reminder.clearSyncedSession();
          unawaited(reminder.cancelNightlyReminder());
        default:
          break;
      }
    },
    fireImmediately: true,
  );
});
