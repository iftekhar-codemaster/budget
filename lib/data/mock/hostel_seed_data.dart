import '../../core/constants/default_categories.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/money.dart';
import '../../domain/enums/ledger_enums.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/budget_plan.dart';
import '../../domain/models/contact_person.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/models/wallet.dart';
import '../../domain/models/wallet_transaction.dart';
import '../../domain/services/ledger_calculator.dart';

/// Realistic 6-person hostel room seed dataset illustrating the exact
/// "10 small ৳40/৳50 loans = ৳500" scenario + hybrid contacts + wallets.
class HostelSeedData {
  const HostelSeedData._();

  static const AppUser demoUser = AppUser(
    uid: 'uid_iftekhar',
    displayName: 'Iftekhar',
    shortCode: 'HM304A',
    email: 'iftekhar@hostel.edu.bd',
    phoneNormalized: '01711223344',
    bkashNumber: '01711223344',
    nagadNumber: '01711223344',
    budgetCycleStartDay: 1,
    defaultWalletId: 'wallet_cash',
    onboardingCompleted: true,
  );

  static const List<AppUser> discoverableHostelDirectory = [
    demoUser,
    AppUser(
      uid: 'uid_rakib',
      displayName: 'Rakib (Bed 2)',
      shortCode: 'HM304B',
      phoneNormalized: '01811223344',
      bkashNumber: '01811223344',
    ),
    AppUser(
      uid: 'uid_tanvir',
      displayName: 'Tanvir (Bed 3)',
      shortCode: 'HM304C',
      phoneNormalized: '01911223344',
      bkashNumber: '01911223344',
    ),
    AppUser(
      uid: 'uid_sakib',
      displayName: 'Sakib (Bed 4)',
      shortCode: 'HM304D',
      phoneNormalized: '01611223344',
    ),
    AppUser(
      uid: 'uid_mehedi',
      displayName: 'Mehedi (Bed 5)',
      shortCode: 'HM304E',
      phoneNormalized: '01511223344',
    ),
    AppUser(
      uid: 'uid_fahim',
      displayName: 'Fahim (Bed 6)',
      shortCode: 'HM304F',
      phoneNormalized: '01311223344',
    ),
    AppUser(
      uid: 'uid_nayeem_305',
      displayName: 'Nayeem (Room 305)',
      shortCode: 'HM305A',
      phoneNormalized: '01799887766',
      bkashNumber: '01799887766',
    ),
  ];

  static List<Wallet> initialWallets(DateTime now) {
    return [
      Wallet(
        id: 'wallet_cash',
        name: 'Hand Cash',
        type: WalletType.handCash,
        balancePaisa: Money.fromTaka(640),
        updatedAt: now,
        isDefault: true,
      ),
      Wallet(
        id: 'wallet_bkash',
        name: 'bKash',
        type: WalletType.bkash,
        balancePaisa: Money.fromTaka(1850),
        accountNumber: '01711223344',
        updatedAt: now,
      ),
      Wallet(
        id: 'wallet_nagad',
        name: 'Nagad',
        type: WalletType.nagad,
        balancePaisa: Money.fromTaka(420),
        accountNumber: '01711223344',
        updatedAt: now,
      ),
    ];
  }

  static List<ContactPerson> initialContacts(DateTime now) {
    ContactPerson synced({
      required String id,
      required String uid,
      required String name,
      required String code,
      String? phone,
      String? bkash,
      bool pinned = true,
    }) {
      return ContactPerson(
        id: id,
        displayName: name,
        phoneNormalized: phone,
        bkashNumber: bkash,
        isPinned: pinned,
        linkedUid: uid,
        connectionId: IdGenerator.connectionIdFor(demoUser.uid, uid),
        shortCode: code,
        roleTag: 'Roommate',
        createdAt: now.subtract(const Duration(days: 20)),
      );
    }

    return [
      synced(
        id: 'c_rakib',
        uid: 'uid_rakib',
        name: 'Rakib',
        code: 'HM304B',
        phone: '01811223344',
        bkash: '01811223344',
      ),
      synced(
        id: 'c_tanvir',
        uid: 'uid_tanvir',
        name: 'Tanvir',
        code: 'HM304C',
        phone: '01911223344',
        bkash: '01911223344',
      ),
      synced(
        id: 'c_sakib',
        uid: 'uid_sakib',
        name: 'Sakib',
        code: 'HM304D',
        phone: '01611223344',
      ),
      synced(
        id: 'c_mehedi',
        uid: 'uid_mehedi',
        name: 'Mehedi',
        code: 'HM304E',
        phone: '01511223344',
      ),
      synced(
        id: 'c_fahim',
        uid: 'uid_fahim',
        name: 'Fahim',
        code: 'HM304F',
        phone: '01311223344',
        pinned: false,
      ),
      ContactPerson(
        id: 'c_tong_mama',
        displayName: 'Tong Mama (Gate-2)',
        phoneNormalized: '01700112233',
        isPinned: true,
        roleTag: 'Tong / Shop',
        createdAt: now.subtract(const Duration(days: 15)),
      ),
    ];
  }

  /// Seeds Rakib with 10 small micro-loans totaling ৳500 Pabo, Tanvir with a
  /// pending synced loan awaiting 1-tap wallet/expense resolution, and Tong Mama
  /// with an offline ৳30 baki!
  static List<LoanEntry> initialLoans(DateTime now) {
    final rakibConn = IdGenerator.connectionIdFor(demoUser.uid, 'uid_rakib');
    final rakibPair = [demoUser.uid, 'uid_rakib']..sort();

    final microItems = <(int taka, String note, int daysAgo)> [
      (50, 'Night tea & singara', 9),
      (40, 'Rickshaw from campus', 8),
      (60, 'Lab sheet photocopy', 7),
      (50, 'bKash mobile recharge', 6),
      (40, 'Tong cha + biscuit', 5),
      (50, 'Canteen shingara', 4),
      (60, 'Egg khichuri share', 3),
      (50, 'Gate rickshaw', 2),
      (50, 'Evening coffee', 1),
      (50, 'Morning breakfast cash', 0),
    ];

    final entries = <LoanEntry>[];
    for (var i = 0; i < microItems.length; i++) {
      final item = microItems[i];
      final ts = now.subtract(Duration(days: item.$3, hours: i + 1));
      entries.add(
        LoanEntry(
          id: 'seed_rakib_$i',
          contactId: 'c_rakib',
          connectionId: rakibConn,
          participantIds: rakibPair,
          lenderId: demoUser.uid,
          borrowerId: 'uid_rakib',
          createdByUid: demoUser.uid,
          entryType: LoanEntryType.loan,
          amountPaisa: Money.fromTaka(item.$1),
          note: item.$2,
          creatorWalletId: i.isEven ? 'wallet_cash' : 'wallet_bkash',
          counterpartyUid: 'uid_rakib',
          counterpartyResolution: CounterpartyResolution.walletApplied,
          isSharedSynced: true,
          occurredAt: ts,
          createdAt: ts,
          updatedAt: ts,
        ),
      );
    }

    // Tanvir logged a synced entry 2 hours ago ("Paid ৳50 at Tong for Iftekhar")
    // so the 1-tap Counterparty Resolution prompt shows immediately on Demo startup!
    final tanvirConn = IdGenerator.connectionIdFor(demoUser.uid, 'uid_tanvir');
    final tanvirPair = [demoUser.uid, 'uid_tanvir']..sort();
    final tanvirTs = now.subtract(const Duration(hours: 2));
    entries.add(
      LoanEntry(
        id: 'seed_tanvir_pending',
        contactId: 'c_tanvir',
        connectionId: tanvirConn,
        participantIds: tanvirPair,
        lenderId: 'uid_tanvir',
        borrowerId: demoUser.uid,
        createdByUid: 'uid_tanvir',
        entryType: LoanEntryType.loan,
        amountPaisa: Money.fromTaka(50),
        note: 'Paid Tong tea + samosa for you',
        creatorWalletId: 'wallet_cash',
        counterpartyUid: demoUser.uid,
        counterpartyResolution: CounterpartyResolution.pending,
        isSharedSynced: true,
        occurredAt: tanvirTs,
        createdAt: tanvirTs,
        updatedAt: tanvirTs,
      ),
    );

    // Offline contact example: Iftekhar owes Tong Mama ৳30 baki.
    final tongTs = now.subtract(const Duration(days: 1));
    entries.add(
      LoanEntry(
        id: 'seed_tong_1',
        contactId: 'c_tong_mama',
        lenderId: 'local:c_tong_mama',
        borrowerId: demoUser.uid,
        createdByUid: demoUser.uid,
        entryType: LoanEntryType.loan,
        amountPaisa: Money.fromTaka(30),
        note: 'Evening cha baki',
        isSharedSynced: false,
        occurredAt: tongTs,
        createdAt: tongTs,
        updatedAt: tongTs,
      ),
    );

    return entries;
  }

  static BudgetPlan initialBudget(DateTime now) {
    final window = LedgerCalculator.activeCycleWindow(
      referenceDate: now,
      cycleStartDay: demoUser.budgetCycleStartDay,
    );
    return BudgetPlan(
      cycleKey: window.cycleKey,
      totalLimitPaisa: Money.fromTaka(6000),
      startDate: window.startDate,
      endDate: window.endDate,
      categoryLimitsPaisa: {
        'meal_dining': Money.fromTaka(3000),
        'tong_snacks': Money.fromTaka(700),
        'transport': Money.fromTaka(600),
        'mobile_data': Money.fromTaka(500),
      },
    );
  }

  static List<WalletTransaction> initialTransactions(DateTime now) {
    return [
      WalletTransaction(
        id: 'tx_seed_allowance',
        type: TransactionType.income,
        amountPaisa: Money.fromTaka(5000),
        walletId: 'wallet_bkash',
        note: 'Monthly allowance from home',
        countsTowardBudget: false,
        occurredAt: now.subtract(const Duration(days: 6)),
        createdAt: now.subtract(const Duration(days: 6)),
      ),
      WalletTransaction(
        id: 'tx_seed_meal',
        type: TransactionType.expense,
        amountPaisa: Money.fromTaka(1250),
        walletId: 'wallet_cash',
        categoryId: 'meal_dining',
        note: 'Hostel dining coupon & lunch',
        countsTowardBudget: true,
        occurredAt: now.subtract(const Duration(days: 3)),
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      WalletTransaction(
        id: 'tx_seed_tong',
        type: TransactionType.expense,
        amountPaisa: Money.fromTaka(210),
        walletId: 'wallet_cash',
        categoryId: 'tong_snacks',
        note: 'Tea & evening snacks',
        countsTowardBudget: true,
        occurredAt: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      WalletTransaction(
        id: 'tx_seed_rickshaw',
        type: TransactionType.expense,
        amountPaisa: Money.fromTaka(80),
        walletId: 'wallet_cash',
        categoryId: 'transport',
        note: 'Rickshaw to department',
        countsTowardBudget: true,
        occurredAt: now,
        createdAt: now,
      ),
      WalletTransaction(
        id: 'tx_seed_cashout_fee',
        type: TransactionType.transferFee,
        amountPaisa: Money.fromDecimalTaka(18.5),
        walletId: 'wallet_bkash',
        categoryId: DefaultCategories.feesCategoryId,
        note: 'bKash Cash-Out fee (৳1,000)',
        countsTowardBudget: true,
        occurredAt: now.subtract(const Duration(days: 2)),
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];
  }
}
