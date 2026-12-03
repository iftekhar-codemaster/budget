/// Exact integer monetary utility for Bangladeshi Taka (BDT / ৳).
///
/// INVARIANT FOR ALL AGENTS (Carbon / Neon / Self):
/// Never store money as `double` in models or Firestore.
/// Always store money as integer `paisa` (`1 Tk = 100 paisa`).
/// Examples:
/// - ৳40     -> `4000` paisa
/// - ৳50     -> `5000` paisa
/// - ৳18.50  -> `1850` paisa (e.g., bKash Cash-Out fee for ৳1,000)
class Money {
  const Money._();

  static const int paisaPerTaka = 100;
  static const String currencySymbol = '৳';

  /// Converts whole Taka (e.g., `50`) to integer paisa (`5000`).
  static int fromTaka(int taka) => taka * paisaPerTaka;

  /// Converts a user-entered decimal Taka amount (e.g., `18.5`) safely to integer paisa (`1850`).
  static int fromDecimalTaka(num taka) => (taka * paisaPerTaka).round();

  /// Parses user text input like `"50"`, `"18.50"`, `"৳ 40"` into integer paisa.
  /// Returns `null` if invalid or negative.
  static int? tryParseInputToPaisa(String raw) {
    final cleaned = raw
        .replaceAll(currencySymbol, '')
        .replaceAll('Tk', '')
        .replaceAll('tk', '')
        .replaceAll('BDT', '')
        .replaceAll(',', '')
        .trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < 0) {
      return null;
    }
    return (parsed * paisaPerTaka).round();
  }

  /// Converts integer paisa back to decimal Taka for display/charting only.
  static double toDecimalTaka(int paisa) => paisa / paisaPerTaka;

  /// Formats integer paisa as crisp BDT text:
  /// - `5000`   -> `"৳50"`
  /// - `50000`  -> `"৳500"`
  /// - `125000` -> `"৳1,250"`
  /// - `1850`   -> `"৳18.50"`
  /// - `-4000`  -> `"-৳40"`
  static String format(int paisa, {bool showPlusSign = false}) {
    final isNegative = paisa < 0;
    final absPaisa = paisa.abs();
    final wholeTaka = absPaisa ~/ paisaPerTaka;
    final remainderPaisa = absPaisa % paisaPerTaka;

    final groupedWhole = _formatSouthAsianGrouping(wholeTaka);
    final decimals = remainderPaisa == 0
        ? ''
        : '.${remainderPaisa.toString().padLeft(2, '0')}';

    final prefix = isNegative
        ? '-'
        : (showPlusSign && paisa > 0 ? '+' : '');
    return '$prefix$currencySymbol$groupedWhole$decimals';
  }

  /// Formats integer whole numbers using Bangladeshi/South-Asian grouping (e.g., 1,25,000).
  static String _formatSouthAsianGrouping(int number) {
    final digits = number.toString();
    if (digits.length <= 3) return digits;

    final lastThree = digits.substring(digits.length - 3);
    var remaining = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    while (remaining.length > 2) {
      groups.insert(0, remaining.substring(remaining.length - 2));
      remaining = remaining.substring(0, remaining.length - 2);
    }
    if (remaining.isNotEmpty) {
      groups.insert(0, remaining);
    }
    return '${groups.join(',')},$lastThree';
  }
}
