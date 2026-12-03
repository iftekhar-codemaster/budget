import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/id_generator.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/contact_person.dart';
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
}
