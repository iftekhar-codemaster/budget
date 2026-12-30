import 'package:cloud_firestore/cloud_firestore.dart';

/// Hybrid 1-on-1 Contact:
/// - **Synced Hostel Friend** (`isSyncedAppUser == true`): `linkedUid` & `connectionId`
///   are populated; loans write to `/shared_loans/{id}` and update both accounts instantly.
/// - **Offline / Local Contact** (`isSyncedAppUser == false`): e.g., "Tong Mama",
///   "Canteen Bhai", or a friend not using the app; loans write privately to
///   `/users/{uid}/local_loans/{id}`.
class ContactPerson {
  const ContactPerson({
    required this.id,
    required this.displayName,
    required this.createdAt,
    this.phoneNormalized,
    this.bkashNumber,
    this.nagadNumber,
    this.isPinned = false,
    this.linkedUid,
    this.connectionId,
    this.shortCode,
    this.roleTag,
  });

  final String id;
  final String displayName;
  final String? phoneNormalized;
  final String? bkashNumber;
  final String? nagadNumber;

  /// Pinned contacts appear in the 2-Tap Quick-Log Bar on the Home screen!
  final bool isPinned;

  /// Non-null when linked to another HisabMate user for instant 2-way sync.
  final String? linkedUid;

  /// Deterministic `uidA_uidB` connection document ID when `linkedUid != null`.
  final String? connectionId;
  final String? shortCode;

  /// Optional subtle label like `"Roommate"`, `"Dept Friend"`, `"Tong / Shop"`.
  final String? roleTag;
  final DateTime createdAt;

  bool get isSyncedAppUser => linkedUid != null && connectionId != null;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  ContactPerson copyWith({
    String? displayName,
    String? phoneNormalized,
    bool clearPhone = false,
    String? bkashNumber,
    bool clearBkashNumber = false,
    String? nagadNumber,
    bool clearNagadNumber = false,
    bool? isPinned,
    String? linkedUid,
    String? connectionId,
    String? shortCode,
    String? roleTag,
    bool clearRoleTag = false,
  }) {
    return ContactPerson(
      id: id,
      displayName: displayName ?? this.displayName,
      phoneNormalized:
          clearPhone ? null : (phoneNormalized ?? this.phoneNormalized),
      bkashNumber:
          clearBkashNumber ? null : (bkashNumber ?? this.bkashNumber),
      nagadNumber:
          clearNagadNumber ? null : (nagadNumber ?? this.nagadNumber),
      isPinned: isPinned ?? this.isPinned,
      linkedUid: linkedUid ?? this.linkedUid,
      connectionId: connectionId ?? this.connectionId,
      shortCode: shortCode ?? this.shortCode,
      roleTag: clearRoleTag ? null : (roleTag ?? this.roleTag),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'displayName': displayName,
      'phoneNormalized': phoneNormalized,
      'bkashNumber': bkashNumber,
      'nagadNumber': nagadNumber,
      'isPinned': isPinned,
      'linkedUid': linkedUid,
      'connectionId': connectionId,
      'shortCode': shortCode,
      'roleTag': roleTag,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory ContactPerson.fromMap(Map<String, dynamic> map) {
    final rawCreated = map['createdAt'];
    final DateTime createdAt;
    if (rawCreated is Timestamp) {
      createdAt = rawCreated.toDate();
    } else if (rawCreated is DateTime) {
      createdAt = rawCreated;
    } else if (rawCreated is String) {
      createdAt = DateTime.tryParse(rawCreated) ?? DateTime.now();
    } else if (rawCreated is int) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(rawCreated);
    } else {
      createdAt = DateTime.now();
    }
    return ContactPerson(
      id: map['id'] as String,
      displayName: (map['displayName'] as String?) ?? 'Unknown',
      phoneNormalized: map['phoneNormalized'] as String?,
      bkashNumber: map['bkashNumber'] as String?,
      nagadNumber: map['nagadNumber'] as String?,
      isPinned: (map['isPinned'] as bool?) ?? false,
      linkedUid: map['linkedUid'] as String?,
      connectionId: map['connectionId'] as String?,
      shortCode: map['shortCode'] as String?,
      roleTag: map['roleTag'] as String?,
      createdAt: createdAt,
    );
  }
}
