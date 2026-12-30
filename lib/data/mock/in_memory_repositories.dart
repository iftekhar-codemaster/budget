import 'dart:async';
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
import 'hostel_seed_data.dart';

/// Shared reactive in-memory store implementing all 5 domain repositories.
///
/// Guarantees identical business rules to the Firestore repositories:
/// - Integer paisa balances
/// - Smart Wallet Coupling (`loanOut`/`repaymentOut` NEVER count toward budget!)
/// - bKash/Nagad Cash-Out fee split (`transferFee` counts toward budget!)
/// - Counterparty 1-tap resolution (`walletApplied` vs `expenseLogged` vs `dismissed`)
class InMemoryHostelStore
    implements
        AuthRepository,
        WalletRepository,
        ContactRepository,
        LoanRepository,
        BudgetRepository {
  InMemoryHostelStore({DateTime? seedClock}) {
    final now = seedClock ?? DateTime.now();
    _currentUser = HostelSeedData.demoUser;
    _directory.addAll(HostelSeedData.discoverableHostelDirectory);
    _wallets.addAll(HostelSeedData.initialWallets(now));
    _contacts.addAll(HostelSeedData.initialContacts(now));
    _loans.addAll(HostelSeedData.initialLoans(now));
    _transactions.addAll(HostelSeedData.initialTransactions(now));
    _activeBudget = HostelSeedData.initialBudget(now);
  }

  final Uuid _uuid = const Uuid();

  AppUser? _currentUser;
  final List<AppUser> _directory = [];
  final List<Wallet> _wallets = [];
  final List<WalletTransaction> _transactions = [];
  final List<ContactPerson> _contacts = [];
  final List<LoanEntry> _loans = [];
  late BudgetPlan _activeBudget;

  final _userCtrl = StreamController<AppUser?>.broadcast();
  final _walletsCtrl = StreamController<List<Wallet>>.broadcast();
  final _txCtrl = StreamController<List<WalletTransaction>>.broadcast();
  final _contactsCtrl = StreamController<List<ContactPerson>>.broadcast();
  final _loansCtrl = StreamController<List<LoanEntry>>.broadcast();
  final _budgetCtrl = StreamController<BudgetPlan>.broadcast();

  Stream<T> _seedStream<T>(T Function() currentSnapshot, Stream<T> updates) async* {
    yield currentSnapshot();
    yield* updates;
  }

  void _emitWallets() => _walletsCtrl.add(List.unmodifiable(_wallets));

  void _emitTransactions() {
    final sorted = [..._transactions]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    _txCtrl.add(List.unmodifiable(sorted));
  }

  void _emitContacts() => _contactsCtrl.add(List.unmodifiable(_contacts));

  void _emitLoans() {
    final sorted = [..._loans]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    _loansCtrl.add(List.unmodifiable(sorted));
  }

  void _adjustWalletBalance(String walletId, int deltaPaisa, DateTime now) {
    final idx = _wallets.indexWhere((w) => w.id == walletId);
    if (idx == -1) return;
    final current = _wallets[idx];
    _wallets[idx] = current.copyWith(
      balancePaisa: current.balancePaisa + deltaPaisa,
      updatedAt: now,
    );
    _emitWallets();
  }

  // ---------------------------------------------------------------------------
  // AuthRepository
  // ---------------------------------------------------------------------------

  @override
  AppUser? get currentUserSync => _currentUser;

  @override
  Stream<AppUser?> watchCurrentUser() =>
      _seedStream(() => _currentUser, _userCtrl.stream);

  @override
  Future<AppUser> signInWithGoogle() async {
    _currentUser ??= HostelSeedData.demoUser;
    _userCtrl.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _currentUser = (_currentUser ?? HostelSeedData.demoUser).copyWith(
      email: email,
    );
    _userCtrl.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AppUser> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? phone,
    String? bkashNumber,
  }) async {
    final user = AppUser(
      uid: 'uid_${_uuid.v4().substring(0, 8)}',
      displayName: displayName,
      shortCode: IdGenerator.generateShortCode(),
      email: email,
      phoneNormalized: IdGenerator.normalizeBdPhone(phone),
      bkashNumber: IdGenerator.normalizeBdPhone(bkashNumber),
    );
    _currentUser = user;
    _directory.add(user);
    _userCtrl.add(_currentUser);
    return user;
  }

  @override
  Future<void> updateProfile(AppUser updatedUser) async {
    _currentUser = updatedUser;
    final dirIdx = _directory.indexWhere((u) => u.uid == updatedUser.uid);
    if (dirIdx >= 0) {
      _directory[dirIdx] = updatedUser;
    } else {
      _directory.add(updatedUser);
    }
    _userCtrl.add(_currentUser);
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _userCtrl.add(null);
  }

  @override
  Future<void> deleteAccount() async {
    final uid = _currentUser?.uid;
    if (uid != null) {
      _directory.removeWhere((u) => u.uid == uid);
    }
    _currentUser = null;
    _userCtrl.add(null);
  }

  // ---------------------------------------------------------------------------
  // WalletRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<List<Wallet>> watchWallets(String uid) =>
      _seedStream(() => List.unmodifiable(_wallets), _walletsCtrl.stream);

  @override
  Stream<List<WalletTransaction>> watchTransactions(String uid) => _seedStream(
        () {
          final sorted = [..._transactions]
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          return List.unmodifiable(sorted);
        },
        _txCtrl.stream,
      );

  @override
  Future<void> saveInitialWallets({
    required String uid,
    required List<Wallet> wallets,
  }) async {
    final now = DateTime.now();
    for (final incoming in wallets) {
      final idx = _wallets.indexWhere((w) => w.id == incoming.id);
      final updated = incoming.copyWith(createdAt: now, updatedAt: now);
      if (idx >= 0) {
        _wallets[idx] = updated;
      } else {
        _wallets.add(updated);
      }
    }
    final defaultIds = wallets.where((w) => w.isDefault).map((w) => w.id).toSet();
    if (defaultIds.isNotEmpty) {
      final chosenDefault = defaultIds.first;
      for (var i = 0; i < _wallets.length; i++) {
        final w = _wallets[i];
        final shouldBeDefault = w.id == chosenDefault;
        if (w.isDefault != shouldBeDefault) {
          _wallets[i] = w.copyWith(isDefault: shouldBeDefault, updatedAt: now);
        }
      }
    }
    _emitWallets();
  }

  @override
  Future<Wallet> createCustomWallet({
    required String uid,
    required String name,
    String? accountNumber,
    int initialBalancePaisa = 0,
    int? customColorValue,
  }) async {
    final now = DateTime.now();
    final wallet = Wallet(
      id: 'wallet_${_uuid.v4().substring(0, 8)}',
      name: name.trim(),
      type: WalletType.custom,
      balancePaisa: initialBalancePaisa,
      accountNumber: accountNumber,
      customColorValue: customColorValue,
      createdAt: now,
      updatedAt: now,
    );
    _wallets.add(wallet);
    _emitWallets();
    return wallet;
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
    if (amountPaisa <= 0) {
      throw ArgumentError('Expense amount must be positive.');
    }
    final now = DateTime.now();
    final ts = occurredAt ?? now;
    _adjustWalletBalance(walletId, -amountPaisa, now);
    _transactions.add(
      WalletTransaction(
        id: 'tx_${_uuid.v4()}',
        type: TransactionType.expense,
        amountPaisa: amountPaisa,
        walletId: walletId,
        categoryId: categoryId,
        note: note,
        countsTowardBudget: true,
        occurredAt: ts,
        createdAt: now,
      ),
    );
    _emitTransactions();
  }

  @override
  Future<void> logIncome({
    required String uid,
    required String walletId,
    required int amountPaisa,
    String note = '',
    DateTime? occurredAt,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError('Income amount must be positive.');
    }
    final now = DateTime.now();
    final ts = occurredAt ?? now;
    _adjustWalletBalance(walletId, amountPaisa, now);
    _transactions.add(
      WalletTransaction(
        id: 'tx_${_uuid.v4()}',
        type: TransactionType.income,
        amountPaisa: amountPaisa,
        walletId: walletId,
        note: note,
        countsTowardBudget: false,
        occurredAt: ts,
        createdAt: now,
      ),
    );
    _emitTransactions();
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
    if (fromWalletId == toWalletId) {
      throw ArgumentError('Source and destination wallets must differ.');
    }
    if (transferAmountPaisa <= 0 || feePaisa < 0) {
      throw ArgumentError('Invalid transfer or fee amount.');
    }

    final now = DateTime.now();
    final ts = occurredAt ?? now;

    // Deduct principal + fee from source (e.g., bKash -1018.50 Tk), add principal to destination (Cash +1000 Tk).
    _adjustWalletBalance(fromWalletId, -(transferAmountPaisa + feePaisa), now);
    _adjustWalletBalance(toWalletId, transferAmountPaisa, now);

    _transactions.add(
      WalletTransaction(
        id: 'tx_${_uuid.v4()}',
        type: TransactionType.transfer,
        amountPaisa: transferAmountPaisa,
        walletId: fromWalletId,
        toWalletId: toWalletId,
        note: note.isEmpty ? 'Wallet transfer / Cash-Out' : note,
        countsTowardBudget: false,
        occurredAt: ts,
        createdAt: now,
      ),
    );

    if (feePaisa > 0) {
      _transactions.add(
        WalletTransaction(
          id: 'tx_${_uuid.v4()}',
          type: TransactionType.transferFee,
          amountPaisa: feePaisa,
          walletId: fromWalletId,
          categoryId: DefaultCategories.feesCategoryId,
          note: note.isEmpty ? 'Cash-Out fee' : '$note (fee)',
          countsTowardBudget: true,
          occurredAt: ts,
          createdAt: now,
        ),
      );
    }

    _emitTransactions();
  }

  // ---------------------------------------------------------------------------
  // ContactRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<List<ContactPerson>> watchContacts(String uid) =>
      _seedStream(() => List.unmodifiable(_contacts), _contactsCtrl.stream);

  @override
  Future<ContactPerson> addOfflineContact({
    required String uid,
    required String displayName,
    String? phone,
    String? bkashNumber,
    String? roleTag,
    bool isPinned = false,
  }) async {
    final contact = ContactPerson(
      id: 'c_${_uuid.v4().substring(0, 8)}',
      displayName: displayName.trim(),
      phoneNormalized: IdGenerator.normalizeBdPhone(phone),
      bkashNumber: IdGenerator.normalizeBdPhone(bkashNumber),
      roleTag: roleTag,
      isPinned: isPinned,
      createdAt: DateTime.now(),
    );
    _contacts.add(contact);
    _emitContacts();
    return contact;
  }

  @override
  Future<AppUser?> lookupAppUserByCodeOrPhone(String query) async {
    final cleaned = query.trim().toUpperCase();
    final normalizedPhone = IdGenerator.normalizeBdPhone(query);

    for (final candidate in _directory) {
      if (candidate.shortCode.toUpperCase() == cleaned) {
        return candidate;
      }
      if (normalizedPhone != null &&
          normalizedPhone.isNotEmpty &&
          candidate.phoneNormalized == normalizedPhone) {
        return candidate;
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
    final existingIdx =
        _contacts.indexWhere((c) => c.linkedUid == targetUser.uid);
    if (existingIdx >= 0) {
      return _contacts[existingIdx];
    }

    final connectionId = IdGenerator.connectionIdFor(
      currentUser.uid,
      targetUser.uid,
    );
    final contact = ContactPerson(
      id: 'c_${_uuid.v4().substring(0, 8)}',
      displayName: targetUser.displayName,
      phoneNormalized: targetUser.phoneNormalized,
      bkashNumber: targetUser.bkashNumber,
      nagadNumber: targetUser.nagadNumber,
      isPinned: isPinned,
      linkedUid: targetUser.uid,
      connectionId: connectionId,
      shortCode: targetUser.shortCode,
      roleTag: roleTag ?? 'Hostel Mate',
      createdAt: DateTime.now(),
    );
    _contacts.add(contact);
    _emitContacts();
    return contact;
  }

  @override
  Future<void> togglePin({
    required String uid,
    required String contactId,
    required bool isPinned,
  }) async {
    final idx = _contacts.indexWhere((c) => c.id == contactId);
    if (idx == -1) return;
    _contacts[idx] = _contacts[idx].copyWith(isPinned: isPinned);
    _emitContacts();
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
    final ContactPerson updated;
    if (existing.isSyncedAppUser) {
      updated = existing.copyWith(
        roleTag: cleanedRole,
        clearRoleTag: cleanedRole == null,
        isPinned: isPinned ?? existing.isPinned,
      );
    } else {
      final normalizedPhone = IdGenerator.normalizeBdPhone(phone);
      final normalizedBkash = IdGenerator.normalizeBdPhone(bkashNumber);
      final normalizedNagad = IdGenerator.normalizeBdPhone(nagadNumber);
      updated = existing.copyWith(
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
    }
    _contacts[idx] = updated;
    _emitContacts();
    return updated;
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

    _contacts.removeAt(idx);
    if (!contact.isSyncedAppUser) {
      _loans.removeWhere((e) => !e.isSharedSynced && e.contactId == contact.id);
      _emitLoans();
    }
    _emitContacts();
  }

  // ---------------------------------------------------------------------------
  // LoanRepository (Smart Wallet Coupling + Instant 2-Way Sync)
  // ---------------------------------------------------------------------------

  @override
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid) => _seedStream(
        () {
          final sorted = [..._loans]
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          return List.unmodifiable(sorted);
        },
        _loansCtrl.stream,
      );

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
    if (amountPaisa <= 0) {
      throw ArgumentError('Loan amount must be positive.');
    }
    final now = DateTime.now();
    final ts = occurredAt ?? now;
    final counterpartyKey = contact.isSyncedAppUser
        ? contact.linkedUid!
        : 'local:${contact.id}';
    final participants = contact.isSyncedAppUser
        ? ([currentUid, contact.linkedUid!]..sort())
        : const <String>[];

    final entry = LoanEntry(
      id: 'loan_${_uuid.v4()}',
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: participants,
      lenderId: currentUserIsLender ? currentUid : counterpartyKey,
      borrowerId: currentUserIsLender ? counterpartyKey : currentUid,
      createdByUid: currentUid,
      entryType: LoanEntryType.loan,
      amountPaisa: amountPaisa,
      note: note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: contact.isSyncedAppUser
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: contact.isSyncedAppUser,
      occurredAt: ts,
      createdAt: now,
      updatedAt: now,
    );

    _loans.add(entry);
    _emitLoans();

    // Smart Wallet Coupling: adjust creator's wallet immediately; NEVER count as personal budget spent!
    if (walletId != null && walletId.isNotEmpty) {
      final walletDelta = currentUserIsLender ? -amountPaisa : amountPaisa;
      _adjustWalletBalance(walletId, walletDelta, now);
      _transactions.add(
        WalletTransaction(
          id: 'tx_${_uuid.v4()}',
          type: currentUserIsLender
              ? TransactionType.loanOut
              : TransactionType.loanIn,
          amountPaisa: amountPaisa,
          walletId: walletId,
          note: note.isEmpty
              ? '${currentUserIsLender ? "Lent to" : "Borrowed from"} ${contact.displayName}'
              : note,
          linkedLoanEntryId: entry.id,
          contactNameSnapshot: contact.displayName,
          countsTowardBudget: false,
          occurredAt: ts,
          createdAt: now,
        ),
      );
      _emitTransactions();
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
    if (amountPaisa <= 0) {
      throw ArgumentError('Repayment amount must be positive.');
    }
    final now = DateTime.now();
    final ts = occurredAt ?? now;
    final counterpartyKey = contact.isSyncedAppUser
        ? contact.linkedUid!
        : 'local:${contact.id}';
    final participants = contact.isSyncedAppUser
        ? ([currentUid, contact.linkedUid!]..sort())
        : const <String>[];

    // On repayment/settlement: borrower paid back lender.
    final entry = LoanEntry(
      id: 'rep_${_uuid.v4()}',
      contactId: contact.id,
      connectionId: contact.connectionId,
      participantIds: participants,
      lenderId: currentUserPaidBack ? counterpartyKey : currentUid,
      borrowerId: currentUserPaidBack ? currentUid : counterpartyKey,
      createdByUid: currentUid,
      entryType:
          isFullSettlement ? LoanEntryType.settlement : LoanEntryType.repayment,
      amountPaisa: amountPaisa,
      note: note.isEmpty
          ? (isFullSettlement ? 'Settled up' : 'Repayment')
          : note,
      creatorWalletId: walletId,
      counterpartyUid: contact.linkedUid,
      counterpartyResolution: contact.isSyncedAppUser
          ? CounterpartyResolution.pending
          : CounterpartyResolution.notApplicable,
      isSharedSynced: contact.isSyncedAppUser,
      occurredAt: ts,
      createdAt: now,
      updatedAt: now,
    );

    _loans.add(entry);
    _emitLoans();

    if (walletId != null && walletId.isNotEmpty) {
      final walletDelta = currentUserPaidBack ? -amountPaisa : amountPaisa;
      _adjustWalletBalance(walletId, walletDelta, now);
      _transactions.add(
        WalletTransaction(
          id: 'tx_${_uuid.v4()}',
          type: currentUserPaidBack
              ? TransactionType.repaymentOut
              : TransactionType.repaymentIn,
          amountPaisa: amountPaisa,
          walletId: walletId,
          note: entry.note,
          linkedLoanEntryId: entry.id,
          contactNameSnapshot: contact.displayName,
          countsTowardBudget: false,
          occurredAt: ts,
          createdAt: now,
        ),
      );
      _emitTransactions();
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
    final idx = _loans.indexWhere((e) => e.id == entry.id);
    if (idx == -1) return;

    final now = DateTime.now();
    _loans[idx] = _loans[idx].copyWith(
      counterpartyResolution: resolution,
      updatedAt: now,
    );
    _emitLoans();

    if (resolution == CounterpartyResolution.walletApplied &&
        targetWalletId != null) {
      // Determine cash movement for `currentUid`:
      // - Loan where currentUid is borrower -> received cash (+amount)
      // - Loan where currentUid is lender   -> gave cash (-amount)
      // - Repayment where currentUid is lender -> received repayment (+amount)
      // - Repayment where currentUid is borrower -> paid repayment (-amount)
      final bool receivedMoney = switch (entry.entryType) {
        LoanEntryType.loan => entry.borrowerId == currentUid,
        LoanEntryType.repayment || LoanEntryType.settlement =>
          entry.lenderId == currentUid,
      };
      final delta = receivedMoney ? entry.amountPaisa : -entry.amountPaisa;
      _adjustWalletBalance(targetWalletId, delta, now);

      final txType = switch (entry.entryType) {
        LoanEntryType.loan =>
          receivedMoney ? TransactionType.loanIn : TransactionType.loanOut,
        LoanEntryType.repayment || LoanEntryType.settlement => receivedMoney
            ? TransactionType.repaymentIn
            : TransactionType.repaymentOut,
      };

      _transactions.add(
        WalletTransaction(
          id: 'tx_${_uuid.v4()}',
          type: txType,
          amountPaisa: entry.amountPaisa,
          walletId: targetWalletId,
          note: entry.note.isEmpty ? 'Synced friend entry' : entry.note,
          linkedLoanEntryId: entry.id,
          countsTowardBudget: false,
          occurredAt: entry.occurredAt,
          createdAt: now,
        ),
      );
      _emitTransactions();
    } else if (resolution == CounterpartyResolution.expenseLogged) {
      // Friend paid a bill (e.g., Tong tea) on currentUid's behalf:
      // Wallet cash did NOT change, so only record the budget-counting expense!
      _transactions.add(
        WalletTransaction(
          id: 'tx_${_uuid.v4()}',
          type: TransactionType.expense,
          amountPaisa: entry.amountPaisa,
          walletId: targetWalletId ?? 'paid_on_credit',
          categoryId: expenseCategoryId ?? 'tong_snacks',
          note: entry.note.isEmpty
              ? 'Paid on my behalf (credit)'
              : '${entry.note} (paid by friend)',
          linkedLoanEntryId: entry.id,
          countsTowardBudget: true,
          occurredAt: entry.occurredAt,
          createdAt: now,
        ),
      );
      _emitTransactions();
    }
  }

  @override
  Future<void> flagDispute({
    required String currentUid,
    required LoanEntry entry,
    required String reason,
  }) async {
    final idx = _loans.indexWhere((e) => e.id == entry.id);
    if (idx == -1) return;
    _loans[idx] = _loans[idx].copyWith(
      isDisputed: true,
      disputeReason: reason.trim(),
      updatedAt: DateTime.now(),
    );
    _emitLoans();
  }

  @override
  Future<void> softDeleteEntry({
    required String currentUid,
    required LoanEntry entry,
  }) async {
    final idx = _loans.indexWhere((e) => e.id == entry.id);
    if (idx == -1) return;
    final existing = _loans[idx];
    if (existing.isDeleted) return;

    final now = DateTime.now();
    _loans[idx] = existing.copyWith(
      isDeleted: true,
      updatedAt: now,
    );

    final linkedTxs =
        _transactions.where((t) => t.linkedLoanEntryId == entry.id).toList();
    if (linkedTxs.isNotEmpty) {
      for (final tx in linkedTxs) {
        if (!tx.countsTowardBudget) {
          final delta = switch (tx.type) {
            TransactionType.loanOut ||
            TransactionType.repaymentOut =>
              tx.amountPaisa,
            TransactionType.loanIn ||
            TransactionType.repaymentIn =>
              -tx.amountPaisa,
            _ => 0,
          };
          if (delta != 0) {
            _adjustWalletBalance(tx.walletId, delta, now);
          }
        }
      }
      _transactions.removeWhere((t) => t.linkedLoanEntryId == entry.id);
      _emitTransactions();
    }

    _emitLoans();
  }

  // ---------------------------------------------------------------------------
  // BudgetRepository
  // ---------------------------------------------------------------------------

  @override
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  }) =>
      _seedStream(() => _activeBudget, _budgetCtrl.stream);

  @override
  Future<void> saveBudgetPlan({
    required String uid,
    required BudgetPlan plan,
  }) async {
    _activeBudget = plan;
    _budgetCtrl.add(_activeBudget);
  }
}
