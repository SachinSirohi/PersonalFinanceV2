import 'package:flutter/material.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_filters.dart';

/// Monthly trend (income/expense) over a period.
class TrendScreen extends StatefulWidget {
  const TrendScreen({super.key});

  @override
  State<TrendScreen> createState() => _TrendScreenState();
}

class _TrendScreenState extends State<TrendScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  int _months = 12;
  String _type = 'Debit'; // Credit, Debit
  Map<String, double> _monthly = {};
  bool _loading = true;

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
      final Map<String, double> data = {};
      for (final t in nonTransfers) {
        final isCredit = t.type.toLowerCase().contains('credit');
        if (_type == 'Credit' && !isCredit) continue;
        if (_type == 'Debit' && isCredit) continue;
        final month = '${t.transactionDate.year.toString().padLeft(4, '0')}-${t.transactionDate.month.toString().padLeft(2, '0')}';
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        data[month] = (data[month] ?? 0) + amt;
      }
      setState(() {
        _preferredCurrency = preferred;
        _monthly = data;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _monthly.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final maxVal = entries.isEmpty ? 1.0 : entries.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    if (maxVal <= 0) return const SizedBox();

    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    DropdownButton<int>(
                      value: _months,
                      dropdownColor: const Color(0xFF1A1A2E),
                      style: const TextStyle(color: Colors.white),
                      items: [6, 12, 24].map((m) => DropdownMenuItem(value: m, child: Text('Last $m months'))).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() { _months = v; _load(); });
                      },
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      value: _type,
                      dropdownColor: const Color(0xFF1A1A2E),
                      style: const TextStyle(color: Colors.white),
                      items: const [
                        DropdownMenuItem(value: 'Debit', child: Text('Expense')),
                        DropdownMenuItem(value: 'Credit', child: Text('Income')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() { _type = v; _load(); });
                      },
                    ),
                  ],
                ),
              ),
              if (_loading)
                Expanded(child: AppWidgets.loadingState(message: 'Loading trends...'))
              else if (entries.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text('No data', style: TextStyle(color: Colors.grey)),
                  ),
                )
              else
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: entries.map((e) {
                      final pct = (e.value / maxVal).clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 64,
                              child: Text(
                                e.key,
                                style: TextStyle(color: Colors.grey[400], fontSize: 12),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 24,
                                  backgroundColor: const Color(0xFF252542),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    _type == 'Credit' ? const Color(0xFF34D399) : const Color(0xFF6366F1),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 90,
                              child: Text(
                                '$_preferredCurrency ${e.value.toStringAsFixed(0)}',
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                                textAlign: TextAlign.end,
                              ),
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
          const Text('Trend', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
