/// Single-source build & branding metadata injected at release build time via
/// `--dart-define=APP_VERSION=...` and `--dart-define=APP_BUILD_NUMBER=...`.
class AppBuildInfo {
  const AppBuildInfo._();

  static const String appName = 'HisabMate';
  static const String tagline =
      'Hostel 1-on-1 Khata, Multi-Wallet & Budget Tracker';
  static const String packageId = 'com.iftekhar.hisabmate';

  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.4.0',
  );

  static const int buildNumber = int.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: 6,
  );

  static const String githubRepo = 'iftekhar-codemaster/budget';
  static const String githubRepoUrl =
      'https://github.com/iftekhar-codemaster/budget';
  static const String releasesUrl =
      'https://github.com/iftekhar-codemaster/budget/releases';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/iftekhar-codemaster/budget/releases/latest';
  static const String termsUrl =
      'https://github.com/iftekhar-codemaster/budget/blob/main/TERMS_AND_CONDITIONS.md';
  static const String privacyUrl =
      'https://github.com/iftekhar-codemaster/budget/blob/main/PRIVACY_POLICY.md';

  static String get displayVersion => 'v$version (Build $buildNumber)';
}
