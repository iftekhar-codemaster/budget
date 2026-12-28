import '../models/app_user.dart';

abstract class AuthRepository {
  Stream<AppUser?> watchCurrentUser();

  AppUser? get currentUserSync;

  Future<AppUser> signInWithGoogle();

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  });

  Future<void> updateProfile(AppUser updatedUser);

  Future<void> signOut();

  Future<void> deleteAccount();
}
