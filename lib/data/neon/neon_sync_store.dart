import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/default_categories.dart';
import '../../core/utils/id_generator.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/budget_plan.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/models/wallet.dart';
import '../../domain/models/wallet_transaction.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/budget_repository.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/loan_repository.dart';
import '../../domain/repositories/wallet_repository.dart';
import '../../domain/services/ledger_calculator.dart';
import 'neon_api_client.dart';
import 'neon_auth_client.dart';

enum SyncState { idle, syncing, synced, offlinePending, error }

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    this.state = SyncState.idle,
    this.pendingMutations = 0,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final SyncState state;
  final int pendingMutations;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  SyncStatusSnapshot copyWith({
    SyncState? state,
    int? pendingMutations,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncStatusSnapshot(
      state: state ?? this.state,
      pendingMutations: pendingMutations ?? this.pendingMutations,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class _QueuedMutation {
  const _QueuedMutation({
    required this.id,
    required this.method,
    required this.path,
    required this.body,
    required this.queuedAtIso,
  });

  final String id;
  final String method;
  final String path;
  final Map<String, dynamic> body;
  final String queuedAtIso;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'method': method,
        'path': path,
        'body': body,
        'queuedAtIso': queuedAtIso,
      };

  factory _QueuedMutation.fromJson(Map<String, dynamic> map) {
    return _QueuedMutation(
      id: (map['id'] as String?) ?? '',
      method: (map['method'] as String?) ?? 'POST',
      path: (map['path'] as String?) ?? '',
      body: (map['body'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{},
      queuedAtIso: (map['queuedAtIso'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
    );
  }
}

/// Offline-first Neon reactive repository store implementing all 5 domain
/// repositories over [NeonAuthClient] (Managed Better Auth) and
/// [NeonApiClient] (deployed Hono + Postgres 18 Neon Function).
class NeonSyncStore
    implements
        AuthRepository,
        WalletRepository,
        ContactRepository,
        LoanRepository,
        BudgetRepository {
  NeonSyncStore({
    required this._authClient,
    required this._apiClient,
    Future<SharedPreferences> Function()? prefsFactory,
    Uuid? uuid,
  })  : _prefsFactory = prefsFactory ?? SharedPreferences.getInstance,
        _uuid = uuid ?? const Uuid();

  static const String _lastUidPrefsKey = 'hisabmate_neon_last_uid';
  static String _cacheKey(String uid) => 'hisabmate_neon_cache_$uid';
  static String _queueKey(String uid) => 'hisabmate_neon_queue_$uid';

  final NeonAuthClient _authClient;
  final NeonApiClient _apiClient;
  final Future<SharedPreferences> Function() _prefsFactory;
  final Uuid _uuid;

  AppUser? _currentUser;
  List<Wallet> _wallets = const <Wallet>[];
  List<WalletTransaction> _transactions = const <WalletTransaction>[];
  List<ContactPerson> _contacts = const <ContactPerson>[];
  List<LoanEntry> _loans = const <LoanEntry>[];
  Map<String, BudgetPlan> _budgetPlans = <String, BudgetPlan>{};
  List<_QueuedMutation> _pendingQueue = <_QueuedMutation>[];

  SyncStatusSnapshot _syncStatus = const SyncStatusSnapshot();
  bool _initialized = false;
  Future<void>? _initFuture;
  Future<void>? _syncFuture;

  final _userCtrl = StreamController<AppUser?>.broadcast();
  final _walletsCtrl = StreamController<List<Wallet>>.broadcast();
  final _txCtrl = StreamController<List<WalletTransaction>>.broadcast();
  final _contactsCtrl = StreamController<List<ContactPerson>>.broadcast();
  final _loansCtrl = StreamController<List<LoanEntry>>.broadcast();
  final _budgetCtrl = StreamController<Map<String, BudgetPlan>>.broadcast();
  final _syncStatusCtrl = StreamController<SyncStatusSnapshot>.broadcast();

  SyncStatusSnapshot get syncStatusSync => _syncStatus;

  Stream<SyncStatusSnapshot> watchSyncStatus() async* {
    yield _syncStatus;
    yield* _syncStatusCtrl.stream;
  }

  void _setSyncStatus(SyncStatusSnapshot next) {
    _syncStatus = next;
    if (!_syncStatusCtrl.isClosed) {
      _syncStatusCtrl.add(next);
    }
  }

  void _emitAll() {
    if (!_userCtrl.isClosed) _userCtrl.add(_currentUser);
    if (!_walletsCtrl.isClosed) _walletsCtrl.add(List.unmodifiable(_wallets));
    if (!_txCtrl.isClosed) {
      final sortedTx = [..._transactions]
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      _txCtrl.add(List.unmodifiable(sortedTx));
    }
    if (!_contactsCtrl.isClosed) {
      _contactsCtrl.add(List.unmodifiable(_contacts));
    }
    if (!_loansCtrl.isClosed) {
      final sortedLoans = [..._loans]
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      _loansCtrl.add(List.unmodifiable(sortedLoans));
    }
    if (!_budgetCtrl.isClosed) {
      _budgetCtrl.add(Map.unmodifiable(_budgetPlans));
    }
  }

  /// Hydrates cached session/snapshot from `SharedPreferences` and refreshes
  /// against live Neon Auth + `/v1/bootstrap` when a session cookie exists.
  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    _initFuture ??= _performInitialize();
    return _initFuture!;
  }

  Future<void> _performInitialize() async {
    try {
      final hasSession = await _authClient.hasStoredSession();
      if (!hasSession) {
        _currentUser = null;
        _initialized = true;
        _emitAll();
        return;
      }

      // Immediately restore last cached user/state so offline cold starts work.
      final prefs = await _prefsFactory();
      final lastUid = prefs.getString(_lastUidPrefsKey);
      if (lastUid != null && lastUid.isNotEmpty) {
        await _loadLocalState(lastUid);
        _emitAll();
      }

      // Validate live session & bootstrap fresh server state.
      try {
        final sessionUser = await _authClient.getSession();
        if (sessionUser == null) {
          await _clearInMemoryState();
          _initialized = true;
          _emitAll();
          return;
        }
        await _loadLocalState(sessionUser.id);
        _initialized = true;
        await syncNow();
      } on NeonAuthException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          await _clearInMemoryState();
        }
        _initialized = true;
        _emitAll();
      } catch (_) {
        // Offline start: keep restored cached user/data and mark offlinePending.
        _initialized = true;
        _setSyncStatus(
          _syncStatus.copyWith(
            state: SyncState.offlinePending,
            pendingMutations: _pendingQueue.length,
          ),
        );
        _emitAll();
      }
    } finally {
      _initFuture = null;
    }
  }

  /// Flushes any queued offline mutations FIFO and pulls fresh `/v1/bootstrap`.
  Future<void> syncNow() {
    _syncFuture ??= _performSync().whenComplete(() => _syncFuture = null);
    return _syncFuture!;
  }

  Future<void> _performSync() async {
    final hasSession = await _authClient.hasStoredSession();
    if (!hasSession) return;

    _setSyncStatus(
      _syncStatus.copyWith(
        state: SyncState.syncing,
        pendingMutations: _pendingQueue.length,
        clearError: true,
      ),
    );

    try {
      await _flushQueue();
      final payload = await _apiClient.getJson('/v1/bootstrap');
      _applyBootstrapPayload(payload);
      if (_currentUser != null) {
        await _saveLocalState(_currentUser!.uid);
      }
      _setSyncStatus(
        SyncStatusSnapshot(
          state: _pendingQueue.isEmpty
              ? SyncState.synced
              : SyncState.offlinePending,
          pendingMutations: _pendingQueue.length,
          lastSyncedAt: DateTime.now(),
        ),
      );
      _emitAll();
    } on NeonAuthException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _clearInMemoryState();
        _emitAll();
      }
      _setSyncStatus(
        _syncStatus.copyWith(
          state: SyncState.error,
          pendingMutations: _pendingQueue.length,
          errorMessage: e.message,
        ),
      );
    } on NeonApiException catch (e) {
      _setSyncStatus(
        _syncStatus.copyWith(
          state: SyncState.error,
          pendingMutations: _pendingQueue.length,
          errorMessage: e.message,
        ),
      );
    } catch (e) {
      _setSyncStatus(
        _syncStatus.copyWith(
          state: SyncState.offlinePending,
          pendingMutations: _pendingQueue.length,
          errorMessage: 'Connection unavailable — changes are saved on this device.',
        ),
      );
    }
  }

  Future<void> _flushQueue() async {
    if (_pendingQueue.isEmpty) return;
    final remaining = <_QueuedMutation>[];
    var stop = false;
    for (final item in _pendingQueue) {
      if (stop) {
        remaining.add(item);
        continue;
      }
      try {
        await _executeRawMutation(item);
      } on NeonApiException catch (e) {
        if (e.statusCode == 409) {
          // Idempotent conflict or already-resolved mutation -> drop safely.
          continue;
        }
        if (e.isClientError) {
          // Permanent validation error -> drop to prevent blocking FIFO queue.
          continue;
        }
        remaining.add(item);
        stop = true;
      } catch (_) {
        remaining.add(item);
        stop = true;
      }
    }
    _pendingQueue = remaining;
    if (_currentUser != null) {
      await _persistQueue(_currentUser!.uid);
    }
  }

  Future<Map<String, dynamic>> _executeRawMutation(_QueuedMutation item) {
    return switch (item.method) {
      'PUT' => _apiClient.putJson(item.path, item.body),
      'PATCH' => _apiClient.patchJson(item.path, item.body),
      'DELETE' => _apiClient.deleteJson(item.path),
      _ => _apiClient.postJson(item.path, item.body),
    };
  }

  Future<Map<String, dynamic>?> _sendOrEnqueue({
    required String method,
    required String path,
    required Map<String, dynamic> body,
    required String mutationId,
  }) async {
    try {
      final res = await _executeRawMutation(
        _QueuedMutation(
          id: mutationId,
          method: method,
          path: path,
          body: body,
          queuedAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
      _setSyncStatus(
        SyncStatusSnapshot(
          state: _pendingQueue.isEmpty
              ? SyncState.synced
              : SyncState.offlinePending,
          pendingMutations: _pendingQueue.length,
          lastSyncedAt: DateTime.now(),
        ),
      );
      return res;
    } on NeonApiException {
      rethrow;
    } on NeonAuthException {
      rethrow;
    } catch (_) {
      _pendingQueue.add(
        _QueuedMutation(
          id: mutationId,
          method: method,
          path: path,
          body: body,
          queuedAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
      if (_currentUser != null) {
        await _persistQueue(_currentUser!.uid);
      }
      _setSyncStatus(
        _syncStatus.copyWith(
          state: SyncState.offlinePending,
          pendingMutations: _pendingQueue.length,
        ),
      );
      return null;
    }
  }

  void _applyBootstrapPayload(Map<String, dynamic> payload) {
    final userMap = payload['user'];
    if (userMap is Map<String, dynamic>) {
      _currentUser = AppUser.fromMap(userMap);
    }

    final rawWallets = payload['wallets'];
    if (rawWallets is List) {
      _wallets = rawWallets
          .whereType<Map>()
          .map((m) => Wallet.fromMap(m.cast<String, dynamic>()))
          .toList();
    }

    final rawTxs = payload['transactions'];
    if (rawTxs is List) {
      _transactions = rawTxs
          .whereType<Map>()
          .map((m) => WalletTransaction.fromMap(m.cast<String, dynamic>()))
          .toList();
    }

    final rawContacts = payload['contacts'];
    if (rawContacts is List) {
      _contacts = rawContacts
          .whereType<Map>()
          .map((m) => ContactPerson.fromMap(m.cast<String, dynamic>()))
          .toList();
    }

    final mergedLoans = <LoanEntry>[];
    final rawShared = payload['sharedLoans'];
    if (rawShared is List) {
      mergedLoans.addAll(
        rawShared
            .whereType<Map>()
            .map((m) => LoanEntry.fromMap(m.cast<String, dynamic>())),
      );
    }
    final rawLocal = payload['localLoans'];
    if (rawLocal is List) {
      mergedLoans.addAll(
        rawLocal
            .whereType<Map>()
            .map((m) => LoanEntry.fromMap(m.cast<String, dynamic>())),
      );
    }
    _loans = mergedLoans;

    final rawPlans = payload['budgetPlans'];
    if (rawPlans is List) {
      final map = <String, BudgetPlan>{};
      for (final item in rawPlans.whereType<Map>()) {
        final plan = BudgetPlan.fromMap(item.cast<String, dynamic>());
        if (plan.cycleKey.isNotEmpty) {
          map[plan.cycleKey] = plan;
        }
      }
      _budgetPlans = map;
    }
  }

  Future<void> _saveLocalState(String uid) async {
    try {
      final prefs = await _prefsFactory();
      await prefs.setString(_lastUidPrefsKey, uid);
      await prefs.setBool('hisabmate_auth_intro_seen', true);
      final snapshot = <String, dynamic>{
        'user': _currentUser?.toPrivateSettingsMap(),
        'wallets': _wallets.map(_walletToJson).toList(),
        'transactions': _transactions.map(_txToJson).toList(),
        'contacts': _contacts.map(_contactToJson).toList(),
        'loans': _loans.map(_loanToJson).toList(),
        'budgetPlans': _budgetPlans.values.map(_budgetToJson).toList(),
      };
      await prefs.setString(_cacheKey(uid), jsonEncode(snapshot));
      await _persistQueue(uid);
    } catch (_) {
      // Ignore cache write failures gracefully.
    }
  }

  Future<void> _persistQueue(String uid) async {
    try {
      final prefs = await _prefsFactory();
      await prefs.setString(
        _queueKey(uid),
        jsonEncode(_pendingQueue.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Ignore queue persistence failures gracefully.
    }
  }

  Future<void> _loadLocalState(String uid) async {
    try {
      final prefs = await _prefsFactory();
      final rawCache = prefs.getString(_cacheKey(uid));
      if (rawCache != null && rawCache.isNotEmpty) {
        final decoded = jsonDecode(rawCache);
        if (decoded is Map<String, dynamic>) {
          final u = decoded['user'];
          if (u is Map) {
            _currentUser = AppUser.fromMap(u.cast<String, dynamic>());
          }
          final w = decoded['wallets'];
          if (w is List) {
            _wallets = w
                .whereType<Map>()
                .map((m) => Wallet.fromMap(m.cast<String, dynamic>()))
                .toList();
          }
          final t = decoded['transactions'];
          if (t is List) {
            _transactions = t
                .whereType<Map>()
                .map((m) => WalletTransaction.fromMap(m.cast<String, dynamic>()))
                .toList();
          }
          final c = decoded['contacts'];
          if (c is List) {
            _contacts = c
                .whereType<Map>()
                .map((m) => ContactPerson.fromMap(m.cast<String, dynamic>()))
                .toList();
          }
          final l = decoded['loans'];
          if (l is List) {
            _loans = l
                .whereType<Map>()
                .map((m) => LoanEntry.fromMap(m.cast<String, dynamic>()))
                .toList();
          }
          final b = decoded['budgetPlans'];
          if (b is List) {
            final map = <String, BudgetPlan>{};
            for (final item in b.whereType<Map>()) {
              final plan = BudgetPlan.fromMap(item.cast<String, dynamic>());
              if (plan.cycleKey.isNotEmpty) {
                map[plan.cycleKey] = plan;
              }
            }
            _budgetPlans = map;
          }
        }
      }

      final rawQueue = prefs.getString(_queueKey(uid));
      if (rawQueue != null && rawQueue.isNotEmpty) {
        final decoded = jsonDecode(rawQueue);
        if (decoded is List) {
          _pendingQueue = decoded
              .whereType<Map>()
              .map((m) => _QueuedMutation.fromJson(m.cast<String, dynamic>()))
              .toList();
        }
      }
    } catch (_) {
      // Ignore corrupt cache and let bootstrap refresh cleanly.
    }
  }

  Future<void> _clearInMemoryState() async {
    _currentUser = null;
    _wallets = const <Wallet>[];
    _transactions = const <WalletTransaction>[];
    _contacts = const <ContactPerson>[];
    _loans = const <LoanEntry>[];
    _budgetPlans = <String, BudgetPlan>{};
    _pendingQueue = <_QueuedMutation>[];
    _setSyncStatus(const SyncStatusSnapshot());
    try {
      final prefs = await _prefsFactory();
      await prefs.remove(_lastUidPrefsKey);
    } catch (_) {
      // Ignore.
    }
  }

  // ---------------------------------------------------------------------------
  // Atomic First-Time Setup Wizard API (`POST /v1/me/setup`)
  // ---------------------------------------------------------------------------

  Future<void> completeSetupWizard({
    required AppUser updatedUser,
    required List<Wallet> wallets,
    required BudgetPlan budgetPlan,
  }) async {
    final finalizedUser = updatedUser.copyWith(onboardingCompleted: true);
    final now = DateTime.now();

    // Optimistic local state update
    _currentUser = finalizedUser;
    _wallets =
        wallets.map((w) => w.copyWith(createdAt: now, updatedAt: now)).toList();
    _budgetPlans = {
      ..._budgetPlans,
      budgetPlan.cycleKey: budgetPlan,
    };
    _emitAll();
    await _saveLocalState(finalizedUser.uid);

    final body = <String, dynamic>{
      'displayName': finalizedUser.displayName,
      'phoneNormalized': finalizedUser.phoneNormalized,
      'bkashNumber': finalizedUser.bkashNumber,
      'nagadNumber': finalizedUser.nagadNumber,
      'defaultWalletId': finalizedUser.defaultWalletId,
      'budgetCycleStartDay': finalizedUser.budgetCycleStartDay,
      'nightlyReminderEnabled': finalizedUser.nightlyReminderEnabled,
      'nightlyReminderHour': finalizedUser.nightlyReminderHour,
      'nightlyReminderMinute': finalizedUser.nightlyReminderMinute,
      'wallets': wallets.map(_walletPayload).toList(),
      'budgetPlan': _budgetToJson(budgetPlan),
    };

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/me/setup',
      body: body,
      mutationId: 'setup_${_uuid.v4()}',
    );
    if (res != null) {
      final u = res['user'];
      if (u is Map) {
        _currentUser = AppUser.fromMap(u.cast<String, dynamic>());
      }
      final w = res['wallets'];
      if (w is List) {
        _wallets = w
            .whereType<Map>()
            .map((m) => Wallet.fromMap(m.cast<String, dynamic>()))
            .toList();
      }
      final b = res['budgetPlan'];
      if (b is Map) {
        final plan = BudgetPlan.fromMap(b.cast<String, dynamic>());
        _budgetPlans = {..._budgetPlans, plan.cycleKey: plan};
      }
      _emitAll();
      await _saveLocalState(finalizedUser.uid);
    }
  }

  // ---------------------------------------------------------------------------
  // AuthRepository
  // ---------------------------------------------------------------------------

  @override
  AppUser? get currentUserSync => _currentUser;

  @override
  Stream<AppUser?> watchCurrentUser() async* {
    if (!_initialized) {
      await initialize();
    }
    yield _currentUser;
    yield* _userCtrl.stream;
  }

  bool _googleCancelled = false;

  void cancelPendingGoogleSignIn() {
    _googleCancelled = true;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    _googleCancelled = false;
    final sessionUser = await _authClient.signInWithGoogle(
      isCancelled: () => _googleCancelled,
    );
    _initialized = true;
    await _loadLocalState(sessionUser.id);
    final payload = await _apiClient.getJson('/v1/bootstrap');
    _applyBootstrapPayload(payload);
    final user = _currentUser ??
        AppUser(
          uid: sessionUser.id,
          displayName: sessionUser.name,
          shortCode: IdGenerator.generateShortCode(),
          email: sessionUser.email,
          photoUrl: sessionUser.image,
        );
    _currentUser = user;
    await _saveLocalState(user.uid);
    _setSyncStatus(
      SyncStatusSnapshot(
        state: SyncState.synced,
        pendingMutations: _pendingQueue.length,
        lastSyncedAt: DateTime.now(),
      ),
    );
    _emitAll();
    return user;
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final sessionUser = await _authClient.signInEmail(
      email: email,
      password: password,
    );
    _initialized = true;
    await _loadLocalState(sessionUser.id);
    final payload = await _apiClient.getJson('/v1/bootstrap');
    _applyBootstrapPayload(payload);
    final user = _currentUser ??
        AppUser(
          uid: sessionUser.id,
          displayName: sessionUser.name,
          shortCode: IdGenerator.generateShortCode(),
          email: sessionUser.email,
        );
    _currentUser = user;
    await _saveLocalState(user.uid);
    _setSyncStatus(
      SyncStatusSnapshot(
        state: SyncState.synced,
        pendingMutations: _pendingQueue.length,
        lastSyncedAt: DateTime.now(),
      ),
    );
    _emitAll();
    return user;
  }

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) async {
    final sessionUser = await _authClient.signUpEmail(
      name: displayName,
      email: email,
      password: password,
    );
    _initialized = true;

    final payload = await _apiClient.getJson('/v1/bootstrap');
    _applyBootstrapPayload(payload);

    final normalizedPhone = IdGenerator.normalizeBdPhone(phone);
    final normalizedBkash = IdGenerator.normalizeBdPhone(bkashNumber);
    if (displayName.trim().isNotEmpty ||
        normalizedPhone != null ||
        normalizedBkash != null) {
      final patch = <String, dynamic>{
        'displayName': displayName.trim(),
        'phoneNormalized': ?normalizedPhone,
        'bkashNumber': ?normalizedBkash,
      };
      final patched = await _apiClient.patchJson('/v1/me/profile', patch);
      final u = patched['user'];
      if (u is Map) {
        _currentUser = AppUser.fromMap(u.cast<String, dynamic>());
      }
    }

    final user = _currentUser ??
        AppUser(
          uid: sessionUser.id,
          displayName: displayName.trim(),
          shortCode: IdGenerator.generateShortCode(),
          email: sessionUser.email,
          phoneNormalized: normalizedPhone,
          bkashNumber: normalizedBkash,
          onboardingCompleted: false,
        );
    _currentUser = user;
    await _saveLocalState(user.uid);
    _setSyncStatus(
      SyncStatusSnapshot(
        state: SyncState.synced,
        pendingMutations: _pendingQueue.length,
        lastSyncedAt: DateTime.now(),
      ),
    );
    _emitAll();
    return user;
  }

  @override
  Future<void> updateProfile(AppUser updatedUser) async {
    _currentUser = updatedUser;
    _emitAll();
    await _saveLocalState(updatedUser.uid);

    final res = await _sendOrEnqueue(
      method: 'PATCH',
      path: '/v1/me/profile',
      body: <String, dynamic>{
        'displayName': updatedUser.displayName,
        'phoneNormalized': updatedUser.phoneNormalized,
        'bkashNumber': updatedUser.bkashNumber,
        'nagadNumber': updatedUser.nagadNumber,
        'budgetCycleStartDay': updatedUser.budgetCycleStartDay,
        'defaultWalletId': updatedUser.defaultWalletId,
        'nightlyReminderEnabled': updatedUser.nightlyReminderEnabled,
        'nightlyReminderHour': updatedUser.nightlyReminderHour,
        'nightlyReminderMinute': updatedUser.nightlyReminderMinute,
        'onboardingCompleted': updatedUser.onboardingCompleted,
      },
      mutationId: 'profile_${_uuid.v4()}',
    );
    if (res != null && res['user'] is Map) {
      _currentUser =
          AppUser.fromMap((res['user'] as Map).cast<String, dynamic>());
      _emitAll();
      await _saveLocalState(updatedUser.uid);
    }
  }

  @override
  Future<void> signOut() async {
    await _authClient.signOut();
    await _clearInMemoryState();
    _emitAll();
  }

  @override
  Future<void> deleteAccount() async {
    final uid = _currentUser?.uid;
    await _apiClient.deleteJson('/v1/me');
    try {
      final prefs = await _prefsFactory();
      if (uid != null && uid.isNotEmpty) {
        await prefs.remove(_cacheKey(uid));
        await prefs.remove(_queueKey(uid));
      }
      await prefs.remove(_lastUidPrefsKey);
    } catch (_) {
      // Non-fatal if prefs unavailable.
    }
    await _authClient.clearLocalSession();
    await _clearInMemoryState();
    _emitAll();
  }

  // ---------------------------------------------------------------------------
  // WalletRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<List<Wallet>> watchWallets(String uid) async* {
    if (!_initialized) await initialize();
    yield List.unmodifiable(_wallets);
    yield* _walletsCtrl.stream;
  }

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid) async* {
    if (!_initialized) await initialize();
    final sorted = [..._transactions]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    yield List.unmodifiable(sorted);
    yield* _txCtrl.stream;
  }

  @override
  Future<void> saveInitialWallets({
    required String uid,
    required List<Wallet> wallets,
  }) async {
    final now = DateTime.now();
    final updatedList = [..._wallets];
    for (final incoming in wallets) {
      final idx = updatedList.indexWhere((w) => w.id == incoming.id);
      final w = incoming.copyWith(createdAt: now, updatedAt: now);
      if (idx >= 0) {
        updatedList[idx] = w;
      } else {
        updatedList.add(w);
      }
    }
    _wallets = updatedList;
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'PUT',
      path: '/v1/wallets/initial',
      body: <String, dynamic>{
        'wallets': wallets.map(_walletPayload).toList(),
      },
      mutationId: 'init_wallets_${_uuid.v4()}',
    );
    if (res != null && res['wallets'] is List) {
      _wallets = (res['wallets'] as List)
          .whereType<Map>()
          .map((m) => Wallet.fromMap(m.cast<String, dynamic>()))
          .toList();
      _emitAll();
      await _saveLocalState(uid);
    }
  }

  @override
  Future<Wallet> createCustomWallet({
    required String uid,
    required String name,
    String? accountNumber,
    int initialBalancePaisa = 0,
    int? customColorValue,
  }) async {
    final id = 'wallet_${_uuid.v4().substring(0, 8)}';
    final now = DateTime.now();
    final localWallet = Wallet(
      id: id,
      name: name.trim(),
      type: WalletType.custom,
      balancePaisa: initialBalancePaisa,
      accountNumber: accountNumber,
      customColorValue: customColorValue,
      createdAt: now,
      updatedAt: now,
    );
    _wallets = [..._wallets, localWallet];
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/wallets',
      body: <String, dynamic>{
        'id': id,
        'name': name.trim(),
        'accountNumber': accountNumber,
        'initialBalancePaisa': initialBalancePaisa,
        'customColorValue': customColorValue,
      },
      mutationId: id,
    );
    if (res != null && res['wallet'] is Map) {
      final serverWallet =
          Wallet.fromMap((res['wallet'] as Map).cast<String, dynamic>());
      _replaceWallet(serverWallet);
      _emitAll();
      await _saveLocalState(uid);
      return serverWallet;
    }
    return localWallet;
  }

  @override
  Future<void> logExpense({
    required String uid,
    required String walletId,
    required int amountPaisa,
    required String categoryId,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime.now();
    final id = 'tx_${_uuid.v4()}';
    final tx = WalletTransaction(
      id: id,
      type: TransactionType.expense,
      amountPaisa: amountPaisa,
      walletId: walletId,
      categoryId: categoryId,
      note: note,
      countsTowardBudget: true,
      occurredAt: now,
      createdAt: now,
    );
    _adjustLocalWallet(walletId, -amountPaisa, now);
    _transactions = [tx, ..._transactions];
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/transactions/expense',
      body: <String, dynamic>{
        'id': id,
        'walletId': walletId,
        'amountPaisa': amountPaisa,
        'categoryId': categoryId,
        'note': note,
        'occurredAt': now.toUtc().toIso8601String(),
      },
      mutationId: id,
    );
    if (res != null) {
      _applyWalletAndTxResponse(res);
      _emitAll();
      await _saveLocalState(uid);
    }
  }

  @override
  Future<void> logIncome({
    required String uid,
    required String walletId,
    required int amountPaisa,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime.now();
    final id = 'tx_${_uuid.v4()}';
    final tx = WalletTransaction(
      id: id,
      type: TransactionType.income,
      amountPaisa: amountPaisa,
      walletId: walletId,
      note: note,
      countsTowardBudget: false,
      occurredAt: now,
      createdAt: now,
    );
    _adjustLocalWallet(walletId, amountPaisa, now);
    _transactions = [tx, ..._transactions];
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/transactions/income',
      body: <String, dynamic>{
        'id': id,
        'walletId': walletId,
        'amountPaisa': amountPaisa,
        'note': note,
        'occurredAt': now.toUtc().toIso8601String(),
      },
      mutationId: id,
    );
    if (res != null) {
      _applyWalletAndTxResponse(res);
      _emitAll();
      await _saveLocalState(uid);
    }
  }

  @override
  Future<void> transferBetweenWallets({
    required String uid,
    required String fromWalletId,
    required String toWalletId,
    required int transferAmountPaisa,
    int feePaisa = 0,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime.now();
    final id = 'tx_${_uuid.v4()}';
    final feeTxId = feePaisa > 0 ? 'tx_${_uuid.v4()}' : null;

    _adjustLocalWallet(fromWalletId, -(transferAmountPaisa + feePaisa), now);
    _adjustLocalWallet(toWalletId, transferAmountPaisa, now);

    final transferTx = WalletTransaction(
      id: id,
      type: TransactionType.transfer,
      amountPaisa: transferAmountPaisa,
      walletId: fromWalletId,
      toWalletId: toWalletId,
      note: note.isEmpty ? 'Wallet transfer' : note,
      countsTowardBudget: false,
      occurredAt: now,
      createdAt: now,
    );
    final newTxs = <WalletTransaction>[transferTx];
    if (feePaisa > 0 && feeTxId != null) {
      newTxs.add(
        WalletTransaction(
          id: feeTxId,
          type: TransactionType.transferFee,
          amountPaisa: feePaisa,
          walletId: fromWalletId,
          categoryId: DefaultCategories.feesCategoryId,
          note: note.isEmpty ? 'Cash-Out fee' : '$note (fee)',
          countsTowardBudget: true,
          occurredAt: now,
          createdAt: now,
        ),
      );
    }
    _transactions = [...newTxs, ..._transactions];
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/transactions/transfer',
      body: <String, dynamic>{
        'id': id,
        'feeTxId': ?feeTxId,
        'fromWalletId': fromWalletId,
        'toWalletId': toWalletId,
        'transferAmountPaisa': transferAmountPaisa,
        'feePaisa': feePaisa,
        'note': note,
        'occurredAt': now.toUtc().toIso8601String(),
      },
      mutationId: id,
    );
    if (res != null) {
      if (res['fromWallet'] is Map) {
        _replaceWallet(
          Wallet.fromMap((res['fromWallet'] as Map).cast<String, dynamic>()),
        );
      }
      if (res['toWallet'] is Map) {
        _replaceWallet(
          Wallet.fromMap((res['toWallet'] as Map).cast<String, dynamic>()),
        );
      }
      if (res['transactions'] is List) {
        for (final item in (res['transactions'] as List).whereType<Map>()) {
          _upsertTransaction(
            WalletTransaction.fromMap(item.cast<String, dynamic>()),
          );
        }
      }
      _emitAll();
      await _saveLocalState(uid);
    }
  }

  // ---------------------------------------------------------------------------
  // ContactRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<List<ContactPerson>> watchContacts(String uid) async* {
    if (!_initialized) await initialize();
    yield List.unmodifiable(_contacts);
    yield* _contactsCtrl.stream;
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
    final id = 'c_local_${_uuid.v4().substring(0, 8)}';
    final now = DateTime.now();
    final contact = ContactPerson(
      id: id,
      displayName: displayName.trim(),
      phoneNormalized: IdGenerator.normalizeBdPhone(phone),
      bkashNumber: IdGenerator.normalizeBdPhone(bkashNumber),
      roleTag: roleTag,
      isPinned: isPinned,
      createdAt: now,
    );
    _contacts = [..._contacts, contact];
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/contacts/offline',
      body: <String, dynamic>{
        'id': id,
        'displayName': contact.displayName,
        'phoneNormalized': contact.phoneNormalized,
        'bkashNumber': contact.bkashNumber,
        'roleTag': contact.roleTag,
        'isPinned': contact.isPinned,
      },
      mutationId: id,
    );
    if (res != null && res['contact'] is Map) {
      final serverContact =
          ContactPerson.fromMap((res['contact'] as Map).cast<String, dynamic>());
      _upsertContact(serverContact);
      _emitAll();
      await _saveLocalState(uid);
      return serverContact;
    }
    return contact;
  }

  @override
  Future<AppUser?> lookupAppUserByCodeOrPhone(String query) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) return null;
    final res = await _apiClient.getJson(
      '/v1/directory/lookup',
      queryParameters: <String, String>{'q': cleaned},
    );
    final raw = res['user'];
    if (raw is! Map) return null;
    return AppUser.fromMap(raw.cast<String, dynamic>());
  }

  @override
  Future<ContactPerson> linkAppUserContact({
    required AppUser currentUser,
    required AppUser targetUser,
    bool isPinned = true,
    String? roleTag,
  }) async {
    final connId = IdGenerator.connectionIdFor(currentUser.uid, targetUser.uid);
    final localContact = ContactPerson(
      id: 'c_${targetUser.uid}',
      displayName: targetUser.displayName,
      phoneNormalized: targetUser.phoneNormalized,
      bkashNumber: targetUser.bkashNumber,
      nagadNumber: targetUser.nagadNumber,
      isPinned: isPinned,
      linkedUid: targetUser.uid,
      connectionId: connId,
      shortCode: targetUser.shortCode,
      roleTag: roleTag,
      createdAt: DateTime.now(),
    );
    _upsertContact(localContact);
    _emitAll();
    await _saveLocalState(currentUser.uid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/contacts/link',
      body: <String, dynamic>{
        'targetUid': targetUser.uid,
        'isPinned': isPinned,
        'roleTag': ?roleTag,
      },
      mutationId: 'link_${targetUser.uid}_${_uuid.v4()}',
    );
    if (res != null && res['contact'] is Map) {
      final serverContact =
          ContactPerson.fromMap((res['contact'] as Map).cast<String, dynamic>());
      _upsertContact(serverContact);
      _emitAll();
      await _saveLocalState(currentUser.uid);
      return serverContact;
    }
    return localContact;
  }

  @override
  Future<void> togglePin({
    required String uid,
    required String contactId,
    required bool isPinned,
  }) async {
    _contacts = _contacts
        .map((c) => c.id == contactId ? c.copyWith(isPinned: isPinned) : c)
        .toList();
    _emitAll();
    await _saveLocalState(uid);

    await _sendOrEnqueue(
      method: 'PATCH',
      path: '/v1/contacts/${Uri.encodeComponent(contactId)}/pin',
      body: <String, dynamic>{'isPinned': isPinned},
      mutationId: 'pin_${contactId}_${_uuid.v4()}',
    );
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

    final idx = _contacts.indexWhere((c) => c.id == contactId);
    if (idx == -1) {
      throw StateError('Contact not found.');
    }
    final existing = _contacts[idx];
    final previousContacts = List<ContactPerson>.from(_contacts);

    final ContactPerson optimistic;
    final Map<String, dynamic> body;
    if (existing.isSyncedAppUser) {
      optimistic = existing.copyWith(
        roleTag: cleanedRole,
        clearRoleTag: cleanedRole == null,
        isPinned: isPinned ?? existing.isPinned,
      );
      body = <String, dynamic>{
        'roleTag': cleanedRole,
        'isPinned': ?isPinned,
      };
    } else {
      final normalizedPhone = IdGenerator.normalizeBdPhone(phone);
      final normalizedBkash = IdGenerator.normalizeBdPhone(bkashNumber);
      final normalizedNagad = IdGenerator.normalizeBdPhone(nagadNumber);
      optimistic = existing.copyWith(
        displayName: trimmedName,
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
      body = <String, dynamic>{
        'displayName': trimmedName,
        'phoneNormalized': normalizedPhone,
        'bkashNumber': normalizedBkash,
        'nagadNumber': normalizedNagad,
        'roleTag': cleanedRole,
        'isPinned': ?isPinned,
      };
    }

    _contacts = _contacts
        .map((c) => c.id == contactId ? optimistic : c)
        .toList();
    _emitAll();
    await _saveLocalState(uid);

    try {
      final res = await _sendOrEnqueue(
        method: 'PATCH',
        path: '/v1/contacts/${Uri.encodeComponent(contactId)}',
        body: body,
        mutationId: 'edit_contact_${contactId}_${_uuid.v4()}',
      );
      if (res != null && res['contact'] is Map) {
        final serverContact = ContactPerson.fromMap(
          (res['contact'] as Map).cast<String, dynamic>(),
        );
        _upsertContact(serverContact);
        _emitAll();
        await _saveLocalState(uid);
        return serverContact;
      }
      return optimistic;
    } on NeonApiException {
      _contacts = previousContacts;
      _emitAll();
      await _saveLocalState(uid);
      rethrow;
    } on NeonAuthException {
      _contacts = previousContacts;
      _emitAll();
      await _saveLocalState(uid);
      rethrow;
    }
  }

  @override
  Future<void> deleteContact({
    required String uid,
    required String contactId,
  }) async {
    final idx = _contacts.indexWhere((c) => c.id == contactId);
    if (idx == -1) return;
    final contact = _contacts[idx];

    var net = 0;
    var pendingCount = 0;
    for (final entry in _loans) {
      if (entry.isDeleted) continue;
      if (!LedgerCalculator.entryBelongsToContact(entry, contact)) continue;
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

    final previousContacts = List<ContactPerson>.from(_contacts);
    final previousLoans = List<LoanEntry>.from(_loans);

    _contacts = _contacts.where((c) => c.id != contactId).toList();
    _loans = _loans
        .where((e) => !LedgerCalculator.entryBelongsToContact(e, contact))
        .toList();
    _emitAll();
    await _saveLocalState(uid);

    try {
      await _sendOrEnqueue(
        method: 'DELETE',
        path: '/v1/contacts/${Uri.encodeComponent(contactId)}',
        body: const <String, dynamic>{},
        mutationId: 'del_contact_${contactId}_${_uuid.v4()}',
      );
    } on NeonApiException {
      _contacts = previousContacts;
      _loans = previousLoans;
      _emitAll();
      await _saveLocalState(uid);
      rethrow;
    } on NeonAuthException {
      _contacts = previousContacts;
      _loans = previousLoans;
      _emitAll();
      await _saveLocalState(uid);
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // LoanRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid) async* {
    if (!_initialized) await initialize();
    final sorted = [..._loans]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    yield List.unmodifiable(sorted);
    yield* _loansCtrl.stream;
  }

  @override
  Future<LoanEntry> recordLoan({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserIsLender,
    required int amountPaisa,
    String? walletId,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime.now();
    final id = 'loan_${_uuid.v4()}';
    final txId = walletId != null ? 'tx_${_uuid.v4()}' : null;
    final otherId = contact.linkedUid ?? 'local:${contact.id}';
    final isSynced = contact.isSyncedAppUser;

    final entry = LoanEntry(
      id: id,
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: isSynced ? [currentUid, contact.linkedUid!] : const [],
      lenderId: currentUserIsLender ? currentUid : otherId,
      borrowerId: currentUserIsLender ? otherId : currentUid,
      createdByUid: currentUid,
      entryType: LoanEntryType.loan,
      amountPaisa: amountPaisa,
      note: note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: isSynced
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: isSynced,
      occurredAt: now,
      createdAt: now,
      updatedAt: now,
    );

    _loans = [entry, ..._loans];
    if (walletId != null && txId != null) {
      final delta = currentUserIsLender ? -amountPaisa : amountPaisa;
      _adjustLocalWallet(walletId, delta, now);
      _transactions = [
        WalletTransaction(
          id: txId,
          type: currentUserIsLender
              ? TransactionType.loanOut
              : TransactionType.loanIn,
          amountPaisa: amountPaisa,
          walletId: walletId,
          note: note.isEmpty
              ? (currentUserIsLender
                  ? 'Lent to ${contact.displayName}'
                  : 'Borrowed from ${contact.displayName}')
              : note,
          linkedLoanEntryId: id,
          contactNameSnapshot: contact.displayName,
          countsTowardBudget: false,
          occurredAt: now,
          createdAt: now,
        ),
        ..._transactions,
      ];
    }
    _emitAll();
    await _saveLocalState(currentUid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/loans',
      body: <String, dynamic>{
        'id': id,
        'txId': ?txId,
        'contactId': contact.id,
        if (contact.connectionId != null) 'connectionId': contact.connectionId,
        if (contact.linkedUid != null) 'counterpartyUid': contact.linkedUid,
        'isLending': currentUserIsLender,
        'amountPaisa': amountPaisa,
        'walletId': ?walletId,
        'note': note,
        'occurredAt': now.toUtc().toIso8601String(),
      },
      mutationId: id,
    );
    if (res != null) {
      final serverLoan = _applyLoanMutationResponse(res);
      _emitAll();
      await _saveLocalState(currentUid);
      if (serverLoan != null) return serverLoan;
    }
    return entry;
  }

  @override
  Future<LoanEntry> recordRepayment({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserPaidBack,
    required int amountPaisa,
    String? walletId,
    bool isFullSettlement = false,
    String note = '',
    DateTime? occurredAt,
  }) async {
    final now = occurredAt ?? DateTime.now();
    final id = 'repay_${_uuid.v4()}';
    final txId = walletId != null ? 'tx_${_uuid.v4()}' : null;
    final otherId = contact.linkedUid ?? 'local:${contact.id}';
    final isSynced = contact.isSyncedAppUser;
    final isReceiving = !currentUserPaidBack;

    final entry = LoanEntry(
      id: id,
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: isSynced ? [currentUid, contact.linkedUid!] : const [],
      lenderId: isReceiving ? currentUid : otherId,
      borrowerId: isReceiving ? otherId : currentUid,
      createdByUid: currentUid,
      entryType:
          isFullSettlement ? LoanEntryType.settlement : LoanEntryType.repayment,
      amountPaisa: amountPaisa,
      note: note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: isSynced
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: isSynced,
      occurredAt: now,
      createdAt: now,
      updatedAt: now,
    );

    _loans = [entry, ..._loans];
    if (walletId != null && txId != null) {
      final delta = isReceiving ? amountPaisa : -amountPaisa;
      _adjustLocalWallet(walletId, delta, now);
      _transactions = [
        WalletTransaction(
          id: txId,
          type: isReceiving
              ? TransactionType.repaymentIn
              : TransactionType.repaymentOut,
          amountPaisa: amountPaisa,
          walletId: walletId,
          note: note.isEmpty
              ? (isReceiving
                  ? 'Repayment from ${contact.displayName}'
                  : 'Paid back ${contact.displayName}')
              : note,
          linkedLoanEntryId: id,
          contactNameSnapshot: contact.displayName,
          countsTowardBudget: false,
          occurredAt: now,
          createdAt: now,
        ),
        ..._transactions,
      ];
    }
    _emitAll();
    await _saveLocalState(currentUid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/loans/repay',
      body: <String, dynamic>{
        'id': id,
        'txId': ?txId,
        'contactId': contact.id,
        if (contact.connectionId != null) 'connectionId': contact.connectionId,
        if (contact.linkedUid != null) 'counterpartyUid': contact.linkedUid,
        'isReceiving': isReceiving,
        'amountPaisa': amountPaisa,
        'walletId': ?walletId,
        'note': note,
        'isFullSettlement': isFullSettlement,
        'occurredAt': now.toUtc().toIso8601String(),
      },
      mutationId: id,
    );
    if (res != null) {
      final serverLoan = _applyLoanMutationResponse(res);
      _emitAll();
      await _saveLocalState(currentUid);
      if (serverLoan != null) return serverLoan;
    }
    return entry;
  }

  @override
  Future<void> resolveCounterpartyImpact({
    required String currentUid,
    required LoanEntry entry,
    required CounterpartyResolution resolution,
    String? targetWalletId,
    String? expenseCategoryId,
  }) async {
    final now = DateTime.now();
    final txId = resolution == CounterpartyResolution.dismissed
        ? null
        : 'tx_${_uuid.v4()}';

    _loans = _loans
        .map(
          (l) => l.id == entry.id
              ? l.copyWith(counterpartyResolution: resolution, updatedAt: now)
              : l,
        )
        .toList();

    if (resolution == CounterpartyResolution.walletApplied &&
        targetWalletId != null &&
        txId != null) {
      final isLoan = entry.entryType == LoanEntryType.loan;
      final isCallerLender = entry.lenderId == currentUid;
      final int delta;
      final TransactionType txType;
      if (isLoan) {
        delta = isCallerLender ? -entry.amountPaisa : entry.amountPaisa;
        txType =
            isCallerLender ? TransactionType.loanOut : TransactionType.loanIn;
      } else {
        delta = isCallerLender ? entry.amountPaisa : -entry.amountPaisa;
        txType = isCallerLender
            ? TransactionType.repaymentIn
            : TransactionType.repaymentOut;
      }
      _adjustLocalWallet(targetWalletId, delta, now);
      _transactions = [
        WalletTransaction(
          id: txId,
          type: txType,
          amountPaisa: entry.amountPaisa,
          walletId: targetWalletId,
          note: entry.note,
          linkedLoanEntryId: entry.id,
          countsTowardBudget: false,
          occurredAt: now,
          createdAt: now,
        ),
        ..._transactions,
      ];
    } else if (resolution == CounterpartyResolution.expenseLogged &&
        txId != null) {
      _transactions = [
        WalletTransaction(
          id: txId,
          type: TransactionType.expense,
          amountPaisa: entry.amountPaisa,
          walletId: 'paid_on_credit',
          categoryId: expenseCategoryId ?? 'tong_snacks',
          note: entry.note.isEmpty
              ? 'Paid on my behalf (credit)'
              : '${entry.note} (paid by friend)',
          linkedLoanEntryId: entry.id,
          countsTowardBudget: true,
          occurredAt: now,
          createdAt: now,
        ),
        ..._transactions,
      ];
    }

    _emitAll();
    await _saveLocalState(currentUid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/loans/${Uri.encodeComponent(entry.id)}/resolve',
      body: <String, dynamic>{
        'resolution': resolution.wireValue,
        if (resolution == CounterpartyResolution.walletApplied &&
            targetWalletId != null)
          'targetWalletId': targetWalletId,
        if (resolution == CounterpartyResolution.expenseLogged)
          'categoryId': expenseCategoryId ?? 'tong_snacks',
        'txId': ?txId,
      },
      mutationId: 'resolve_${entry.id}_${_uuid.v4()}',
    );
    if (res != null) {
      _applyLoanMutationResponse(res);
      _emitAll();
      await _saveLocalState(currentUid);
    }
  }

  @override
  Future<void> flagDispute({
    required String currentUid,
    required LoanEntry entry,
    required String reason,
  }) async {
    final now = DateTime.now();
    _loans = _loans
        .map(
          (l) => l.id == entry.id
              ? l.copyWith(isDisputed: true, disputeReason: reason, updatedAt: now)
              : l,
        )
        .toList();
    _emitAll();
    await _saveLocalState(currentUid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/loans/${Uri.encodeComponent(entry.id)}/dispute',
      body: <String, dynamic>{
        'reason': reason,
        'isSharedSynced': entry.isSharedSynced,
      },
      mutationId: 'dispute_${entry.id}_${_uuid.v4()}',
    );
    if (res != null) {
      _applyLoanMutationResponse(res);
      _emitAll();
      await _saveLocalState(currentUid);
    }
  }

  @override
  Future<void> softDeleteEntry({
    required String currentUid,
    required LoanEntry entry,
  }) async {
    final now = DateTime.now();
    _loans = _loans
        .map(
          (l) => l.id == entry.id
              ? l.copyWith(isDeleted: true, updatedAt: now)
              : l,
        )
        .toList();

    // Reverse any linked local wallet transactions for this user.
    final linkedTxs =
        _transactions.where((t) => t.linkedLoanEntryId == entry.id).toList();
    for (final tx in linkedTxs) {
      if (tx.walletId != 'paid_on_credit') {
        final reverseDelta = switch (tx.type) {
          TransactionType.loanOut ||
          TransactionType.repaymentOut =>
            tx.amountPaisa,
          TransactionType.loanIn ||
          TransactionType.repaymentIn =>
            -tx.amountPaisa,
          _ => 0,
        };
        if (reverseDelta != 0) {
          _adjustLocalWallet(tx.walletId, reverseDelta, now);
        }
      }
    }
    _transactions =
        _transactions.where((t) => t.linkedLoanEntryId != entry.id).toList();

    _emitAll();
    await _saveLocalState(currentUid);

    final res = await _sendOrEnqueue(
      method: 'POST',
      path: '/v1/loans/${Uri.encodeComponent(entry.id)}/delete',
      body: <String, dynamic>{'isSharedSynced': entry.isSharedSynced},
      mutationId: 'delete_${entry.id}_${_uuid.v4()}',
    );
    if (res != null) {
      _applyLoanMutationResponse(res);
      _emitAll();
      await _saveLocalState(currentUid);
    }
  }

  // ---------------------------------------------------------------------------
  // BudgetRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  }) async* {
    if (!_initialized) await initialize();
    yield _resolveActiveBudget(cycleStartDay);
    yield* _budgetCtrl.stream.map((_) => _resolveActiveBudget(cycleStartDay));
  }

  BudgetPlan _resolveActiveBudget(int cycleStartDay) {
    final window = LedgerCalculator.activeCycleWindow(
      referenceDate: DateTime.now(),
      cycleStartDay: cycleStartDay,
    );
    final exact = _budgetPlans[window.cycleKey];
    if (exact != null && exact.totalLimitPaisa > 0) {
      return exact;
    }

    BudgetPlan? latestNonZero;
    for (final plan in _budgetPlans.values) {
      if (plan.totalLimitPaisa <= 0) continue;
      if (latestNonZero == null ||
          plan.startDate.isAfter(latestNonZero.startDate)) {
        latestNonZero = plan;
      }
    }
    if (latestNonZero != null) {
      return BudgetPlan(
        cycleKey: window.cycleKey,
        totalLimitPaisa: latestNonZero.totalLimitPaisa,
        startDate: window.startDate,
        endDate: window.endDate,
        categoryLimitsPaisa: latestNonZero.categoryLimitsPaisa,
      );
    }

    return exact ??
        BudgetPlan(
          cycleKey: window.cycleKey,
          totalLimitPaisa: 600000,
          startDate: window.startDate,
          endDate: window.endDate,
          categoryLimitsPaisa: const <String, int>{},
        );
  }

  @override
  Future<void> saveBudgetPlan({
    required String uid,
    required BudgetPlan plan,
  }) async {
    _budgetPlans = {..._budgetPlans, plan.cycleKey: plan};
    _emitAll();
    await _saveLocalState(uid);

    final res = await _sendOrEnqueue(
      method: 'PUT',
      path: '/v1/budgets/${Uri.encodeComponent(plan.cycleKey)}',
      body: <String, dynamic>{
        'totalLimitPaisa': plan.totalLimitPaisa,
        'startDate': plan.startDate.toUtc().toIso8601String(),
        'endDate': plan.endDate.toUtc().toIso8601String(),
        'categoryLimitsPaisa': plan.categoryLimitsPaisa,
      },
      mutationId: 'budget_${plan.cycleKey}_${_uuid.v4()}',
    );
    if (res != null && res['budgetPlan'] is Map) {
      final serverPlan =
          BudgetPlan.fromMap((res['budgetPlan'] as Map).cast<String, dynamic>());
      _budgetPlans = {..._budgetPlans, serverPlan.cycleKey: serverPlan};
      _emitAll();
      await _saveLocalState(uid);
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  void _adjustLocalWallet(String walletId, int deltaPaisa, DateTime now) {
    _wallets = _wallets
        .map(
          (w) => w.id == walletId
              ? w.copyWith(
                  balancePaisa: w.balancePaisa + deltaPaisa,
                  updatedAt: now,
                )
              : w,
        )
        .toList();
  }

  void _replaceWallet(Wallet wallet) {
    final idx = _wallets.indexWhere((w) => w.id == wallet.id);
    if (idx >= 0) {
      final copy = [..._wallets];
      copy[idx] = wallet;
      _wallets = copy;
    } else {
      _wallets = [..._wallets, wallet];
    }
  }

  void _upsertTransaction(WalletTransaction tx) {
    final idx = _transactions.indexWhere((t) => t.id == tx.id);
    if (idx >= 0) {
      final copy = [..._transactions];
      copy[idx] = tx;
      _transactions = copy;
    } else {
      _transactions = [tx, ..._transactions];
    }
  }

  void _upsertContact(ContactPerson contact) {
    final idx = _contacts.indexWhere((c) => c.id == contact.id);
    if (idx >= 0) {
      final copy = [..._contacts];
      copy[idx] = contact;
      _contacts = copy;
    } else {
      _contacts = [..._contacts, contact];
    }
  }

  void _applyWalletAndTxResponse(Map<String, dynamic> res) {
    if (res['wallet'] is Map) {
      _replaceWallet(
        Wallet.fromMap((res['wallet'] as Map).cast<String, dynamic>()),
      );
    }
    if (res['transaction'] is Map) {
      _upsertTransaction(
        WalletTransaction.fromMap(
          (res['transaction'] as Map).cast<String, dynamic>(),
        ),
      );
    }
  }

  LoanEntry? _applyLoanMutationResponse(Map<String, dynamic> res) {
    _applyWalletAndTxResponse(res);
    if (res['loan'] is Map) {
      final serverLoan =
          LoanEntry.fromMap((res['loan'] as Map).cast<String, dynamic>());
      final idx = _loans.indexWhere((l) => l.id == serverLoan.id);
      if (idx >= 0) {
        final copy = [..._loans];
        copy[idx] = serverLoan;
        _loans = copy;
      } else {
        _loans = [serverLoan, ..._loans];
      }
      return serverLoan;
    }
    return null;
  }

  static Map<String, dynamic> _walletPayload(Wallet w) => <String, dynamic>{
        'id': w.id,
        'name': w.name,
        'type': w.type.wireValue,
        'balancePaisa': w.balancePaisa,
        'accountNumber': w.accountNumber,
        'customColorValue': w.customColorValue,
        'isDefault': w.isDefault,
        'isArchived': w.isArchived,
      };

  static Map<String, dynamic> _walletToJson(Wallet w) => <String, dynamic>{
        ..._walletPayload(w),
        'createdAt': w.createdAt.toUtc().toIso8601String(),
        'updatedAt': w.updatedAt.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> _txToJson(WalletTransaction t) => <String, dynamic>{
        'id': t.id,
        'type': t.type.wireValue,
        'amountPaisa': t.amountPaisa,
        'walletId': t.walletId,
        'toWalletId': t.toWalletId,
        'categoryId': t.categoryId,
        'note': t.note,
        'linkedLoanEntryId': t.linkedLoanEntryId,
        'contactNameSnapshot': t.contactNameSnapshot,
        'countsTowardBudget': t.countsTowardBudget,
        'occurredAt': t.occurredAt.toUtc().toIso8601String(),
        'createdAt': t.createdAt.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> _contactToJson(ContactPerson c) =>
      <String, dynamic>{
        'id': c.id,
        'displayName': c.displayName,
        'phoneNormalized': c.phoneNormalized,
        'bkashNumber': c.bkashNumber,
        'nagadNumber': c.nagadNumber,
        'isPinned': c.isPinned,
        'linkedUid': c.linkedUid,
        'connectionId': c.connectionId,
        'shortCode': c.shortCode,
        'roleTag': c.roleTag,
        'createdAt': c.createdAt.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> _loanToJson(LoanEntry l) => <String, dynamic>{
        'id': l.id,
        'contactId': l.contactId,
        'connectionId': l.connectionId,
        'participantIds': l.participantIds,
        'lenderUid': l.lenderId,
        'borrowerUid': l.borrowerId,
        'createdByUid': l.createdByUid,
        'entryType': l.entryType.wireValue,
        'amountPaisa': l.amountPaisa,
        'note': l.note,
        'creatorWalletId': l.creatorWalletId,
        'counterpartyUid': l.counterpartyUid,
        'counterpartyResolution': l.counterpartyResolution.wireValue,
        'isSharedSynced': l.isSharedSynced,
        'isDisputed': l.isDisputed,
        'disputeReason': l.disputeReason,
        'isDeleted': l.isDeleted,
        'occurredAt': l.occurredAt.toUtc().toIso8601String(),
        'createdAt': l.createdAt.toUtc().toIso8601String(),
        'updatedAt': l.updatedAt.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> _budgetToJson(BudgetPlan b) => <String, dynamic>{
        'cycleKey': b.cycleKey,
        'totalLimitPaisa': b.totalLimitPaisa,
        'startDate': b.startDate.toUtc().toIso8601String(),
        'endDate': b.endDate.toUtc().toIso8601String(),
        'categoryLimitsPaisa': b.categoryLimitsPaisa,
      };
}
