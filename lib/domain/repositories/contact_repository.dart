import '../models/app_user.dart';
import '../models/contact_person.dart';

abstract class ContactRepository {
  Stream<List<ContactPerson>> watchContacts(String uid);

  /// Creates an unlinked local contact (e.g., "Tong Mama" or a friend without the app).
  Future<ContactPerson> addOfflineContact({
    required String uid,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? roleTag,
    bool isPinned = false,
  });

  /// Searches `/user_directory` by 6-char `shortCode` (e.g., `HM7K4P`) or
  /// normalized 11-digit BD phone number (`017XXXXXXXX`).
  Future<AppUser?> lookupAppUserByCodeOrPhone(String query);

  /// Establishes a deterministic 1-on-1 `/connections/{uidA_uidB}` link and saves
  /// `targetUser` into `currentUser`'s `/contacts` list.
  Future<ContactPerson> linkAppUserContact({
    required AppUser currentUser,
    required AppUser targetUser,
    bool isPinned = true,
    String? roleTag,
  });

  Future<void> togglePin({
    required String uid,
    required String contactId,
    required bool isPinned,
  });

  /// Updates editable profile metadata for an existing contact.
  ///
  /// - For offline contacts (`!isSyncedAppUser`), updates all provided fields.
  /// - For synced contacts (`isSyncedAppUser`), updates only `roleTag` and
  ///   `isPinned` while preserving live-synced profile & identity fields.
  Future<ContactPerson> updateContact({
    required String uid,
    required String contactId,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? nagadNumber,
    String? roleTag,
    bool? isPinned,
  });

  /// Deletes a contact from the user's Khata list.
  ///
  /// Throws [StateError] if the contact has a non-zero net balance or any
  /// unresolved pending counterparty entries.
  Future<void> deleteContact({
    required String uid,
    required String contactId,
  });
}
