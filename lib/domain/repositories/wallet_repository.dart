import '../models/wallet.dart';
import '../models/wallet_transaction.dart';

abstract class WalletRepository {
  Stream<List<Wallet>> watchWallets(String uid);

  Stream<List<WalletTransaction>> watchTransactions(String uid);

  /// Upserts starter/initial wallets and opening balances (e.g., from Setup Wizard)
  /// without fabricating income transactions.
  Future<void> saveInitialWallets({
    required String uid,
    required List<Wallet> wallets,
  });

  Future<Wallet> createCustomWallet({
    required String uid,
    required String name,
    String? accountNumber,
    int initialBalancePaisa = 0,
    int? customColorValue,
  });

  /// Logs a personal expense (`countsTowardBudget == true`) and deducts `amountPaisa`
  /// from `walletId`.
  Future<void> logExpense({
    required String uid,
    required String walletId,
    required int amountPaisa,
    required String categoryId,
    String note = '',
    DateTime? occurredAt,
  });

  /// Logs income / home allowance (`countsTowardBudget == false`) and adds
  /// `amountPaisa` to `walletId`.
  Future<void> logIncome({
    required String uid,
    required String walletId,
    required int amountPaisa,
    String note = '',
    DateTime? occurredAt,
  });

  /// Transfers `transferAmountPaisa` from `fromWalletId` to `toWalletId`
  /// (e.g., bKash Cash-Out to Hand Cash).
  ///
  /// - `fromWallet` balance decreases by `transferAmountPaisa + feePaisa`
  /// - `toWallet` balance increases by `transferAmountPaisa`
  /// - If `feePaisa > 0`, automatically logs a separate `TransactionType.transferFee`
  ///   with `countsTowardBudget: true` under `DefaultCategories.feesCategoryId`.
  Future<void> transferBetweenWallets({
    required String uid,
    required String fromWalletId,
    required String toWalletId,
    required int transferAmountPaisa,
    int feePaisa = 0,
    String note = '',
    DateTime? occurredAt,
  });
}
