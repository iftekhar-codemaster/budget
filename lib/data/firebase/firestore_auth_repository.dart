import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/utils/id_generator.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/wallet.dart';
import '../../domain/repositories/auth_repository.dart';

/// Live Firebase Spark-tier implementation of [AuthRepository].
///
/// Uses Google Sign-In (`google_sign_in ^7.2.0`) + Email/Password (`firebase_auth`)
/// with zero Cloud Functions and zero Phone SMS OTP.
class FirestoreAuthRepository implements AuthRepository {
  FirestoreAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  })  : _authOverride = auth,
        _firestoreOverride = firestore,
        _googleSignInOverride = googleSignIn;

  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _firestoreOverride;
  final GoogleSignIn? _googleSignInOverride;

  static Future<void>? _googleInitFuture;
  static final Expando<bool> _persistenceConfigured =
      Expando<bool>('authPersistence');

  AppUser? _currentUserSync;
  Future<AppUser>? _activeAuthFlow;
  final Map<String, Future<AppUser>> _inflightBootstraps = {};

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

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

  GoogleSignIn get _googleSignIn =>
      _googleSignInOverride ?? GoogleSignIn.instance;

  Future<void> _ensureGoogleInitialized() async {
    _googleInitFuture ??= _googleSignIn.initialize();
    try {
      await _googleInitFuture;
    } catch (_) {
      _googleInitFuture = null;
      rethrow;
    }
  }

  /// Ensures `displayName` satisfies `firestore.rules` (`1..60` non-empty chars).
  static String sanitizeDisplayName(String? raw, {String? email}) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return trimmed.length > 60 ? trimmed.substring(0, 60) : trimmed;
    }
    final localPart = email?.split('@').first.trim() ?? '';
    if (localPart.isNotEmpty) {
      return localPart.length > 60 ? localPart.substring(0, 60) : localPart;
    }
    return 'Hostel Mate';
  }

  /// Ensures `shortCode` satisfies `firestore.rules` (`6..10` chars).
  static String sanitizeShortCode(String? raw) {
    final cleaned = raw?.trim().toUpperCase() ?? '';
    if (cleaned.length >= 6 && cleaned.length <= 10) {
      return cleaned;
    }
    return IdGenerator.generateShortCode();
  }

  /// Builds the 3 zero-balance default wallets seeded on first registration/login.
  static List<Wallet> buildDefaultWallets(DateTime now) {
    return [
      Wallet(
        id: 'wallet_cash',
        name: 'Hand Cash',
        type: WalletType.handCash,
        balancePaisa: 0,
        isDefault: true,
        updatedAt: now,
      ),
      Wallet(
        id: 'wallet_bkash',
        name: 'bKash',
        type: WalletType.bkash,
        balancePaisa: 0,
        updatedAt: now,
      ),
      Wallet(
        id: 'wallet_nagad',
        name: 'Nagad',
        type: WalletType.nagad,
        balancePaisa: 0,
        updatedAt: now,
      ),
    ];
  }

  @override
  AppUser? get currentUserSync => _currentUserSync;

  @override
  Stream<AppUser?> watchCurrentUser() {
    return _auth.authStateChanges().asyncExpand((firebaseUser) {
      if (firebaseUser == null) {
        _currentUserSync = null;
        return Stream<AppUser?>.value(null);
      }

      return _db
          .collection('users')
          .doc(firebaseUser.uid)
          .snapshots()
          .asyncMap((snap) async {
        if (snap.exists && snap.data() != null) {
          final user = AppUser.fromMap({
            ...snap.data()!,
            'uid': firebaseUser.uid,
          });
          _currentUserSync = user;
          return user;
        }

        // Wait for any in-flight sign-in/registration flow before bootstrapping
        // so custom registration fields (displayName/phone/bKash) are preserved.
        final activeFlow = _activeAuthFlow;
        if (activeFlow != null) {
          try {
            final user = await activeFlow;
            if (user.uid == firebaseUser.uid) {
              _currentUserSync = user;
              return user;
            }
          } catch (_) {
            // Fall through to bootstrap check if auth flow failed.
          }
        }

        return _ensureUserBootstrapped(firebaseUser);
      });
    });
  }

  Future<AppUser> _runAuthFlow(Future<AppUser> Function() action) {
    final future = action();
    _activeAuthFlow = future;
    return future.whenComplete(() {
      if (identical(_activeAuthFlow, future)) {
        _activeAuthFlow = null;
      }
    });
  }

  Future<AppUser> _ensureUserBootstrapped(
    User firebaseUser, {
    String? displayName,
    String? phone,
    String? bkashNumber,
  }) {
    final existingFuture = _inflightBootstraps[firebaseUser.uid];
    if (existingFuture != null) {
      return existingFuture;
    }

    final future = _performBootstrap(
      firebaseUser,
      displayName: displayName,
      phone: phone,
      bkashNumber: bkashNumber,
    ).whenComplete(() {
      _inflightBootstraps.remove(firebaseUser.uid);
    });

    _inflightBootstraps[firebaseUser.uid] = future;
    return future;
  }

  Future<AppUser> _performBootstrap(
    User firebaseUser, {
    String? displayName,
    String? phone,
    String? bkashNumber,
  }) async {
    final userRef = _db.collection('users').doc(firebaseUser.uid);
    final userSnap = await userRef.get();
    final walletsSnap = await userRef.collection('wallets').limit(1).get();

    if (userSnap.exists && userSnap.data() != null) {
      final existingUser = AppUser.fromMap({
        ...userSnap.data()!,
        'uid': firebaseUser.uid,
      });

      if (walletsSnap.docs.isEmpty) {
        final batch = _db.batch();
        final now = DateTime.now();
        for (final wallet in buildDefaultWallets(now)) {
          batch.set(userRef.collection('wallets').doc(wallet.id), wallet.toMap());
        }
        await batch.commit();
      }

      _currentUserSync = existingUser;
      return existingUser;
    }

    final newUser = AppUser(
      uid: firebaseUser.uid,
      displayName: sanitizeDisplayName(
        displayName ?? firebaseUser.displayName,
        email: firebaseUser.email,
      ),
      shortCode: IdGenerator.generateShortCode(),
      email: firebaseUser.email,
      phoneNormalized: IdGenerator.normalizeBdPhone(
        phone ?? firebaseUser.phoneNumber,
      ),
      bkashNumber: IdGenerator.normalizeBdPhone(bkashNumber),
      photoUrl: firebaseUser.photoURL,
    );

    final batch = _db.batch();
    batch.set(
      _db.collection('user_directory').doc(newUser.uid),
      newUser.toDirectoryMap(),
      SetOptions(merge: true),
    );
    batch.set(
      userRef,
      newUser.toPrivateSettingsMap(),
      SetOptions(merge: true),
    );

    if (walletsSnap.docs.isEmpty) {
      final now = DateTime.now();
      for (final wallet in buildDefaultWallets(now)) {
        batch.set(userRef.collection('wallets').doc(wallet.id), wallet.toMap());
      }
    }

    await batch.commit();
    _currentUserSync = newUser;
    return newUser;
  }

  @override
  Future<AppUser> signInWithGoogle() {
    return _runAuthFlow(() async {
      await _ensureGoogleInitialized();
      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw FirebaseAuthException(
          code: 'missing-id-token',
          message: 'Google Sign-In did not return an ID token.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred = await _auth.signInWithCredential(credential);
      final firebaseUser = userCred.user;
      if (firebaseUser == null) {
        throw FirebaseAuthException(
          code: 'null-user',
          message: 'Firebase sign-in did not return a user.',
        );
      }

      return _ensureUserBootstrapped(
        firebaseUser,
        displayName: account.displayName,
      );
    });
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _runAuthFlow(() async {
      final userCred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = userCred.user;
      if (firebaseUser == null) {
        throw FirebaseAuthException(
          code: 'null-user',
          message: 'Firebase sign-in did not return a user.',
        );
      }
      return _ensureUserBootstrapped(firebaseUser);
    });
  }

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) {
    return _runAuthFlow(() async {
      final cleanName = sanitizeDisplayName(displayName, email: email);
      final userCred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = userCred.user;
      if (firebaseUser == null) {
        throw FirebaseAuthException(
          code: 'null-user',
          message: 'Firebase registration did not return a user.',
        );
      }

      try {
        await firebaseUser.updateDisplayName(cleanName);
      } catch (_) {
        // Non-fatal if profile displayName update fails offline.
      }

      return _ensureUserBootstrapped(
        firebaseUser,
        displayName: cleanName,
        phone: phone,
        bkashNumber: bkashNumber,
      );
    });
  }

  @override
  Future<void> updateProfile(AppUser updatedUser) async {
    final trimmedName = updatedUser.displayName.trim();
    if (trimmedName.isEmpty || trimmedName.length > 60) {
      throw ArgumentError('Display name must be between 1 and 60 characters.');
    }

    final trimmedCode = updatedUser.shortCode.trim().toUpperCase();
    if (trimmedCode.length < 6 || trimmedCode.length > 10) {
      throw ArgumentError('Short code must be between 6 and 10 characters.');
    }

    final normalized = updatedUser.copyWith(
      displayName: trimmedName,
      shortCode: trimmedCode,
      phoneNormalized: IdGenerator.normalizeBdPhone(updatedUser.phoneNormalized),
      bkashNumber: IdGenerator.normalizeBdPhone(updatedUser.bkashNumber),
      nagadNumber: IdGenerator.normalizeBdPhone(updatedUser.nagadNumber),
    );

    final batch = _db.batch();
    batch.set(
      _db.collection('users').doc(normalized.uid),
      normalized.toPrivateSettingsMap(),
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection('user_directory').doc(normalized.uid),
      normalized.toDirectoryMap(),
      SetOptions(merge: true),
    );
    await batch.commit();

    _currentUserSync = normalized;
  }

  @override
  Future<void> signOut() async {
    _currentUserSync = null;
    await _auth.signOut();
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignore if Google Sign-In was not initialized for this session.
    }
  }

  @override
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    final uid = user?.uid ?? _currentUserSync?.uid;
    if (uid != null) {
      try {
        final batch = _db.batch();
        batch.delete(_db.collection('users').doc(uid));
        batch.delete(_db.collection('user_directory').doc(uid));
        await batch.commit();
      } catch (_) {
        // Best-effort cleanup if offline or already deleted.
      }
    }
    try {
      await user?.delete();
    } catch (_) {
      await _auth.signOut();
    }
    _currentUserSync = null;
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignore if Google Sign-In was not initialized.
    }
  }
}
