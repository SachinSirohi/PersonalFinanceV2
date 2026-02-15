import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/gmail_service.dart';
import '../services/password_storage_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/debug_probe.dart';
import '../utils/transaction_filters.dart';
import 'budget_screen.dart';
import 'cashflow_screen.dart';
import 'charts_screen.dart';
import 'edit_transaction_screen.dart';
import 'income_expense_screen.dart';
import 'insights_screen.dart';
import 'net_worth_screen.dart';
import 'reports_screen.dart';
import 'spending_screen.dart';
import 'trend_screen.dart';
import 'view_transactions_screen.dart';

/// Dashboard: net worth hero, income/expense/savings, budget tracker, spending, recent tx, insights, quick actions.
class DashboardScreen extends StatefulWidget {
  final GmailService gmailService;
  final PasswordStorageService passwordStorage;

  const DashboardScreen({
    super.key,
    required this.gmailService,
    required this.passwordStorage,
  });

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

/// Public state class to allow external refresh calls.
typedef DashboardScreenState = _DashboardScreenState;

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  double _income = 0;
  double _expense = 0;
  double _netWorth = 0;
  Map<String, double> _topCategories = {};
  Map<String, double> _actualByBucket = {};
  List<BudgetRecord> _budgets = [];
  List<TransactionRecord> _recentTransactions = [];
  String _insight1 = '';
  String _insight2 = '';
  bool _loading = true;
  bool _hasLoadedOnce = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh when app comes back to foreground
    if (state == AppLifecycleState.resumed && _hasLoadedOnce) {
      _load();
    }
  }
  
  /// Public method to force refresh (called from MainShell when tab is selected).
  void refresh() {
    if (_hasLoadedOnce) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      debugPrint('Dashboard: preferred currency=$preferred, rates loaded=${_currencyService.hasRates}, rateCount=${_currencyService.rateCount}');
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, 1);
      final end = now;

      final transactions = await StatementsDatabase.getTransactionsFiltered(dateFrom: start, dateTo: end);
      debugPrint('Dashboard: loaded ${transactions.length} transactions for $start to $end');
      final totalTxAllTime = (await StatementsDatabase.getAllTransactions()).length;
      debugPrint('Dashboard: total transactions in DB=$totalTxAllTime');
      final totalStatements = (await StatementsDatabase.getAllStatementsWithText()).length;
      debugPrint('Dashboard: total statements with text=$totalStatements');
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H1',
        location: 'dashboard_screen.dart:97',
        message: 'dashboard source transactions loaded',
        data: {
          'preferredCurrency': preferred,
          'transactionsInRange': transactions.length,
          'rangeStart': start.toIso8601String(),
          'rangeEnd': end.toIso8601String(),
        },
      );
      // #endregion
      // Exclude transfers to avoid double-counting
      final nonTransfers = TransactionFilters.excludeTransfers(transactions);
      double income = 0;
      double expense = 0;
      final Map<String, double> byCat = {};
      final Map<String, double> byBucket = {};
      for (final t in nonTransfers) {
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        if (t.type.toLowerCase().contains('credit')) {
          income += amt;
        } else {
          expense += amt;
          final cat = t.attribute.isEmpty ? 'Other' : t.attribute;
          byCat[cat] = (byCat[cat] ?? 0) + amt;
          final bucket = t.attribute.isEmpty ? 'Other' : t.attribute;
          byBucket[bucket] = (byBucket[bucket] ?? 0) + amt;
        }
      }
      final entries = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final top = Map.fromEntries(entries.take(5));

      final balances = await StatementsDatabase.getLatestAccountBalances();
      final assets = await StatementsDatabase.getManualAssets();
      final liabilities = await StatementsDatabase.getManualLiabilities();
      double nw = 0;
      for (final e in balances.values) {
        nw += _currencyService.convertSync(e.balance, e.currency, preferred);
      }
      for (final a in assets) {
        nw += _currencyService.convertSync(a.amount, a.currency, preferred);
      }
      for (final l in liabilities) {
        nw -= _currencyService.convertSync(l.amount, l.currency, preferred);
      }

      final budgets = await StatementsDatabase.getAllBudgets();
      final allTx = await StatementsDatabase.getTransactionsFiltered(dateFrom: DateTime(now.year, now.month - 1), dateTo: end);
      allTx.sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
      final recent = allTx.take(5).toList();

      double expenseLast = 0;
      final lastStart = DateTime(now.year, now.month - 1, 1);
      final lastEnd = DateTime(now.year, now.month, 0);
      final lastMonth = await StatementsDatabase.getTransactionsFiltered(dateFrom: lastStart, dateTo: lastEnd);
      final lastMonthNonTransfers = TransactionFilters.excludeTransfers(lastMonth);
      for (final t in lastMonthNonTransfers) {
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        if (!t.type.toLowerCase().contains('credit')) expenseLast += amt;
      }
      final spendingChange = expenseLast > 0 ? ((expense - expenseLast) / expenseLast * 100) : 0.0;
      final topCat = top.isEmpty ? '' : top.entries.first.key;
      final topAmt = top.isEmpty ? 0.0 : top.entries.first.value;
      final insight1 = expenseLast > 0
          ? 'Spending ${spendingChange >= 0 ? "up" : "down"} ${spendingChange.abs().toStringAsFixed(0)}% vs last month'
          : (expense > 0 ? 'Spending this month: ${NumberFormat.compact().format(expense)} $preferred' : '');
      final insight2 = topCat.isNotEmpty ? 'Top: $topCat – ${NumberFormat.compact().format(topAmt)} $preferred' : '';

      setState(() {
        _preferredCurrency = preferred;
        _income = income;
        _expense = expense;
        _netWorth = nw;
        _topCategories = top;
        _actualByBucket = byBucket;
        _budgets = budgets;
        _recentTransactions = recent;
        _insight1 = insight1;
        _insight2 = insight2;
        _loading = false;
        _hasLoadedOnce = true;
      });
      debugPrint('Dashboard: KPI computed income=$income expense=$expense netWorth=$nw recent=${recent.length}');
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H1',
        location: 'dashboard_screen.dart:179',
        message: 'dashboard kpis computed',
        data: {
          'income': income,
          'expense': expense,
          'netWorth': nw,
          'recentTxCount': recent.length,
          'topCategoryCount': top.length,
        },
      );
      // #endregion
    } catch (e) {
      debugPrint('Dashboard: load error: $e');
      setState(() {
        _loading = false;
        _hasLoadedOnce = true;
      });
    }
  }

  Future<void> _pickPreferredCurrency() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Preferred currency', style: AppTextStyles.heading3),
            const SizedBox(height: 16),
            ...CurrencyService.supportedCurrencies.map((code) => ListTile(
                  title: Text(code, style: AppTextStyles.body),
                  trailing: _preferredCurrency == code ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
                  onTap: () => Navigator.pop(context, code),
                )),
          ],
        ),
      ),
    );
    if (chosen != null && chosen != _preferredCurrency) {
      await _currencyService.setPreferredCurrency(chosen);
      _load();
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final net = _income - _expense;
    final savingsRate = _income > 0 ? (net / _income * 100) : 0.0;
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: _loading
              ? AppWidgets.loadingState(message: 'Loading dashboard...')
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildAppBar(),
                        const SizedBox(height: 8),
                        Text(
                          '${_greeting()} · ${DateFormat('MMM yyyy').format(DateTime.now())}',
                          style: AppTextStyles.caption,
                        ),
                        const SizedBox(height: 16),
                        _netWorthCard(),
                        const SizedBox(height: 16),
                        _incomeExpenseSavingsRow(net, savingsRate),
                        _incomeExpenseSavingsRowSecond(net, savingsRate),
                        const SizedBox(height: 24),
                        _budgetSection(),
                        const SizedBox(height: 24),
                        _spendingSection(),
                        const SizedBox(height: 24),
                        _recentSection(),
                        const SizedBox(height: 24),
                        if (_insight1.isNotEmpty || _insight2.isNotEmpty) _insightsSection(),
                        if (_insight1.isNotEmpty || _insight2.isNotEmpty) const SizedBox(height: 24),
                        _quickActionsGrid(),
                        AppWidgets.brandingFooter(),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    final ratesNote = _currencyService.ratesAsOfDate != null
        ? 'Rates as of ${_formatRatesDate(_currencyService.ratesAsOfDate!)}'
        : 'Rates unavailable';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 36,
              height: 36,
              errorBuilder: (_, __, ___) => Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary, size: 36),
            ),
            const SizedBox(width: 10),
            Text('FinPulse', style: AppTextStyles.heading2),
            const Spacer(),
            InkWell(
              onTap: _pickPreferredCurrency,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_preferredCurrency, style: AppTextStyles.bodyBold.copyWith(color: AppColors.primaryLight)),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down_rounded, color: AppColors.textTertiary, size: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(ratesNote, style: AppTextStyles.caption.copyWith(fontSize: 11, color: AppColors.textTertiary)),
      ],
    );
  }

  String _formatRatesDate(String yyyyMmDd) {
    try {
      final d = DateTime.parse(yyyyMmDd);
      return DateFormat('MMM d, yyyy').format(d);
    } catch (_) {
      return yyyyMmDd;
    }
  }

  Widget _netWorthCard() {
    // Calculate trend (mock for now - you can track historical net worth later)
    final trend = _netWorth > 0 ? '+8%' : '0%';
    
    return Semantics(
      label: 'Total Net Worth: $_preferredCurrency ${NumberFormat.compact().format(_netWorth)}. Tap to view details.',
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NetWorthScreen())),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: AppWidgets.gradientCard(
            gradientColors: [
              AppColors.primary.withValues(alpha: 0.4),
              AppColors.accent.withValues(alpha: 0.3),
              AppColors.primary.withValues(alpha: 0.2),
            ],
            borderRadius: AppRadius.xl,
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        color: AppColors.success,
                        size: 20,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.trending_up_rounded,
                            color: AppColors.success,
                            size: 16,
                          ),
                          SizedBox(width: AppSpacing.xs),
                          Text(
                            trend,
                            style: AppTextStyles.label.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: AppSpacing.md),
                Text(
                  'Total Net Worth',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: AppSpacing.xs),
                Text(
                  '$_preferredCurrency ${NumberFormat.compact().format(_netWorth)}',
                  style: AppTextStyles.heading1.copyWith(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _incomeExpenseSavingsRow(double net, double savingsRate) {
    return Row(
      children: [
        Expanded(
          child: AppWidgets.statCard(
            label: 'Income',
            value: '$_preferredCurrency ${_income.toStringAsFixed(0)}',
            icon: Icons.download_rounded,
            color: AppColors.income,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const IncomeExpenseScreen()),
            ),
          ),
        ),
        SizedBox(width: AppSpacing.md),
        Expanded(
          child: AppWidgets.statCard(
            label: 'Expense',
            value: '$_preferredCurrency ${_expense.toStringAsFixed(0)}',
            icon: Icons.upload_rounded,
            color: AppColors.expense,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SpendingScreen()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _incomeExpenseSavingsRowSecond(double net, double savingsRate) {
    final trend = savingsRate > 0 ? '+${savingsRate.toStringAsFixed(0)}%' : '${savingsRate.toStringAsFixed(0)}%';
    return Padding(
      padding: EdgeInsets.only(top: AppSpacing.md),
      child: AppWidgets.statCard(
        label: 'Savings',
        value: '$_preferredCurrency ${net.toStringAsFixed(0)}',
        icon: Icons.savings_rounded,
        color: AppColors.savings,
        trend: trend,
      ),
    );
  }

  Widget _budgetSection() {
    final budgetList = _budgets.isEmpty
        ? _actualByBucket.entries.map((e) => (bucket: e.key, budget: 0.0, actual: e.value)).toList()
        : _budgets.map((b) {
            final actual = _actualByBucket[b.bucket] ?? 0.0;
            final budget = _currencyService.convertSync(b.amount, b.currency, _preferredCurrency);
            return (bucket: b.bucket, budget: budget, actual: actual);
          }).toList();
    if (budgetList.isEmpty) return const SizedBox.shrink();
    budgetList.sort((a, b) => b.actual.compareTo(a.actual));
    final topBudgets = budgetList.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppWidgets.sectionHeader('Budget', trailing: 'See all', onTrailingTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetScreen()))),
        const SizedBox(height: 8),
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: topBudgets.length,
            itemBuilder: (context, i) {
              final item = topBudgets[i];
              final pct = item.budget > 0 ? (item.actual / item.budget).clamp(0.0, 1.5) : 0.0;
              Color color = AppColors.success;
              if (pct > 1) color = AppColors.error;
              else if (pct >= 0.8) color = AppColors.warning;
              final budgetText = item.budget > 0 ? item.budget.toStringAsFixed(0) : '–';
              return Container(
                width: 140,
                margin: const EdgeInsets.only(right: 12),
                padding: const EdgeInsets.all(12),
                decoration: AppWidgets.cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(item.bucket, style: AppTextStyles.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: pct > 1 ? 1 : pct, backgroundColor: AppColors.border, valueColor: AlwaysStoppedAnimation<Color>(color)),
                    const SizedBox(height: 4),
                    Text('${item.actual.toStringAsFixed(0)} / $budgetText', style: AppTextStyles.caption),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _spendingSection() {
    if (_topCategories.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppWidgets.sectionHeader('Spending', trailing: 'See all', onTrailingTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SpendingScreen()))),
        const SizedBox(height: 8),
        ..._topCategories.entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(e.key.isEmpty ? 'Uncategorized' : e.key, style: AppTextStyles.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text('$_preferredCurrency ${e.value.toStringAsFixed(0)}', style: AppTextStyles.bodyBold.copyWith(color: AppColors.error)),
                ],
              ),
            )),
      ],
    );
  }

  Widget _recentSection() {
    if (_recentTransactions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppWidgets.sectionHeader('Recent', trailing: 'See all', onTrailingTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ViewTransactionsScreen()))),
        const SizedBox(height: 8),
        ..._recentTransactions.map((t) {
          final amt = _currencyService.convertSync(t.amount, t.currency, _preferredCurrency);
          final isCredit = t.type.toLowerCase().contains('credit');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditTransactionScreen(transaction: t)),
                ),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isCredit ? AppColors.success : AppColors.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((t.description.isEmpty ? t.category : t.description), style: AppTextStyles.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(DateFormat('MMM d').format(t.transactionDate), style: AppTextStyles.caption),
                          ],
                        ),
                      ),
                      Text(
                        '${isCredit ? '+' : '-'}$_preferredCurrency ${amt.toStringAsFixed(0)}',
                        style: AppTextStyles.bodyBold.copyWith(color: isCredit ? AppColors.success : AppColors.error),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _insightsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppWidgets.sectionHeader('Insights', trailing: 'See all', onTrailingTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen()))),
        const SizedBox(height: 8),
        if (_insight1.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.trending_up_rounded, color: AppColors.warning, size: 22),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_insight1, style: AppTextStyles.body)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_insight2.isNotEmpty)
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.pie_chart_rounded, color: AppColors.primary, size: 22),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_insight2, style: AppTextStyles.body)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _quickActionsGrid() {
    final actions = [
      ('Charts', Icons.bar_chart_rounded, AppColors.primary, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChartsScreen()))),
      ('Reports', Icons.summarize_rounded, AppColors.info, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
      ('Cashflow', Icons.account_balance_rounded, AppColors.success, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CashflowScreen()))),
      ('Trend', Icons.show_chart_rounded, AppColors.warning, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TrendScreen()))),
      ('Income vs Expense', Icons.compare_arrows_rounded, AppColors.success, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const IncomeExpenseScreen()))),
      ('Net Worth', Icons.account_balance_wallet_rounded, AppColors.accent, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NetWorthScreen()))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick actions', style: AppTextStyles.heading3),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: actions.map((a) => Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: a.$4,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: a.$3.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(a.$2, color: a.$3, size: 24),
                        ),
                        const SizedBox(height: 8),
                        Text(a.$1, style: AppTextStyles.caption, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
              )).toList(),
        ),
      ],
    );
  }
}
