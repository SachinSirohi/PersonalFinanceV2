import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/notification_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_extraction_schema.dart';
import '../utils/transaction_filters.dart';

/// Default percentage of income to suggest per bucket (only for expense buckets).
const Map<String, double> _kDefaultBudgetPercentOfIncome = {
  'Rent': 30,
  'Groceries': 15,
  'Utilities': 5,
  'Travel': 10,
  'Entertainment': 10,
  'Shopping': 5,
  'Healthcare': 5,
  'Education': 5,
  'Insurance': 5,
  'Other': 10,
};

/// Budget vs actual: set monthly budget per category (attribute), compare with actual spending.
class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final CurrencyService _currencyService = CurrencyService();
  final NotificationService _notificationService = NotificationService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<BudgetRecord> _budgets = [];
  Map<String, double> _actualByBucket = {};
  Map<String, double> _rolloverByBucket = {}; // Rollover from previous period
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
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
      final budgets = await StatementsDatabase.getAllBudgets();
      final start = _month;
      final end = DateTime(_month.year, _month.month + 1, 0);
      final transactions = await StatementsDatabase.getTransactionsFiltered(
        dateFrom: start,
        dateTo: end,
      );
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      final Map<String, double> actual = {};
      for (final t in nonTransfers) {
        if (!t.type.toLowerCase().contains('debit')) continue;
        final bucket = t.attribute.isEmpty ? 'Other' : t.attribute;
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        actual[bucket] = (actual[bucket] ?? 0) + amt;
      }
      // Load rollover from previous period
      final prevMonth = DateTime(_month.year, _month.month - 1, 1);
      final prevPeriodKey = '${prevMonth.year.toString().padLeft(4, '0')}-${prevMonth.month.toString().padLeft(2, '0')}';
      final rollovers = await StatementsDatabase.getRolloversForPeriod(prevPeriodKey);
      final rolloverMap = <String, double>{};
      for (final r in rollovers) {
        final amt = _currencyService.convertSync(r.carryAmount, r.currency, preferred);
        rolloverMap[r.bucket] = amt;
      }

      await _triggerBudgetAlerts(
        budgets: budgets,
        actualByBucket: actual,
        preferredCurrency: preferred,
      );
      setState(() {
        _preferredCurrency = preferred;
        _budgets = budgets;
        _actualByBucket = actual;
        _rolloverByBucket = rolloverMap;
        _loading = false;
      });

      // Show wizard on first use if no budgets exist
      if (budgets.isEmpty && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _showBudgetWizard());
      }
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _triggerBudgetAlerts({
    required List<BudgetRecord> budgets,
    required Map<String, double> actualByBucket,
    required String preferredCurrency,
  }) async {
    await _notificationService.initialize();
    final periodKey = '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';
    for (final budget in budgets) {
      final budgetAmount =
          _currencyService.convertSync(budget.amount, budget.currency, preferredCurrency);
      if (budgetAmount <= 0) continue;
      final spent = actualByBucket[budget.bucket] ?? 0.0;
      final percentage = (spent / budgetAmount) * 100;
      int? threshold;
      if (percentage >= 100) {
        threshold = 100;
      } else if (percentage >= 80) {
        threshold = 80;
      }
      if (threshold == null) continue;
      await _notificationService.showBudgetAlertOnce(
        category: budget.bucket,
        periodKey: periodKey,
        threshold: threshold,
        percentage: percentage,
        currency: preferredCurrency,
        spent: spent,
        budget: budgetAmount,
      );
    }
  }

  Future<void> _setBudget(String bucket) async {
    final list = _budgets.where((b) => b.bucket == bucket).toList();
    final existing = list.isEmpty ? null : list.first;
    final controller = TextEditingController(text: existing?.amount.toStringAsFixed(0) ?? '');
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Budget: $bucket', style: AppTextStyles.heading3),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Monthly amount',
            labelStyle: const TextStyle(color: Colors.grey),
            suffixText: _preferredCurrency,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey[400])),
          ),
          if (existing != null)
            TextButton(
              onPressed: () async {
                await StatementsDatabase.deleteBudget(bucket);
                Navigator.pop(context, true);
              },
              child: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          ElevatedButton(
            onPressed: () async {
              final v = double.tryParse(controller.text.trim());
              if (v != null && v >= 0) {
                await StatementsDatabase.upsertBudget(bucket, v, _preferredCurrency);
                Navigator.pop(context, true);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == true) _load();
  }

  double _budgetFor(String bucket) {
    final list = _budgets.where((x) => x.bucket == bucket).toList();
    if (list.isEmpty) return 0;
    final b = list.first;
    return _currencyService.convertSync(b.amount, b.currency, _preferredCurrency);
  }

  /// Compute suggested budget amounts from current month income (and optional saved rules).
  /// Show budget setup wizard for first-time users.
  Future<void> _showBudgetWizard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            Icon(Icons.lightbulb_outline, color: Colors.amber, size: 28),
            const SizedBox(width: 10),
            Text('Welcome to Budget', style: AppTextStyles.heading3),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'It looks like you haven\'t set up any budgets yet.',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 16),
            Text(
              'Would you like to quickly set up budgets based on your income?',
              style: TextStyle(color: Colors.white, fontSize: 14),
            ),
            const SizedBox(height: 12),
            Text(
              'We\'ll suggest amounts for common categories like Rent, Groceries, Entertainment, etc.',
              style: TextStyle(color: Colors.grey[400], fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Skip', style: TextStyle(color: Colors.grey[400])),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.auto_fix_high, size: 18),
            label: const Text('Set Up Now'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          ),
        ],
      ),
    );

    if (result == true) {
      await _suggestFromIncome();
    }
  }

  /// Save current period's surplus/deficit as rollover for next period.
  Future<void> _saveRollover() async {
    final periodKey = '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';
    int savedCount = 0;
    for (final budget in _budgets) {
      final budgetAmt = _currencyService.convertSync(budget.amount, budget.currency, _preferredCurrency);
      final actual = _actualByBucket[budget.bucket] ?? 0;
      final rollover = _rolloverByBucket[budget.bucket] ?? 0;
      final effectiveBudget = budgetAmt + rollover;
      final variance = effectiveBudget - actual; // surplus if positive, deficit if negative
      if (variance.abs() > 0.01) {
        await StatementsDatabase.upsertRollover(budget.bucket, periodKey, variance, _preferredCurrency);
        savedCount++;
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved rollover for $savedCount buckets')),
      );
    }
  }

  Future<void> _suggestFromIncome() async {
    final start = _month;
    final end = DateTime(_month.year, _month.month + 1, 0);
    final transactions = await StatementsDatabase.getTransactionsFiltered(dateFrom: start, dateTo: end);
    final nonTransfers = TransactionFilters.excludeTransfers(transactions);
    double income = 0;
    for (final t in nonTransfers) {
      if (t.type != 'Credit') continue;
      income += _currencyService.convertSync(t.amount, t.currency, _preferredCurrency);
    }
    if (income <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No income data for this month. Add credit transactions to get suggestions.')),
        );
      }
      return;
    }
    final rules = await StatementsDatabase.getAllBudgetRules();
    final percentByBucket = <String, double>{};
    for (final r in rules) {
      if (r.ruleType == 'percentage' && r.value > 0) percentByBucket[r.bucket] = r.value;
    }
    for (final e in _kDefaultBudgetPercentOfIncome.entries) {
      percentByBucket.putIfAbsent(e.key, () => e.value);
    }
    final suggested = <String, double>{};
    for (final e in percentByBucket.entries) {
      suggested[e.key] = (income * (e.value / 100)).roundToDouble();
    }
    if (suggested.isEmpty) return;
    final entries = suggested.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    if (!mounted) return;
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Suggest from income', style: AppTextStyles.heading3),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Income this month: $_preferredCurrency ${income.toStringAsFixed(0)}',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 12),
              ...entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(e.key, style: const TextStyle(color: Colors.white, fontSize: 14)),
                    Text('$_preferredCurrency ${e.value.toStringAsFixed(0)}', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  ],
                ),
              )),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey[400])),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (apply == true) {
      for (final e in suggested.entries) {
        await StatementsDatabase.upsertBudget(e.key, e.value, _preferredCurrency);
      }
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final buckets = <String>{...kAttributes};
    for (final b in _budgets) buckets.add(b.bucket);
    final list = buckets.toList()..sort();

    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              if (_loading)
                Expanded(child: AppWidgets.loadingState(message: 'Loading budget...'))
              else
                Expanded(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Text(
                              DateFormat('MMMM yyyy').format(_month),
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white70, size: 20),
                              onPressed: () {
                                setState(() => _month = DateTime(_month.year, _month.month - 1, 1));
                                _load();
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 20),
                              onPressed: () {
                                final next = DateTime(_month.year, _month.month + 1, 1);
                                if (next.isBefore(DateTime.now()) || next.year == DateTime.now().year && next.month == DateTime.now().month) {
                                  setState(() => _month = next);
                                  _load();
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: _loading ? null : _suggestFromIncome,
                              icon: const Icon(Icons.lightbulb_outline, color: Colors.amber, size: 18),
                              label: const Text('Suggest', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ),
                            TextButton.icon(
                              onPressed: _loading ? null : _saveRollover,
                              icon: const Icon(Icons.save_alt_rounded, color: Colors.cyan, size: 18),
                              label: const Text('Save rollover', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: list.map((bucket) {
                            final budget = _budgetFor(bucket);
                            final actual = _actualByBucket[bucket] ?? 0;
                            final rollover = _rolloverByBucket[bucket] ?? 0;
                            final effectiveBudget = budget + rollover; // Add rollover to budget
                            final variance = effectiveBudget - actual;
                            final pct = effectiveBudget > 0 ? (actual / effectiveBudget).clamp(0.0, 2.0) : 0.0;
                            return InkWell(
                              onTap: () => _setBudget(bucket),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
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
                                            bucket,
                                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        Text(
                                          '$_preferredCurrency ${actual.toStringAsFixed(0)} / ${effectiveBudget.toStringAsFixed(0)}',
                                          style: TextStyle(
                                            color: variance >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (rollover != 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          rollover > 0
                                              ? 'Includes +$_preferredCurrency ${rollover.toStringAsFixed(0)} rollover'
                                              : 'Includes $_preferredCurrency ${rollover.toStringAsFixed(0)} deficit',
                                          style: TextStyle(
                                            color: rollover > 0 ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                            fontSize: 10,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: pct > 1 ? 1.0 : pct,
                                        minHeight: 6,
                                        backgroundColor: const Color(0xFF252542),
                                        valueColor: AlwaysStoppedAnimation<Color>(
                                          pct > 1 ? const Color(0xFFF87171) : const Color(0xFF6366F1),
                                        ),
                                      ),
                                    ),
                                    if (effectiveBudget > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          variance >= 0 ? 'Under by $_preferredCurrency ${variance.toStringAsFixed(0)}' : 'Over by $_preferredCurrency ${(-variance).toStringAsFixed(0)}',
                                          style: TextStyle(color: Colors.grey[500], fontSize: 11),
                                        ),
                                      ),
                                  ],
                                ),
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
          const Text('Budget vs Actual', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.tune_rounded, color: Colors.white70, size: 24),
            tooltip: 'Edit Rules',
            onPressed: _showEditRulesDialog,
          ),
        ],
      ),
    );
  }

  Future<void> _showEditRulesDialog() async {
    final rules = await StatementsDatabase.getAllBudgetRules();
    final ruleMap = <String, double>{for (final r in rules) r.bucket: r.value};
    // Merge with default percentages for display
    for (final e in _kDefaultBudgetPercentOfIncome.entries) {
      ruleMap.putIfAbsent(e.key, () => e.value);
    }
    final entries = ruleMap.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final controllers = <String, TextEditingController>{
      for (final e in entries) e.key: TextEditingController(text: e.value.toStringAsFixed(0))
    };
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Budget Rules', style: AppTextStyles.heading3),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Set % of income to suggest per bucket',
                  style: TextStyle(color: Colors.grey[400], fontSize: 13),
                ),
                const SizedBox(height: 16),
                ...entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(e.key, style: const TextStyle(color: Colors.white, fontSize: 14)),
                      ),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: controllers[e.key],
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            suffixText: '%',
                            suffixStyle: TextStyle(color: Colors.grey[500]),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey[400])),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      for (final e in controllers.entries) {
        final value = double.tryParse(e.value.text.trim()) ?? 0;
        if (value > 0) {
          await StatementsDatabase.upsertBudgetRule(e.key, 'percentage', value);
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Budget rules saved')),
        );
      }
    }
    for (final c in controllers.values) {
      c.dispose();
    }
  }
}
