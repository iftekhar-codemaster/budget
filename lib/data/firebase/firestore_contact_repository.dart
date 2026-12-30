import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/id_generator.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/repositories/contact_repository.dart';

/// Live Firestore implementation of [ContactRepository].
///
/// Supports both synced 1-on-1 hostel friends via `/user_directory` +
/// `/connections/{uidMin_uidMax}` and offline local contacts (e.g., "Tong Mama").
class FirestoreContactRepository implements ContactRepository {
  FirestoreContactRepository({
    FirebaseFirestore? firestore,
    Uuid? uuid,
  })  : _firestoreOverride = firestore,
        _uuidOverride = uuid;

  final FirebaseFirestore? _firestoreOverride;
  final Uuid? _uuidOverride;

  static final Expando<bool> _persistenceConfigured =
      Expando<bool>('contactPersistence');

  FirebaseFirestore get _db {
    final db = _firestoreOverride ?? FirebaseFirestore.instance;
    if (_persistenceConfigured[db] != true) {
      _persistenceConfigured[db] = true;
      try {
        if (db.settings.persistenceEnabled != true) {
          db.settings = const Settings(persistenceEnabled: true);
        }
      } catch (_) {
        // Ignore if settings are already locked or in a test environment.
      }
    }
    return db;
  }

  Uuid get _uuid => _uuidOverride ?? const Uuid();

  /// Builds the `/connections/{connectionId}` payload aligned with `firestore.rules`.
  static Map<String, dynamic> buildConnectionPayload({
    required String uidA,
    required String uidB,
    required DateTime updatedAt,
  }) {
    final connectionId = IdGenerator.connectionIdFor(uidA, uidB);
    final participants = [uidA, uidB]..sort();
    return {
      'id': connectionId,
      'participantIds': participants,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  @override
  Stream<List<ContactPerson>> watchContacts(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('contacts')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => ContactPerson.fromMap({...doc.data(), 'id': doc.id}))
              .toList(),
        );
  }

  @override
  Future<ContactPerson> addOfflineContact({
    required String uid,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? roleTag,
    bool isPinned = false,
  }) async {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Contact display name cannot be empty.');
    }

    final contact = ContactPerson(
      id: 'c_${_uuid.v4().substring(0, 8)}',
      displayName: trimmedName,
      phoneNormalized: IdGenerator.normalizeBdPhone(phone),
      bkashNumber: IdGenerator.normalizeBdPhone(bkashNumber),
      roleTag: roleTag,
      isPinned: isPinned,
      createdAt: DateTime.now(),
    );

    await _db
        .collection('users')
        .doc(uid)
        .collection('contacts')
        .doc(contact.id)
        .set(contact.toMap());

    return contact;
  }

  @override
  Future<AppUser?> lookupAppUserByCodeOrPhone(String query) async {
    final cleaned = query.trim().toUpperCase();
    if (cleaned.isNotEmpty) {
      final byCode = await _db
          .collection('user_directory')
          .where('shortCode', isEqualTo: cleaned)
          .limit(1)
          .get();
      if (byCode.docs.isNotEmpty) {
        final doc = byCode.docs.first;
        return AppUser.fromMap({...doc.data(), 'uid': doc.id});
      }
    }

    final normalizedPhone = IdGenerator.normalizeBdPhone(query);
    if (normalizedPhone != null && normalizedPhone.isNotEmpty) {
      final byPhone = await _db
          .collection('user_directory')
          .where('phoneNormalized', isEqualTo: normalizedPhone)
          .limit(1)
          .get();
      if (byPhone.docs.isNotEmpty) {
        final doc = byPhone.docs.first;
        return AppUser.fromMap({...doc.data(), 'uid': doc.id});
      }
    }

    return null;
  }

  @override
  Future<ContactPerson> linkAppUserContact({
    required AppUser currentUser,
    required AppUser targetUser,
    bool isPinned = true,
    String? roleTag,
  }) async {
    final connectionId = IdGenerator.connectionIdFor(
      currentUser.uid,
      targetUser.uid,
    );
    final now = DateTime.now();
    final connectionPayload = buildConnectionPayload(
      uidA: currentUser.uid,
      uidB: targetUser.uid,
      updatedAt: now,
    );
    final connRef = _db.collection('connections').doc(connectionId);
    final contactsCol =
        _db.collection('users').doc(currentUser.uid).collection('contacts');

    // Never pre-read `/connections/{connectionId}` because `firestore.rules:64`
    // denies reads on missing documents (`PERMISSION_DENIED`).
    final existingSnap = await contactsCol
        .where('linkedUid', isEqualTo: targetUser.uid)
        .limit(1)
        .get();

    if (existingSnap.docs.isNotEmpty) {
      await connRef.set(connectionPayload, SetOptions(merge: true));
      final existingDoc = existingSnap.docs.first;
      return ContactPerson.fromMap({
        ...existingDoc.data(),
        'id': existingDoc.id,
      });
    }

    final contact = ContactPerson(
      id: 'c_${targetUser.uid}',
      displayName: targetUser.displayName,
      phoneNormalized: targetUser.phoneNormalized,
      bkashNumber: targetUser.bkashNumber,
      nagadNumber: targetUser.nagadNumber,
      isPinned: isPinned,
      linkedUid: targetUser.uid,
      connectionId: connectionId,
      shortCode: targetUser.shortCode,
      roleTag: roleTag ?? 'Hostel Mate',
      createdAt: now,
    );

    final batch = _db.batch();
    batch.set(connRef, connectionPayload, SetOptions(merge: true));
    batch.set(contactsCol.doc(contact.id), contact.toMap());
    await batch.commit();

    return contact;
  }

  /// Builds a validated Firestore update map for [updateContact].
  ///
  /// For synced contacts (`isSyncedContact == true`), only `roleTag` and
  /// optional `isPinned` are included so live-synced profile fields are preserved.
  static Map<String, dynamic> buildContactUpdatePayload({
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? nagadNumber,
    String? roleTag,
    bool? isPinned,
    bool isSyncedContact = false,
  }) {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty || trimmedName.length > 80) {
      throw ArgumentError('Contact display name must be 1 to 80 characters.');
    }
    final trimmedRole = roleTag?.trim();
    final cleanedRole =
        (trimmedRole == null || trimmedRole.isEmpty) ? null : trimmedRole;
    if (cleanedRole != null && cleanedRole.length > 40) {
      throw ArgumentError('Role tag must be 40 characters or fewer.');
    }

    if (isSyncedContact) {
      return <String, dynamic>{
        'roleTag': cleanedRole,
        'isPinned': ?isPinned,
      };
    }

    return <String, dynamic>{
      'displayName': trimmedName,
      'phoneNormalized': IdGenerator.normalizeBdPhone(phone),
      'bkashNumber': IdGenerator.normalizeBdPhone(bkashNumber),
      'nagadNumber': IdGenerator.normalizeBdPhone(nagadNumber),
      'roleTag': cleanedRole,
      'isPinned': ?isPinned,
    };
  }

  @override
  Future<void> togglePin({
    required String uid,
    required String contactId,
    required bool isPinned,
  }) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('contacts')
        .doc(contactId)
        .update({'isPinned': isPinned});
  }

  @override
  Future<ContactPerson> updateContact({
    required String uid,
    required String contactId,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? nagadNumber,
    String? roleTag,
    bool? isPinned,
  }) async {
    final docRef = _db
        .collection('users')
        .doc(uid)
        .collection('contacts')
        .doc(contactId);
    final snap = await docRef.get();
    final data = snap.data();
    if (!snap.exists || data == null) {
      throw StateError('Contact not found.');
    }
    final existing = ContactPerson.fromMap({...data, 'id': snap.id});
    final payload = buildContactUpdatePayload(
      displayName: displayName,
      phone: phone,
      bkashNumber: bkashNumber,
      nagadNumber: nagadNumber,
      roleTag: roleTag,
      isPinned: isPinned,
      isSyncedContact: existing.isSyncedAppUser,
    );
    await docRef.update(payload);

    final cleanedRole = payload['roleTag'] as String?;
    if (existing.isSyncedAppUser) {
      return existing.copyWith(
        roleTag: cleanedRole,
        clearRoleTag: cleanedRole == null,
        isPinned: isPinned ?? existing.isPinned,
      );
    }
    final normalizedPhone = payload['phoneNormalized'] as String?;
    final normalizedBkash = payload['bkashNumber'] as String?;
    final normalizedNagad = payload['nagadNumber'] as String?;
    return existing.copyWith(
      displayName: payload['displayName'] as String,
      phoneNormalized: normalizedPhone,
      clearPhone: normalizedPhone == null,
      bkashNumber: normalizedBkash,
      clearBkashNumber: normalizedBkash == null,
      nagadNumber: normalizedNagad,
      clearNagadNumber: normalizedNagad == null,
      roleTag: cleanedRole,
      clearRoleTag: cleanedRole == null,
      isPinned: isPinned ?? existing.isPinned,
    );
  }

  @override
  Future<void> deleteContact({
    required String uid,
    required String contactId,
  }) async {
    final docRef = _db
        .collection('users')
        .doc(uid)
        .collection('contacts')
        .doc(contactId);
    final snap = await docRef.get();
    final data = snap.data();
    if (!snap.exists || data == null) return;
    final contact = ContactPerson.fromMap({...data, 'id': snap.id});

    if (contact.isSyncedAppUser) {
      final sharedSnap = await _db
          .collection('shared_loans')
          .where('participantIds', arrayContains: uid)
          .get();
      var net = 0;
      var pendingCount = 0;
      for (final doc in sharedSnap.docs) {
        final entry = LoanEntry.fromMap({...doc.data(), 'id': doc.id});
        if (entry.isDeleted || entry.connectionId != contact.connectionId) {
          continue;
        }
        net += entry.signedDeltaForViewer(uid);
        if (entry.needsWalletResolutionFor(uid)) {
          pendingCount++;
        }
      }
      if (net != 0 || pendingCount > 0) {
        throw StateError(
          'Settle the remaining balance and resolve pending entries before deleting this contact.',
        );
      }
      await docRef.delete();
      return;
    }

    final localLoansSnap = await _db
        .collection('users')
        .doc(uid)
        .collection('local_loans')
        .where('contactId', isEqualTo: contact.id)
        .get();
    var net = 0;
    var pendingCount = 0;
    for (final doc in localLoansSnap.docs) {
      final entry = LoanEntry.fromMap({...doc.data(), 'id': doc.id});
      if (entry.isDeleted) continue;
      net += entry.signedDeltaForViewer(uid);
      if (entry.needsWalletResolutionFor(uid)) {
        pendingCount++;
      }
    }
    if (net != 0 || pendingCount > 0) {
      throw StateError(
        'Settle the remaining balance and resolve pending entries before deleting this contact.',
      );
    }

    const maxOpsPerBatch = 450;
    final loanRefs = localLoansSnap.docs.map((d) => d.reference).toList();
    if (loanRefs.isEmpty) {
      await docRef.delete();
      return;
    }
    for (var start = 0; start < loanRefs.length; start += maxOpsPerBatch) {
      final end = (start + maxOpsPerBatch).clamp(0, loanRefs.length);
      final isFinalBatch = end == loanRefs.length;
      final batch = _db.batch();
      for (var i = start; i < end; i++) {
        batch.delete(loanRefs[i]);
      }
      if (isFinalBatch) {
        batch.delete(docRef);
      }
      await batch.commit();
    }
  }
}
