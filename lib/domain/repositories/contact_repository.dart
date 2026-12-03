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
}
