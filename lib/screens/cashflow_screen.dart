import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_filters.dart';

/// Cashflow view: income vs expense by month, savings rate.
class CashflowScreen extends StatefulWidget {
  const CashflowScreen({super.key});

  @override
  State<CashflowScreen> createState() => _CashflowScreenState();
}

class _CashflowScreenState extends State<CashflowScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<({String month, double income, double expense})> _rows = [];
  bool _loading = true;
  int _months = 12;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      final end = DateTime.now();
      final start = DateTime(end.year, end.month - _months, 1);
      final transactions = await StatementsDatabase.getTransactionsFiltered(
        dateFrom: start,
        dateTo: end,
      );
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      final Map<String, ({double income, double expense})> byMonth = {};
      for (final t in nonTransfers) {
        final month = '${t.transactionDate.year.toString().padLeft(4, '0')}-${t.transactionDate.month.toString().padLeft(2, '0')}';
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        final cur = byMonth[month] ?? (income: 0.0, expense: 0.0);
        if (t.type.toLowerCase().contains('credit')) {
          byMonth[month] = (income: cur.income + amt, expense: cur.expense);
        } else {
          byMonth[month] = (income: cur.income, expense: cur.expense + amt);
        }
      }
      final list = byMonth.entries
          .map((e) => (month: e.key, income: e.value.income, expense: e.value.expense))
          .toList()
        ..sort((a, b) => a.month.compareTo(b.month));
      setState(() {
        _preferredCurrency = preferred;
        _rows = list;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              if (_loading)
                Expanded(child: AppWidgets.loadingState(message: 'Loading cashflow...'))
              else
                Expanded(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: DropdownButton<int>(
                          value: _months,
                          dropdownColor: const Color(0xFF1A1A2E),
                          style: const TextStyle(color: Colors.white),
                          items: [6, 12, 24].map((m) => DropdownMenuItem(value: m, child: Text('Last $m months'))).toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _months = v);
                              _load();
                            }
                          },
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: _rows.map((r) {
                            final net = r.income - r.expense;
                            final savingsRate = r.income > 0 ? (net / r.income * 100) : 0.0;
                            final monthLabel = r.month.length >= 7
                                ? DateFormat('MMM yyyy').format(DateTime(int.parse(r.month.substring(0, 4)), int.parse(r.month.substring(5, 7)), 1))
                                : r.month;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1A1A2E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF3D3D5C).withOpacity(0.5)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    monthLabel,
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Income: $_preferredCurrency ${r.income.toStringAsFixed(0)}',
                                          style: const TextStyle(color: Color(0xFF34D399), fontSize: 13),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'Expense: $_preferredCurrency ${r.expense.toStringAsFixed(0)}',
                                          style: const TextStyle(color: Color(0xFFF87171), fontSize: 13),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(
                                        'Net: $_preferredCurrency ${net.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          color: net >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Text(
                                        'Savings: ${savingsRate.toStringAsFixed(1)}%',
                                        style: TextStyle(color: Colors.grey[400], fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFF1A1A2E), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
            ),
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 8),
          const Text('Cashflow', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
