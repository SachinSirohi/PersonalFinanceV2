import '../services/statements_database.dart';

/// Helper functions to filter transactions for accurate financial calculations.
/// Excludes transfers and internal movements to avoid double-counting.
class TransactionFilters {
  /// Attributes that represent internal money movement (not real income/expense)
  static const Set<String> transferAttributes = {
    'Transfer',
    'Internal Transfer',
    'Credit Card Payment',
  };

  /// Check if a transaction should be excluded from income/expense calculations
  static bool isTransfer(TransactionRecord tx) {
    return tx.type == 'Transfer' || transferAttributes.contains(tx.attribute);
  }

  /// Filter out transfers from a list of transactions
  static List<TransactionRecord> excludeTransfers(List<TransactionRecord> transactions) {
    return transactions.where((tx) => !isTransfer(tx)).toList();
  }

  /// Get only transfer transactions
  static List<TransactionRecord> onlyTransfers(List<TransactionRecord> transactions) {
    return transactions.where((tx) => isTransfer(tx)).toList();
  }

  /// Calculate total income (credits only, excluding transfers)
  static double calculateIncome(List<TransactionRecord> transactions) {
    return excludeTransfers(transactions)
        .where((tx) => tx.type == 'Credit')
        .fold(0.0, (sum, tx) => sum + tx.amount);
  }

  /// Calculate total expenses (debits only, excluding transfers)
  static double calculateExpenses(List<TransactionRecord> transactions) {
    return excludeTransfers(transactions)
        .where((tx) => tx.type == 'Debit')
        .fold(0.0, (sum, tx) => sum + tx.amount);
  }

  /// Get spending by category (excluding transfers)
  static Map<String, double> getSpendingByCategory(List<TransactionRecord> transactions) {
    final map = <String, double>{};
    for (final tx in excludeTransfers(transactions)) {
      if (tx.type == 'Debit') {
        map[tx.attribute] = (map[tx.attribute] ?? 0.0) + tx.amount;
      }
    }
    return map;
  }

  /// Get income by category (excluding transfers)
  static Map<String, double> getIncomeByCategory(List<TransactionRecord> transactions) {
    final map = <String, double>{};
    for (final tx in excludeTransfers(transactions)) {
      if (tx.type == 'Credit') {
        map[tx.attribute] = (map[tx.attribute] ?? 0.0) + tx.amount;
      }
    }
    return map;
  }
}
