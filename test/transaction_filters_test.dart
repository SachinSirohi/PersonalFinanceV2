import 'package:flutter_test/flutter_test.dart';

import 'package:finpulse/services/statements_database.dart';
import 'package:finpulse/utils/transaction_filters.dart';

void main() {
  late List<TransactionRecord> transactions;
  final baseDate = DateTime(2024, 6, 15);

  TransactionRecord tx({
    required int id,
    required String type,
    required double amount,
    String attribute = 'Other',
    String category = 'Other',
  }) {
    return TransactionRecord(
      id: id,
      statementId: 1,
      accountId: 1,
      transactionDate: baseDate,
      type: type,
      amount: amount,
      currency: 'INR',
      attribute: attribute,
      category: category,
      description: '',
      counterparty: '',
      createdAt: baseDate,
    );
  }

  setUp(() {
    transactions = [
      tx(id: 1, type: 'Credit', amount: 100000, attribute: 'Salary'),
      tx(id: 2, type: 'Debit', amount: 15000, attribute: 'Groceries'),
      tx(id: 3, type: 'Transfer', amount: 20000, attribute: 'Internal Transfer'),
      tx(id: 4, type: 'Debit', amount: 5000, attribute: 'Credit Card Payment'),
      tx(id: 5, type: 'Debit', amount: 8000, attribute: 'Shopping'),
    ];
  });

  group('TransactionFilters', () {
    test('isTransfer returns true for type Transfer', () {
      expect(TransactionFilters.isTransfer(transactions[2]), true);
    });

    test('isTransfer returns true for Internal Transfer attribute', () {
      expect(TransactionFilters.isTransfer(transactions[2]), true);
    });

    test('isTransfer returns true for Credit Card Payment attribute', () {
      expect(TransactionFilters.isTransfer(transactions[3]), true);
    });

    test('isTransfer returns false for Salary credit and Groceries debit', () {
      expect(TransactionFilters.isTransfer(transactions[0]), false);
      expect(TransactionFilters.isTransfer(transactions[1]), false);
      expect(TransactionFilters.isTransfer(transactions[4]), false);
    });

    test('excludeTransfers removes only transfer-like transactions', () {
      final filtered = TransactionFilters.excludeTransfers(transactions);
      expect(filtered.length, 3);
      expect(filtered.map((t) => t.id).toList(), [1, 2, 5]);
    });

    test('calculateIncome sums only non-transfer credits', () {
      final income = TransactionFilters.calculateIncome(transactions);
      expect(income, 100000);
    });

    test('calculateExpenses sums only non-transfer debits', () {
      final expense = TransactionFilters.calculateExpenses(transactions);
      expect(expense, 15000 + 8000);
      expect(expense, 23000);
    });

    test('getSpendingByCategory uses attribute and excludes transfers', () {
      final byCat = TransactionFilters.getSpendingByCategory(transactions);
      expect(byCat['Groceries'], 15000);
      expect(byCat['Shopping'], 8000);
      expect(byCat.containsKey('Internal Transfer'), false);
      expect(byCat.containsKey('Credit Card Payment'), false);
    });

    test('onlyTransfers returns only transfer-like transactions', () {
      final transfers = TransactionFilters.onlyTransfers(transactions);
      expect(transfers.length, 2);
      expect(transfers.map((t) => t.id).toList(), [3, 4]);
    });
  });
}
