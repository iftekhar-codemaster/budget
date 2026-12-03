import 'dart:math';

/// Deterministic & collision-safe ID helpers for offline-first Firestore usage.
class IdGenerator {
  const IdGenerator._();

  static const String _shortCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final Random _random = Random.secure();

  /// Deterministic connection ID between two Firebase UIDs so two roommates
  /// linking each other never create duplicate connection documents.
  static String connectionIdFor(String uidA, String uidB) {
    if (uidA == uidB) {
      throw ArgumentError('Cannot create a 1-on-1 connection with the same UID.');
    }
    final sorted = [uidA, uidB]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  /// Generates a human-friendly 6-character Hostel ID like `HM7K4P`
  /// (excludes ambiguous characters 0/O and 1/I).
  static String generateShortCode({String prefix = 'HM'}) {
    final buffer = StringBuffer(prefix);
    for (var i = 0; i < 4; i++) {
      buffer.write(_shortCodeAlphabet[_random.nextInt(_shortCodeAlphabet.length)]);
    }
    return buffer.toString();
  }

  /// Normalizes Bangladeshi phone numbers so `01712-345678`, `+8801712345678`,
  /// and `8801712345678` all normalize to `01712345678` for contact matching.
  static String? normalizeBdPhone(String? rawPhone) {
    if (rawPhone == null) return null;
    final digitsOnly = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return null;
    if (digitsOnly.startsWith('880') && digitsOnly.length == 13) {
      return digitsOnly.substring(2);
    }
    if (digitsOnly.startsWith('01') && digitsOnly.length == 11) {
      return digitsOnly;
    }
    return digitsOnly;
  }

  /// Builds the QR payload URI for 1-on-1 friend linking.
  static String buildConnectQrPayload({
    required String uid,
    required String shortCode,
    required String displayName,
  }) {
    final encodedName = Uri.encodeComponent(displayName);
    return 'hisabmate://connect?uid=$uid&code=$shortCode&name=$encodedName';
  }
}
