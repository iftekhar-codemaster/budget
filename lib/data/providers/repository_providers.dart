import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Overridden in `main.dart` once startup environment detection completes.
final appEnvironmentProvider = Provider<AppEnvironment>((ref) {
  return const AppEnvironment(
    backendMode: BackendMode.mockDemo,
    isFirebaseInitialized: false,
  );
});

/// Controls Light / Dark / System theme mode across the app.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void setThemeMode(ThemeMode mode) => state = mode;

  void toggleLightDark() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Allows switching into Hostel Demo Mode at runtime even when
/// `BackendMode.firebaseLive` is configured.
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

// -----------------------------------------------------------------------------
// Repository Dependency Injection Providers
// -----------------------------------------------------------------------------

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride) {
    return FirestoreAuthRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride) {
    return FirestoreWalletRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride) {
    return FirestoreContactRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final loanRepositoryProvider = Provider<LoanRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride) {
    return FirestoreLoanRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode == BackendMode.firebaseLive &&
      env.isFirebaseInitialized &&
      !demoOverride) {
    return FirestoreBudgetRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

// -----------------------------------------------------------------------------
// Reactive Streams & Computed Financial Selectors (Consumed by UI Screens)
// -----------------------------------------------------------------------------

final currentUserProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).watchCurrentUser();
});

bool _isUnauthenticatedFirebaseLive(Ref ref) {
  final env = ref.watch(appEnvironmentProvider);
  final demoOverride = ref.watch(demoModeOverrideProvider);
  if (env.backendMode != BackendMode.firebaseLive ||
      !env.isFirebaseInitialized ||
      demoOverride) {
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
  if (_isUnauthenticatedFirebaseLive(ref)) {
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
  if (_isUnauthenticatedFirebaseLive(ref)) {
    return Stream.value(const <WalletTransaction>[]);
  }
  final uid = ref.watch(activeUidProvider);
  return ref.watch(walletRepositoryProvider).watchTransactions(uid);
});

final contactsStreamProvider = StreamProvider<List<ContactPerson>>((ref) {
  if (_isUnauthenticatedFirebaseLive(ref)) {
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
  if (_isUnauthenticatedFirebaseLive(ref)) {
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
  if (_isUnauthenticatedFirebaseLive(ref)) {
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
