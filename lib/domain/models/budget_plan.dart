import 'package:cloud_firestore/cloud_firestore.dart';

/// Monthly budget target & optional per-category spending sub-limits.
class BudgetPlan {
  const BudgetPlan({
    required this.cycleKey,
    required this.totalLimitPaisa,
    required this.startDate,
    required this.endDate,
    this.categoryLimitsPaisa = const {},
  });

  /// Identifier like `'2026-12'` (or cycle start YYYY-MM-DD).
  final String cycleKey;

  /// Total monthly spending allowance in integer paisa.
  final int totalLimitPaisa;

  /// Inclusive start date of this budget cycle.
  final DateTime startDate;

  /// Inclusive end date of this budget cycle.
  final DateTime endDate;

  /// Optional soft limits per category ID (e.g., `{'tong_snacks': 60000}` for ৳600).
  final Map<String, int> categoryLimitsPaisa;

  BudgetPlan copyWith({
    int? totalLimitPaisa,
    DateTime? startDate,
    DateTime? endDate,
    Map<String, int>? categoryLimitsPaisa,
  }) {
    return BudgetPlan(
      cycleKey: cycleKey,
      totalLimitPaisa: totalLimitPaisa ?? this.totalLimitPaisa,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      categoryLimitsPaisa: categoryLimitsPaisa ?? this.categoryLimitsPaisa,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'cycleKey': cycleKey,
      'totalLimitPaisa': totalLimitPaisa,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': Timestamp.fromDate(endDate),
      'categoryLimitsPaisa': categoryLimitsPaisa,
    };
  }

  factory BudgetPlan.fromMap(Map<String, dynamic> map) {
    final rawLimits = map['categoryLimitsPaisa'];
    final limits = <String, int>{};
    if (rawLimits is Map) {
      rawLimits.forEach((key, value) {
        if (value is num) {
          limits[key.toString()] = value.toInt();
        }
      });
    }
    return BudgetPlan(
      cycleKey: (map['cycleKey'] as String?) ?? '',
      totalLimitPaisa: (map['totalLimitPaisa'] as num?)?.toInt() ?? 0,
      startDate: _parseDateTime(map['startDate']),
      endDate: _parseDateTime(map['endDate']),
      categoryLimitsPaisa: limits,
    );
  }

  static DateTime _parseDateTime(Object? raw) {
    if (raw is Timestamp) return raw.toDate().toLocal();
    if (raw is DateTime) return raw.isUtc ? raw.toLocal() : raw;
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      return parsed != null
          ? (parsed.isUtc ? parsed.toLocal() : parsed)
          : DateTime.now();
    }
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return DateTime.now();
  }
}
