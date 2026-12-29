/// Pure-Dart immutable user profile & hostel settings (zero codegen required).
class AppUser {
  const AppUser({
    required this.uid,
    required this.displayName,
    required this.shortCode,
    this.email,
    this.phoneNormalized,
    this.bkashNumber,
    this.nagadNumber,
    this.photoUrl,
    this.budgetCycleStartDay = 1,
    this.defaultWalletId = 'wallet_cash',
    this.nightlyReminderEnabled = true,
    this.nightlyReminderHour = 22,
    this.nightlyReminderMinute = 0,
    this.onboardingCompleted = false,
  });

  final String uid;
  final String displayName;

  /// Unique 6-char Hostel ID (e.g., `HM7K4P`) for instant 1-on-1 friend linking.
  final String shortCode;
  final String? email;
  final String? phoneNormalized;

  /// Optional bKash number included on WhatsApp/Messenger settle-up receipts.
  final String? bkashNumber;
  final String? nagadNumber;
  final String? photoUrl;

  /// Day of month (1..28) when monthly hostel budget cycle resets.
  final int budgetCycleStartDay;
  final String defaultWalletId;
  final bool nightlyReminderEnabled;
  final int nightlyReminderHour;
  final int nightlyReminderMinute;

  /// Whether the user has completed the First-Time Setup Wizard.
  final bool onboardingCompleted;

  AppUser copyWith({
    String? displayName,
    String? shortCode,
    String? email,
    String? phoneNormalized,
    bool clearPhone = false,
    String? bkashNumber,
    bool clearBkash = false,
    String? nagadNumber,
    bool clearNagad = false,
    String? photoUrl,
    int? budgetCycleStartDay,
    String? defaultWalletId,
    bool? nightlyReminderEnabled,
    int? nightlyReminderHour,
    int? nightlyReminderMinute,
    bool? onboardingCompleted,
  }) {
    return AppUser(
      uid: uid,
      displayName: displayName ?? this.displayName,
      shortCode: shortCode ?? this.shortCode,
      email: email ?? this.email,
      phoneNormalized:
          clearPhone ? null : (phoneNormalized ?? this.phoneNormalized),
      bkashNumber: clearBkash ? null : (bkashNumber ?? this.bkashNumber),
      nagadNumber: clearNagad ? null : (nagadNumber ?? this.nagadNumber),
      photoUrl: photoUrl ?? this.photoUrl,
      budgetCycleStartDay: budgetCycleStartDay ?? this.budgetCycleStartDay,
      defaultWalletId: defaultWalletId ?? this.defaultWalletId,
      nightlyReminderEnabled:
          nightlyReminderEnabled ?? this.nightlyReminderEnabled,
      nightlyReminderHour: nightlyReminderHour ?? this.nightlyReminderHour,
      nightlyReminderMinute:
          nightlyReminderMinute ?? this.nightlyReminderMinute,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  /// Public-safe map written to `/user_directory/{uid}`.
  Map<String, dynamic> toDirectoryMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'shortCode': shortCode,
      'phoneNormalized': phoneNormalized,
      'bkashNumber': bkashNumber,
      'nagadNumber': nagadNumber,
      'photoUrl': photoUrl,
    };
  }

  /// Private settings map written to `/users/{uid}`.
  Map<String, dynamic> toPrivateSettingsMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'shortCode': shortCode,
      'email': email,
      'phoneNormalized': phoneNormalized,
      'bkashNumber': bkashNumber,
      'nagadNumber': nagadNumber,
      'photoUrl': photoUrl,
      'budgetCycleStartDay': budgetCycleStartDay,
      'defaultWalletId': defaultWalletId,
      'nightlyReminderEnabled': nightlyReminderEnabled,
      'nightlyReminderHour': nightlyReminderHour,
      'nightlyReminderMinute': nightlyReminderMinute,
      'onboardingCompleted': onboardingCompleted,
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      uid: map['uid'] as String,
      displayName: (map['displayName'] as String?) ?? 'Hostel Mate',
      shortCode: (map['shortCode'] as String?) ?? 'HM0000',
      email: map['email'] as String?,
      phoneNormalized: map['phoneNormalized'] as String?,
      bkashNumber: map['bkashNumber'] as String?,
      nagadNumber: map['nagadNumber'] as String?,
      photoUrl: map['photoUrl'] as String?,
      budgetCycleStartDay: (map['budgetCycleStartDay'] as num?)?.toInt() ?? 1,
      defaultWalletId: (map['defaultWalletId'] as String?) ?? 'wallet_cash',
      nightlyReminderEnabled: (map['nightlyReminderEnabled'] as bool?) ?? true,
      nightlyReminderHour: (map['nightlyReminderHour'] as num?)?.toInt() ?? 22,
      nightlyReminderMinute:
          (map['nightlyReminderMinute'] as num?)?.toInt() ?? 0,
      onboardingCompleted: (map['onboardingCompleted'] as bool?) ?? false,
    );
  }
}
