import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_environment.dart';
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
import '../firebase/firestore_auth_repository.dart';
import '../firebase/firestore_budget_repository.dart';
import '../firebase/firestore_contact_repository.dart';
import '../firebase/firestore_loan_repository.dart';
import '../firebase/firestore_wallet_repository.dart';
import '../mock/hostel_seed_data.dart';
import '../mock/in_memory_repositories.dart';
import '../neon/neon_api_client.dart';
import '../neon/neon_auth_client.dart';
import '../neon/neon_sync_store.dart';

/// Overridden in `main.dart` once startup environment detection completes.
final appEnvironmentProvider = Provider<AppEnvironment>((ref) {
  return const AppEnvironment(
    backendMode: BackendMode.mockDemo,
    isFirebaseInitialized: false,
  );
});

/// Controls and persists Light / Dark / System theme mode across restarts.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String prefsKey = 'hisabmate_theme_mode';

  bool _mutatedByUser = false;

  @override
  ThemeMode build() {
    _mutatedByUser = false;
    unawaited(_restorePersistedTheme());
    return ThemeMode.light;
  }

  Future<void> _restorePersistedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _mutatedByUser) return;
      final raw = prefs.getString(prefsKey);
      final restored = _decodeThemeMode(raw);
      if (restored != null && state != restored) {
        state = restored;
      }
    } catch (_) {
      // Ignore if SharedPreferences is unavailable in isolated tests.
    }
  }

  void setThemeMode(ThemeMode mode) {
    _mutatedByUser = true;
    state = mode;
    unawaited(_persistThemeMode(mode));
  }

  void toggleLightDark() {
    setThemeMode(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }

  Future<void> _persistThemeMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, _encodeThemeMode(mode));
    } catch (_) {
      // Ignore persistence failures gracefully.
    }
  }

  static String _encodeThemeMode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  static ThemeMode? _decodeThemeMode(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => null,
    };
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Persisted onboarding tour completion and Remember Me email state.
class AuthIntroState {
  const AuthIntroState({
    this.hasSeenIntro = false,
    this.rememberedEmail = '',
    this.rememberMe = true,
  });

  final bool hasSeenIntro;
  final String rememberedEmail;
  final bool rememberMe;

  AuthIntroState copyWith({
    bool? hasSeenIntro,
    String? rememberedEmail,
    bool? rememberMe,
  }) {
    return AuthIntroState(
      hasSeenIntro: hasSeenIntro ?? this.hasSeenIntro,
      rememberedEmail: rememberedEmail ?? this.rememberedEmail,
      rememberMe: rememberMe ?? this.rememberMe,
    );
  }
}

/// Optional synchronous seed populated in `main.dart` before `runApp` so
/// returning users land directly on the Login screen on Frame 0.
final initialAuthIntroStateProvider = Provider<AuthIntroState?>((ref) => null);

class AuthIntroNotifier extends Notifier<AuthIntroState> {
  static const String introSeenPrefsKey = 'hisabmate_auth_intro_seen';
  static const String rememberedEmailPrefsKey = 'hisabmate_remembered_email';

  bool _mutated = false;

  static AuthIntroState readFromPrefs(SharedPreferences prefs) {
    final explicitSeen = prefs.getBool(introSeenPrefsKey);
    final remembered =
        (prefs.getString(rememberedEmailPrefsKey) ?? '').trim();
    final hasExistingFootprint = remembered.isNotEmpty ||
        prefs.containsKey(NeonAuthClient.sessionCookiePrefsKey) ||
        prefs.getKeys().any(
              (k) =>
                  k == ThemeModeNotifier.prefsKey ||
                  k.startsWith('hisabmate_neon_cache_'),
            );
    return AuthIntroState(
      hasSeenIntro: explicitSeen ?? hasExistingFootprint,
      rememberedEmail: remembered,
      rememberMe: true,
    );
  }

  @override
  AuthIntroState build() {
    _mutated = false;
    final seeded = ref.watch(initialAuthIntroStateProvider);
    if (seeded != null) return seeded;
    unawaited(_restoreFromPrefs());
    return const AuthIntroState();
  }

  Future<void> _restoreFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _mutated) return;
      final restored = readFromPrefs(prefs);
      if (state.hasSeenIntro != restored.hasSeenIntro ||
          state.rememberedEmail != restored.rememberedEmail) {
        state = restored;
      }
    } catch (_) {
      // Ignore if SharedPreferences is unavailable in isolated tests.
    }
  }

  Future<void> markIntroSeen() async {
    _mutated = true;
    state = state.copyWith(hasSeenIntro: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(introSeenPrefsKey, true);
    } catch (_) {
      // Ignore persistence failures gracefully.
    }
  }

  void setRememberMe(bool value) {
    _mutated = true;
    state = state.copyWith(rememberMe: value);
  }

  Future<void> recordSuccessfulAuth({
    String? email,
    bool? rememberMe,
  }) async {
    _mutated = true;
    final shouldRemember = rememberMe ?? state.rememberMe;
    final cleanEmail = (email ?? '').trim();
    final nextEmail = shouldRemember
        ? (cleanEmail.isNotEmpty ? cleanEmail : state.rememberedEmail)
        : '';
    state = state.copyWith(
      hasSeenIntro: true,
      rememberMe: shouldRemember,
      rememberedEmail: nextEmail,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(introSeenPrefsKey, true);
      if (shouldRemember && nextEmail.isNotEmpty) {
        await prefs.setString(rememberedEmailPrefsKey, nextEmail);
      } else if (!shouldRemember) {
        await prefs.remove(rememberedEmailPrefsKey);
      }
    } catch (_) {
      // Ignore persistence failures gracefully.
    }
  }
}

final authIntroProvider =
    NotifierProvider<AuthIntroNotifier, AuthIntroState>(
  AuthIntroNotifier.new,
);

/// Allows switching into Hostel Demo Mode at runtime even when
/// `BackendMode.neonLive` or `BackendMode.firebaseLive` is active.
class DemoModeOverrideNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setEnabled(bool enabled) => state = enabled;
}

final demoModeOverrideProvider =
    NotifierProvider<DemoModeOverrideNotifier, bool>(
  DemoModeOverrideNotifier.new,
);

/// Singleton in-memory hostel store used whenever `BackendMode.mockDemo` is active
/// (and in widget/integration tests).
final inMemoryStoreProvider = Provider<InMemoryHostelStore>((ref) {
  return InMemoryHostelStore();
});

/// Live Neon Auth + API + Offline-First Sync Store providers.
final neonAuthClientProvider = Provider<NeonAuthClient>((ref) {
  return NeonAuthClient();
});

final neonApiClientProvider = Provider<NeonApiClient>((ref) {
  return NeonApiClient(authClient: ref.watch(neonAuthClientProvider));
});

final neonSyncStoreProvider = Provider<NeonSyncStore>((ref) {
  return NeonSyncStore(
    authClient: ref.watch(neonAuthClientProvider),
    apiClient: ref.watch(neonApiClientProvider),
  );
});

bool _useNeonBackend(AppEnvironment env, bool demoOverride) {
  return env.isNeonLive && !demoOverride;
}

bool _useFirebaseBackend(AppEnvironment env, bool demoOverride) {
  return env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride;
}

// -----------------------------------------------------------------------------
// Repository Dependency Injection Providers
// -----------------------------------------------------------------------------

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider);
  }
  if (_useFirebaseBackend(env, demoOverride)) {
    return FirestoreAuthRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider);
  }
  if (_useFirebaseBackend(env, demoOverride)) {
    return FirestoreWalletRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider);
  }
  if (_useFirebaseBackend(env, demoOverride)) {
    return FirestoreContactRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final loanRepositoryProvider = Provider<LoanRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider);
  }
  if (_useFirebaseBackend(env, demoOverride)) {
    return FirestoreLoanRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider);
  }
  if (_useFirebaseBackend(env, demoOverride)) {
    return FirestoreBudgetRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

/// Reactive Neon sync status (shows idle in Demo/local modes).
final syncStatusProvider = StreamProvider<SyncStatusSnapshot>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    return ref.watch(neonSyncStoreProvider).watchSyncStatus();
  }
  return Stream<SyncStatusSnapshot>.value(const SyncStatusSnapshot());
});

/// Triggers a manual sync / pull-to-refresh against Neon when live.
final syncRefreshProvider = Provider<Future<void> Function()>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    final store = ref.watch(neonSyncStoreProvider);
    return store.syncNow;
  }
  return () async {};
});

/// Atomically completes the First-Time Setup Wizard across Neon, Firestore, or Mock.
final completeSetupWizardProvider = Provider<
    Future<void> Function({
      required AppUser updatedUser,
      required List<Wallet> wallets,
      required BudgetPlan budgetPlan,
    })>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (_useNeonBackend(env, demoOverride)) {
    final store = ref.watch(neonSyncStoreProvider);
    return store.completeSetupWizard;
  }

  final authRepo = ref.watch(authRepositoryProvider);
  final walletRepo = ref.watch(walletRepositoryProvider);
  final budgetRepo = ref.watch(budgetRepositoryProvider);

  return ({
    required AppUser updatedUser,
    required List<Wallet> wallets,
    required BudgetPlan budgetPlan,
  }) async {
    final finalized = updatedUser.copyWith(onboardingCompleted: true);
    await walletRepo.saveInitialWallets(uid: finalized.uid, wallets: wallets);
    await budgetRepo.saveBudgetPlan(uid: finalized.uid, plan: budgetPlan);
    await authRepo.updateProfile(finalized);
  };
});

// -----------------------------------------------------------------------------
// Reactive Streams & Computed Financial Selectors (Consumed by UI Screens)
// -----------------------------------------------------------------------------

final currentUserProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).watchCurrentUser();
});

bool _isUnauthenticatedLiveSession(Ref ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (!env.isLiveMode || demoOverride) {
    return false;
  }
  final user = switch (ref.watch(currentUserProvider)) {
    AsyncData(:final value) => value,
    _ => null,
  };
  return user == null;
}

final activeUidProvider = Provider<String>((ref) {
  final authAsync = ref.watch(currentUserProvider);
  return switch (authAsync) {
    AsyncData(:final value) when value != null => value.uid,
    _ => HostelSeedData.demoUser.uid,
  };
});

final walletsStreamProvider = StreamProvider<List<Wallet>>((ref) {
  if (_isUnauthenticatedLiveSession(ref)) {
    return Stream.value(const <Wallet>[]);
  }
  final uid = ref.watch(activeUidProvider);
  return ref.watch(walletRepositoryProvider).watchWallets(uid);
});

final totalAvailableBalanceProvider = Provider<int>((ref) {
  final walletsAsync = ref.watch(walletsStreamProvider);
  return switch (walletsAsync) {
    AsyncData(:final value) => LedgerCalculator.totalAvailableWalletsPaisa(value),
    _ => 0,
  };
});

final transactionsStreamProvider = StreamProvider<List<WalletTransaction>>((ref) {
  if (_isUnauthenticatedLiveSession(ref)) {
    return Stream.value(const <WalletTransaction>[]);
  }
  final uid = ref.watch(activeUidProvider);
  return ref.watch(walletRepositoryProvider).watchTransactions(uid);
});

final contactsStreamProvider = StreamProvider<List<ContactPerson>>((ref) {
  if (_isUnauthenticatedLiveSession(ref)) {
    return Stream.value(const <ContactPerson>[]);
  }
  final uid = ref.watch(activeUidProvider);
  return ref.watch(contactRepositoryProvider).watchContacts(uid);
});

final pinnedContactsProvider = Provider<List<ContactPerson>>((ref) {
  final contactsAsync = ref.watch(contactsStreamProvider);
  return switch (contactsAsync) {
    AsyncData(:final value) => value.where((c) => c.isPinned).toList(),
    _ => const <ContactPerson>[],
  };
});

final allLoanEntriesStreamProvider = StreamProvider<List<LoanEntry>>((ref) {
  if (_isUnauthenticatedLiveSession(ref)) {
    return Stream.value(const <LoanEntry>[]);
  }
  final uid = ref.watch(activeUidProvider);
  return ref.watch(loanRepositoryProvider).watchAllLoanEntries(uid);
});

final debtSummaryProvider = Provider<OverallDebtSummary>((ref) {
  final uid = ref.watch(activeUidProvider);
  final contacts = switch (ref.watch(contactsStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <ContactPerson>[],
  };
  final entries = switch (ref.watch(allLoanEntriesStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <LoanEntry>[],
  };

  return LedgerCalculator.computeDebtSummary(
    viewerUid: uid,
    contacts: contacts,
    allEntries: entries,
  );
});

final activeBudgetStreamProvider = StreamProvider<BudgetPlan>((ref) {
  if (_isUnauthenticatedLiveSession(ref)) {
    return const Stream<BudgetPlan>.empty();
  }
  final uid = ref.watch(activeUidProvider);
  final cycleStartDay = switch (ref.watch(currentUserProvider)) {
    AsyncData(:final value) when value != null => value.budgetCycleStartDay,
    _ => 1,
  };
  return ref.watch(budgetRepositoryProvider).watchActiveBudget(
        uid: uid,
        cycleStartDay: cycleStartDay,
      );
});

final budgetStatusProvider = Provider<BudgetStatusSummary?>((ref) {
  final plan = switch (ref.watch(activeBudgetStreamProvider)) {
    AsyncData(:final value) => value,
    _ => null,
  };
  if (plan == null) return null;

  final txs = switch (ref.watch(transactionsStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <WalletTransaction>[],
  };

  return LedgerCalculator.computeBudgetStatus(
    plan: plan,
    transactions: txs,
    now: DateTime.now(),
  );
});
