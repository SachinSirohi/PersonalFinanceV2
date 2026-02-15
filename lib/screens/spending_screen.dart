import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_filters.dart';

/// Spending by category or by account for a selected period.
class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key});

  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  bool _byCategory = true;
  DateTime _dateFrom = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _dateTo = DateTime.now();
  String _type = 'Debit'; // Credit, Debit, or All
  List<AccountRecord> _accounts = [];
  Map<String, double> _byCategoryData = {};
  Map<int, double> _byAccountData = {};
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
      final accounts = await StatementsDatabase.getAccounts();
      final transactions = await StatementsDatabase.getTransactionsFiltered(
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      );
      // Exclude transfers to avoid double-counting
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      final Map<String, double> byCat = {};
      final Map<int, double> byAcc = {};
      for (final t in nonTransfers) {
        if (_type != 'All') {
          final isCredit = t.type.toLowerCase().contains('credit');
          if (_type == 'Credit' && !isCredit) continue;
          if (_type == 'Debit' && isCredit) continue;
        }
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        final cat = t.attribute.isEmpty ? 'Other' : t.attribute;
        byCat[cat] = (byCat[cat] ?? 0) + amt;
        byAcc[t.accountId] = (byAcc[t.accountId] ?? 0) + amt;
      }
      setState(() {
        _preferredCurrency = preferred;
        _accounts = accounts;
        _byCategoryData = byCat;
        _byAccountData = byAcc;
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
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              _buildControls(),
              Expanded(child: _loading ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)))) : _buildList()),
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
          const Text('Spending', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('By category'), icon: Icon(Icons.category_outlined, size: 18)),
                    ButtonSegment(value: false, label: Text('By account'), icon: Icon(Icons.account_balance_wallet_outlined, size: 18)),
                  ],
                  selected: {_byCategory},
                  onSelectionChanged: (s) {
                    setState(() => _byCategory = s.first);
                  },
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? const Color(0xFF6366F1) : const Color(0xFF252542)),
                    foregroundColor: WidgetStateProperty.all(Colors.white),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              DropdownButton<String>(
                value: _type,
                dropdownColor: const Color(0xFF1A1A2E),
                style: const TextStyle(color: Colors.white),
                items: const [
                  DropdownMenuItem(value: 'Debit', child: Text('Expense (Debit)')),
                  DropdownMenuItem(value: 'Credit', child: Text('Income (Credit)')),
                  DropdownMenuItem(value: 'All', child: Text('All')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() { _type = v; _load(); });
                },
              ),
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_rounded, size: 18, color: Color(0xFF6366F1)),
                label: Text(
                  '${DateFormat('dd MMM').format(_dateFrom)} – ${DateFormat('dd MMM yyyy').format(_dateTo)}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_byCategory) {
      final entries = _byCategoryData.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final total = entries.fold<double>(0, (s, e) => s + e.value);
      if (entries.isEmpty) {
        return Center(
          child: Text(
            'No data for this period',
            style: TextStyle(color: Colors.grey[500], fontSize: 16),
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: entries.map((e) {
          final pct = total > 0 ? (e.value / total) : 0.0;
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.key.isEmpty ? 'Uncategorized' : e.key,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '$_preferredCurrency ${e.value.toStringAsFixed(2)}',
                      style: TextStyle(color: _type == 'Credit' ? const Color(0xFF34D399) : const Color(0xFFF87171), fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: const Color(0xFF252542),
                    valueColor: AlwaysStoppedAnimation<Color>(_type == 'Credit' ? const Color(0xFF34D399) : const Color(0xFF6366F1)),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      );
    } else {
      final entries = _byAccountData.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final total = entries.fold<double>(0, (s, e) => s + e.value);
      if (entries.isEmpty) {
        return Center(
          child: Text(
            'No data for this period',
            style: TextStyle(color: Colors.grey[500], fontSize: 16),
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: entries.map((e) {
          final acc = _accounts.firstWhere((a) => a.id == e.key, orElse: () => AccountRecord(id: e.key, senderEmail: '', senderName: 'Account ${e.key}', pdfPassword: '', createdAt: DateTime.now()));
          final pct = total > 0 ? (e.value / total) : 0.0;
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        acc.displayLabel,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '$_preferredCurrency ${e.value.toStringAsFixed(2)}',
                      style: TextStyle(color: _type == 'Credit' ? const Color(0xFF34D399) : const Color(0xFFF87171), fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: const Color(0xFF252542),
                    valueColor: AlwaysStoppedAnimation<Color>(_type == 'Credit' ? const Color(0xFF34D399) : const Color(0xFF6366F1)),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      );
  }
  }
}
