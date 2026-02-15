import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_filters.dart';

/// Income vs expense for a selected period with net.
class IncomeExpenseScreen extends StatefulWidget {
  const IncomeExpenseScreen({super.key});

  @override
  State<IncomeExpenseScreen> createState() => _IncomeExpenseScreenState();
}

class _IncomeExpenseScreenState extends State<IncomeExpenseScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  DateTime _dateFrom = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _dateTo = DateTime.now();
  double _income = 0;
  double _expense = 0;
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
      final transactions = await StatementsDatabase.getTransactionsFiltered(
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      );
      // Exclude transfers to avoid double-counting
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      double income = 0;
      double expense = 0;
      for (final t in nonTransfers) {
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        if (t.type.toLowerCase().contains('credit')) income += amt; else expense += amt;
      }
      setState(() {
        _preferredCurrency = preferred;
        _income = income;
        _expense = expense;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _pickRange() async {
    final range = await showDialog<({DateTime from, DateTime to})>(
      context: context,
      builder: (context) {
        DateTime from = _dateFrom;
        DateTime to = _dateTo;
        return StatefulBuilder(
          builder: (context, setDialog) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1A1A2E),
              title: const Text('Date range', style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text('From: ${DateFormat('dd MMM yyyy').format(from)}', style: const TextStyle(color: Colors.white70)),
                    onTap: () async {
                      final d = await showDatePicker(context: context, initialDate: from, firstDate: DateTime(2000), lastDate: DateTime.now());
                      if (d != null) setDialog(() => from = d);
                    },
                  ),
                  ListTile(
                    title: Text('To: ${DateFormat('dd MMM yyyy').format(to)}', style: const TextStyle(color: Colors.white70)),
                    onTap: () async {
                      final d = await showDatePicker(context: context, initialDate: to, firstDate: from, lastDate: DateTime.now());
                      if (d != null) setDialog(() => to = d);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: TextStyle(color: Colors.grey[400]))),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, (from: from, to: to)),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
    if (range != null) {
      setState(() {
        _dateFrom = range.from;
        _dateTo = range.to;
      });
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final net = _income - _expense;
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)))))
              else
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        TextButton.icon(
                          onPressed: _pickRange,
                          icon: const Icon(Icons.date_range_rounded, color: Color(0xFF6366F1)),
                          label: Text(
                            '${DateFormat('dd MMM yyyy').format(_dateFrom)} – ${DateFormat('dd MMM yyyy').format(_dateTo)}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _card('Income', _income, const Color(0xFF34D399), Icons.arrow_downward_rounded),
                        const SizedBox(height: 12),
                        _card('Expense', _expense, const Color(0xFFF87171), Icons.arrow_upward_rounded),
                        const SizedBox(height: 12),
                        _card('Net', net, net >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171), Icons.balance_rounded),
                      ],
                    ),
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
          const Text('Income vs Expense', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _card(String label, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(label, style: TextStyle(color: Colors.grey[400], fontSize: 14)),
          ),
          Text(
            '$_preferredCurrency ${amount.toStringAsFixed(2)}',
            style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
