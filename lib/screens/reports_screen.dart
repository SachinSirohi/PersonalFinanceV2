import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_filters.dart';
import 'cashflow_screen.dart';
import 'net_worth_screen.dart';
import 'spending_screen.dart';
import 'view_transactions_screen.dart';

/// Report menu: navigate to reports and export CSV.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  bool _loadingRates = false;

  @override
  void initState() {
    super.initState();
    _loadRates();
  }

  Future<void> _loadRates() async {
    setState(() => _loadingRates = true);
    await _currencyService.ensureRatesLoaded();
    if (mounted) setState(() => _loadingRates = false);
  }

  Future<void> _exportNetWorth() async {
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      final accounts = await StatementsDatabase.getAccounts();
      final balances = await StatementsDatabase.getLatestAccountBalances();
      final assets = await StatementsDatabase.getManualAssets();
      final liabilities = await StatementsDatabase.getManualLiabilities();

      final sb = StringBuffer();
      sb.writeln('Net Worth Statement,${DateFormat('yyyy-MM-dd').format(DateTime.now())}');
      sb.writeln('Currency,$preferred');
      sb.writeln();
      sb.writeln('Account balances');
      double accountTotal = 0;
      for (final acc in accounts) {
        final bal = balances[acc.id];
        if (bal != null) {
          final amt = _currencyService.convertSync(bal.balance, bal.currency, preferred);
          accountTotal += amt;
          sb.writeln('${_csv(acc.displayLabel)},${bal.balance},${bal.currency},$amt');
        }
      }
      sb.writeln('Subtotal,,,$accountTotal');
      sb.writeln();
      sb.writeln('Manual assets');
      double assetTotal = 0;
      for (final a in assets) {
        final amt = _currencyService.convertSync(a.amount, a.currency, preferred);
        assetTotal += amt;
        sb.writeln('${_csv(a.name)},${a.type},${a.amount} ${a.currency},$amt');
      }
      sb.writeln('Subtotal,,,$assetTotal');
      sb.writeln();
      sb.writeln('Liabilities');
      double liabilityTotal = 0;
      for (final l in liabilities) {
        final amt = _currencyService.convertSync(l.amount, l.currency, preferred);
        liabilityTotal += amt;
        sb.writeln('${_csv(l.name)},${l.type},${l.amount} ${l.currency},$amt');
      }
      sb.writeln('Subtotal,,,$liabilityTotal');
      sb.writeln();
      sb.writeln('Total assets,,,${accountTotal + assetTotal}');
      sb.writeln('Total liabilities,,,$liabilityTotal');
      sb.writeln('Net worth,,,${accountTotal + assetTotal - liabilityTotal}');

      await _shareCsv('net_worth_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv', sb.toString());
    } catch (e) {
      if (mounted) _showError(e.toString());
    }
  }

  Future<void> _exportExpenseReport() async {
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      final now = DateTime.now();
      final start = DateTime(now.year, now.month - 11, 1);
      final end = now;
      final transactions = await StatementsDatabase.getTransactionsFiltered(dateFrom: start, dateTo: end);
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      final Map<String, double> byCategory = {};
      for (final t in nonTransfers) {
        if (!t.type.toLowerCase().contains('debit')) continue;
        final cat = t.attribute.isEmpty ? 'Other' : t.attribute;
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        byCategory[cat] = (byCategory[cat] ?? 0) + amt;
      }
      final sb = StringBuffer();
      sb.writeln('Expense Report by Category');
      sb.writeln('Period,${DateFormat('yyyy-MM-dd').format(start)} to ${DateFormat('yyyy-MM-dd').format(end)}');
      sb.writeln('Currency,$preferred');
      sb.writeln();
      sb.writeln('Category,Amount');
      final entries = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      for (final e in entries) {
        sb.writeln('${_csv(e.key)},${e.value.toStringAsFixed(2)}');
      }
      sb.writeln('Total,${entries.fold<double>(0, (s, e) => s + e.value).toStringAsFixed(2)}');
      await _shareCsv('expense_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv', sb.toString());
    } catch (e) {
      if (mounted) _showError(e.toString());
    }
  }

  Future<void> _exportCashflowReport() async {
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      final end = DateTime.now();
      final start = DateTime(end.year, end.month - 11, 1);
      final transactions = await StatementsDatabase.getTransactionsFiltered(dateFrom: start, dateTo: end);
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
      final sb = StringBuffer();
      sb.writeln('Cashflow Report');
      sb.writeln('Currency,$preferred');
      sb.writeln();
      sb.writeln('Month,Income,Expense,Net,Savings %');
      final list = byMonth.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
      for (final e in list) {
        final net = e.value.income - e.value.expense;
        final pct = e.value.income > 0 ? (net / e.value.income * 100) : 0.0;
        sb.writeln('${e.key},${e.value.income.toStringAsFixed(2)},${e.value.expense.toStringAsFixed(2)},${net.toStringAsFixed(2)},${pct.toStringAsFixed(1)}');
      }
      await _shareCsv('cashflow_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv', sb.toString());
    } catch (e) {
      if (mounted) _showError(e.toString());
    }
  }

  String _csv(String s) {
    if (s.contains(',') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
    return s;
  }

  Future<void> _shareCsv(String filename, String content) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsString(content);
    await Share.shareXFiles([XFile(file.path)], text: filename);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report exported'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Export failed: $msg'), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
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
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _reportTile(
                      'Net worth statement',
                      'Assets, liabilities, net worth',
                      Icons.account_balance_wallet_rounded,
                      const Color(0xFF8B5CF6),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NetWorthScreen())),
                      onExport: _exportNetWorth,
                    ),
                    _reportTile(
                      'Expense report',
                      'Spending by category (last 12 months)',
                      Icons.pie_chart_rounded,
                      const Color(0xFFF59E0B),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SpendingScreen())),
                      onExport: _exportExpenseReport,
                    ),
                    _reportTile(
                      'Cashflow report',
                      'Income vs expense by month',
                      Icons.compare_arrows_rounded,
                      const Color(0xFF14B8A6),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CashflowScreen())),
                      onExport: _exportCashflowReport,
                    ),
                    _reportTile(
                      'Transaction register',
                      'All transactions with filters',
                      Icons.receipt_long_rounded,
                      const Color(0xFF6366F1),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ViewTransactionsScreen())),
                      onExport: null,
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
          const Text('Reports', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _reportTile(
    String title,
    String subtitle,
    IconData icon,
    Color color, {
    required VoidCallback onTap,
    VoidCallback? onExport,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF3D3D5C).withValues(alpha: 0.5)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: TextStyle(color: Colors.grey[500], fontSize: 13)),
                    ],
                  ),
                ),
                if (onExport != null)
                  IconButton(
                    icon: const Icon(Icons.download_rounded, color: Color(0xFF10B981)),
                    onPressed: _loadingRates ? null : onExport,
                    tooltip: 'Export CSV',
                  )
                else
                  const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
