/// Controls whether HisabMate runs against the instant Hostel Demo/In-Memory
/// backend or live Firebase Auth + Cloud Firestore.
///
/// Why this exists:
/// Downstream agents (Carbon / Neon) and hostel contributors can run, test,
/// and verify every screen immediately without needing `google-services.json`
/// or `firebase_options.dart` first. Once Firebase credentials are added,
/// switching `BackendMode.firebaseLive` activates full two-way cloud sync.
enum BackendMode {
  /// Seeded 6-roommate hostel state (in-memory streams, instant offline testing).
  mockDemo,

  /// Live Firebase Auth + Cloud Firestore (100% Spark Free Tier compatible).
  firebaseLive,
}

class AppEnvironment {
  const AppEnvironment({
    required this.backendMode,
    required this.isFirebaseInitialized,
  });

  final BackendMode backendMode;
  final bool isFirebaseInitialized;

  bool get isDemoMode => backendMode == BackendMode.mockDemo;
}
