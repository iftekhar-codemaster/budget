import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/core/utils/id_generator.dart';
import 'package:hisab_mate/core/utils/money.dart';
import 'package:hisab_mate/core/utils/receipt_formatter.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';

void main() {
  group('Money integer paisa precision & formatting', () {
    test('converts whole and decimal Taka without floating-point drift', () {
      expect(Money.fromTaka(50), 5000);
      expect(Money.fromDecimalTaka(18.5), 1850);
      expect(Money.tryParseInputToPaisa('৳ 40'), 4000);
      expect(Money.tryParseInputToPaisa('1,250.50'), 125050);
    });

    test('formats BDT with South-Asian grouping and optional decimals', () {
      expect(Money.format(5000), '৳50');
      expect(Money.format(50000), '৳500');
      expect(Money.format(1850), '৳18.50');
      expect(Money.format(12500000), '৳1,25,000');
      expect(Money.format(-4000), '-৳40');
      expect(Money.format(5000, showPlusSign: true), '+৳50');
    });
  });

  group('1-on-1 Net Balance & Smart Wallet Coupling', () {
    test('ten micro-loans to Rakib sum to ৳500 Pabo & support cross-wallet partial/reverse netting', () async {
      final now = DateTime(2026, 12, 10, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;

      final contacts = await store.watchContacts(uid).first;
      var entries = await store.watchAllLoanEntries(uid).first;

      final initialSummary = LedgerCalculator.computeDebtSummary(
        viewerUid: uid,
        contacts: contacts,
        allEntries: entries,
      );

      final rakibSummary = initialSummary.contactSummaries
          .firstWhere((s) => s.contact.id == 'c_rakib');

      // 10 seeded micro-loans (50+40+60+50+40+50+60+50+50+50) = ৳500 Pabo!
      expect(rakibSummary.netBalancePaisa, Money.fromTaka(500));
      expect(rakibSummary.isPabo, isTrue);

      // Partial repayment: Rakib pays back ৳200 in Hand Cash -> Net drops to ৳300 Pabo.
      await store.recordRepayment(
        currentUid: uid,
        contact: rakibSummary.contact,
        currentUserPaidBack: false,
        amountPaisa: Money.fromTaka(200),
        walletId: 'wallet_cash',
      );

      entries = await store.watchAllLoanEntries(uid).first;
      final afterPartial = LedgerCalculator.computeDebtSummary(
        viewerUid: uid,
        contacts: contacts,
        allEntries: entries,
      ).contactSummaries.firstWhere((s) => s.contact.id == 'c_rakib');
      expect(afterPartial.netBalancePaisa, Money.fromTaka(300));

      // Reverse loan: Iftekhar borrows ৳350 from Rakib -> Net flips to ৳50 Debo (-5000 paisa)!
      await store.recordLoan(
        currentUid: uid,
        contact: rakibSummary.contact,
        currentUserIsLender: false,
        amountPaisa: Money.fromTaka(350),
        walletId: 'wallet_bkash',
      );

      entries = await store.watchAllLoanEntries(uid).first;
      final afterReverse = LedgerCalculator.computeDebtSummary(
        viewerUid: uid,
        contacts: contacts,
        allEntries: entries,
      ).contactSummaries.firstWhere((s) => s.contact.id == 'c_rakib');
      expect(afterReverse.netBalancePaisa, -Money.fromTaka(50));
      expect(afterReverse.isDebo, isTrue);
    });

    test('lending reduces wallet Available Money immediately WITHOUT increasing Monthly Budget Spent', () async {
      final now = DateTime(2026, 12, 10, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;

      final plan = await store.watchActiveBudget(uid: uid, cycleStartDay: 1).first;
      final beforeWallets = await store.watchWallets(uid).first;
      final beforeTxs = await store.watchTransactions(uid).first;
      final beforeBudget = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: beforeTxs,
        now: now,
      );
      final beforeBkash = beforeWallets.firstWhere((w) => w.id == 'wallet_bkash').balancePaisa;

      final contacts = await store.watchContacts(uid).first;
      final sakib = contacts.firstWhere((c) => c.id == 'c_sakib');

      // Lend ৳50 to Sakib from bKash
      await store.recordLoan(
        currentUid: uid,
        contact: sakib,
        currentUserIsLender: true,
        amountPaisa: Money.fromTaka(50),
        walletId: 'wallet_bkash',
        note: 'Evening cha',
        occurredAt: now,
      );

      final afterWallets = await store.watchWallets(uid).first;
      final afterTxs = await store.watchTransactions(uid).first;
      final afterBudget = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: afterTxs,
        now: now,
      );
      final afterBkash = afterWallets.firstWhere((w) => w.id == 'wallet_bkash').balancePaisa;

      expect(afterBkash, beforeBkash - Money.fromTaka(50));
      expect(afterBudget.spentThisCyclePaisa, beforeBudget.spentThisCyclePaisa);
    });

    test('resolving pending synced entry as Paid-For-Me logs Budget Expense without touching Wallets', () async {
      final now = DateTime(2026, 12, 10, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;

      final beforeAvailable = LedgerCalculator.totalAvailableWalletsPaisa(
        await store.watchWallets(uid).first,
      );
      final plan = await store.watchActiveBudget(uid: uid, cycleStartDay: 1).first;
      final beforeBudget = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: await store.watchTransactions(uid).first,
        now: now,
      );

      final entries = await store.watchAllLoanEntries(uid).first;
      final pending = entries.firstWhere((e) => e.id == 'seed_tanvir_pending');
      expect(pending.needsWalletResolutionFor(uid), isTrue);

      await store.resolveCounterpartyImpact(
        currentUid: uid,
        entry: pending,
        resolution: CounterpartyResolution.expenseLogged,
        expenseCategoryId: 'tong_snacks',
      );

      final afterAvailable = LedgerCalculator.totalAvailableWalletsPaisa(
        await store.watchWallets(uid).first,
      );
      final afterBudget = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: await store.watchTransactions(uid).first,
        now: now,
      );

      // Wallet total unchanged, Monthly Budget Spent increased by ৳50!
      expect(afterAvailable, beforeAvailable);
      expect(
        afterBudget.spentThisCyclePaisa,
        beforeBudget.spentThisCyclePaisa + Money.fromTaka(50),
      );
    });

    test('bKash Cash-Out deducts principal+fee from bKash, adds principal to Cash, and counts ONLY fee in Budget', () async {
      final now = DateTime(2026, 12, 10, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;

      final beforeWallets = await store.watchWallets(uid).first;
      final beforeBkash = beforeWallets.firstWhere((w) => w.id == 'wallet_bkash').balancePaisa;
      final beforeCash = beforeWallets.firstWhere((w) => w.id == 'wallet_cash').balancePaisa;
      final plan = await store.watchActiveBudget(uid: uid, cycleStartDay: 1).first;
      final beforeSpent = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: await store.watchTransactions(uid).first,
        now: now,
      ).spentThisCyclePaisa;

      await store.transferBetweenWallets(
        uid: uid,
        fromWalletId: 'wallet_bkash',
        toWalletId: 'wallet_cash',
        transferAmountPaisa: Money.fromTaka(1000),
        feePaisa: Money.fromDecimalTaka(18.5),
        occurredAt: now,
      );

      final afterWallets = await store.watchWallets(uid).first;
      final afterBkash = afterWallets.firstWhere((w) => w.id == 'wallet_bkash').balancePaisa;
      final afterCash = afterWallets.firstWhere((w) => w.id == 'wallet_cash').balancePaisa;
      final afterSpent = LedgerCalculator.computeBudgetStatus(
        plan: plan,
        transactions: await store.watchTransactions(uid).first,
        now: now,
      ).spentThisCyclePaisa;

      expect(afterBkash, beforeBkash - Money.fromDecimalTaka(1018.5));
      expect(afterCash, beforeCash + Money.fromTaka(1000));
      expect(afterSpent, beforeSpent + Money.fromDecimalTaka(18.5));
    });
  });

  group('IdGenerator & ReceiptFormatter', () {
    test('deterministic connectionId is order-independent and phone normalization handles +880', () {
      expect(
        IdGenerator.connectionIdFor('uid_rakib', 'uid_iftekhar'),
        IdGenerator.connectionIdFor('uid_iftekhar', 'uid_rakib'),
      );
      expect(IdGenerator.normalizeBdPhone('+880 1711-223344'), '01711223344');
    });

    test('ReceiptFormatter builds itemized WhatsApp ledger text with bKash number', () async {
      final now = DateTime(2026, 12, 10, 14, 0);
      final store = InMemoryHostelStore(seedClock: now);
      final uid = HostelSeedData.demoUser.uid;
      final rakib = (await store.watchContacts(uid).first)
          .firstWhere((c) => c.id == 'c_rakib');
      final entries = (await store.watchAllLoanEntries(uid).first)
          .where((e) => e.contactId == 'c_rakib')
          .toList();

      final msg = ReceiptFormatter.buildContactLedgerMessage(
        sender: HostelSeedData.demoUser,
        contact: rakib,
        entries: entries,
        netBalancePaisa: Money.fromTaka(500),
      );

      expect(msg, contains('HisabMate Ledger Summary'));
      expect(msg, contains('Net Receivable (Pabo): ৳500'));
      expect(msg, contains('bKash: 01711223344'));
    });
  });
}
