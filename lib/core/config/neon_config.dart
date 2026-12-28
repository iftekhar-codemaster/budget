/// Public, non-secret Neon endpoints used by the Flutter client.
///
/// Zero secrets (`DATABASE_URL`, `NEON_API_KEY`, passwords, or tokens) ever
/// live in the mobile app. All API calls authenticate with per-user EdDSA JWTs
/// issued by Neon Auth (`GET /token`).
class NeonConfig {
  const NeonConfig._();

  static const String authBaseUrl = String.fromEnvironment(
    'NEON_AUTH_BASE_URL',
    defaultValue:
        'https://ep-divine-band-bryddyz2.neonauth.c-6.ap-southeast-1.aws.neon.tech/neondb/auth',
  );

  static const String apiBaseUrl = String.fromEnvironment(
    'HISABMATE_API_URL',
    defaultValue:
        'https://br-old-surf-br2neosr-api.compute.c-6.ap-southeast-1.aws.neon.tech',
  );

  static const String authOrigin = String.fromEnvironment(
    'NEON_AUTH_ORIGIN',
    defaultValue:
        'https://br-old-surf-br2neosr-api.compute.c-6.ap-southeast-1.aws.neon.tech',
  );

  static const bool forceDemo = bool.fromEnvironment(
    'FORCE_DEMO',
    defaultValue: false,
  );

  static bool get isConfigured =>
      authBaseUrl.isNotEmpty && apiBaseUrl.isNotEmpty && authOrigin.isNotEmpty;
}
