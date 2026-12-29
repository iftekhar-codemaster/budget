import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import '../enums/ledger_enums.dart';

/// Represents a money container (Hand Cash, bKash, Nagad, or Custom Wallet).
class Wallet {
  const Wallet({
    required this.id,
    required this.name,
    required this.type,
    required this.balancePaisa,
    required this.updatedAt,
    this.accountNumber,
    this.customColorValue,
    this.isDefault = false,
    this.isArchived = false,
  });

  final String id;
  final String name;
  final WalletType type;

  /// Current available money in integer paisa (`৳1 = 100 paisa`).
  final int balancePaisa;
  final DateTime updatedAt;
  final String? accountNumber;
  final int? customColorValue;
  final bool isDefault;
  final bool isArchived;

  Color get color =>
      customColorValue != null ? Color(customColorValue!) : type.brandColor;

  Wallet copyWith({
    String? name,
    WalletType? type,
    int? balancePaisa,
    DateTime? updatedAt,
    String? accountNumber,
    int? customColorValue,
    bool? isDefault,
    bool? isArchived,
  }) {
    return Wallet(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      balancePaisa: balancePaisa ?? this.balancePaisa,
      updatedAt: updatedAt ?? this.updatedAt,
      accountNumber: accountNumber ?? this.accountNumber,
      customColorValue: customColorValue ?? this.customColorValue,
      isDefault: isDefault ?? this.isDefault,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'type': type.wireValue,
      'balancePaisa': balancePaisa,
      'accountNumber': accountNumber,
      'customColorValue': customColorValue,
      'isDefault': isDefault,
      'isArchived': isArchived,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory Wallet.fromMap(Map<String, dynamic> map) {
    return Wallet(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? 'Wallet',
      type: WalletType.fromWire(map['type'] as String?),
      balancePaisa: (map['balancePaisa'] as num?)?.toInt() ?? 0,
      accountNumber: map['accountNumber'] as String?,
      customColorValue: (map['customColorValue'] as num?)?.toInt(),
      isDefault: (map['isDefault'] as bool?) ?? false,
      isArchived: (map['isArchived'] as bool?) ?? false,
      updatedAt: _parseDateTime(map['updatedAt']),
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
