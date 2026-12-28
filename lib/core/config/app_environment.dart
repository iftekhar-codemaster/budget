/// Controls whether HisabMate runs against the instant Hostel Demo/In-Memory
/// backend, live Neon Postgres + Neon Auth, or live Firebase Auth + Firestore.
enum BackendMode {
  /// Seeded 6-roommate hostel state (in-memory streams, instant offline testing).
  mockDemo,

  /// Legacy Firebase Auth + Cloud Firestore mode.
  firebaseLive,

  /// Production Neon Auth (Better Auth) + Neon Postgres Function API.
  neonLive,
}

class AppEnvironment {
  const AppEnvironment({
    required this.backendMode,
    required this.isFirebaseInitialized,
    this.isNeonConfigured = false,
  });

  final BackendMode backendMode;
  final bool isFirebaseInitialized;
  final bool isNeonConfigured;

  bool get isDemoMode => backendMode == BackendMode.mockDemo;

  bool get isLiveMode => backendMode != BackendMode.mockDemo;

  bool get isNeonLive => backendMode == BackendMode.neonLive && isNeonConfigured;
}
