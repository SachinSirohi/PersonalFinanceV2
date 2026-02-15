import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/financial_health.dart';
import '../utils/transaction_filters.dart';

/// Enhanced insights: financial health score, spending comparison, tips, and KPIs.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  double _incomeThis = 0;
  double _expenseThis = 0;
  double _incomeLast = 0;
  double _expenseLast = 0;
  String _topCategory = '';
  double _topCategoryAmount = 0;
  int _healthScore = 0;
  String _healthGrade = 'N/A';
  String _healthDescription = '';
  List<({String name, double value, String status})> _kpis = [];
  List<String> _tips = [];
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
      final now = DateTime.now();
      final thisStart = DateTime(now.year, now.month, 1);
      final thisEnd = now;
      final lastStart = DateTime(now.year, now.month - 1, 1);
      final lastEnd = DateTime(now.year, now.month, 0);

      final thisMonth = await StatementsDatabase.getTransactionsFiltered(dateFrom: thisStart, dateTo: thisEnd);
      final lastMonth = await StatementsDatabase.getTransactionsFiltered(dateFrom: lastStart, dateTo: lastEnd);

      // Exclude transfers to avoid double-counting
      final thisMonthNonTransfers = TransactionFilters.excludeTransfers(thisMonth);
      final lastMonthNonTransfers = TransactionFilters.excludeTransfers(lastMonth);

      double incomeThis = 0, expenseThis = 0, incomeLast = 0, expenseLast = 0;
      final Map<String, double> categoryThis = {};
      for (final t in thisMonthNonTransfers) {
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        if (t.type.toLowerCase().contains('credit')) {
          incomeThis += amt;
        } else {
          expenseThis += amt;
          final cat = t.attribute.isEmpty ? 'Other' : t.attribute;
          categoryThis[cat] = (categoryThis[cat] ?? 0) + amt;
        }
      }
      for (final t in lastMonthNonTransfers) {
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        if (t.type.toLowerCase().contains('credit')) incomeLast += amt; else expenseLast += amt;
      }

      String topCat = '';
      double topAmt = 0;
      for (final e in categoryThis.entries) {
        if (e.value > topAmt) {
          topAmt = e.value;
          topCat = e.key;
        }
      }

      // Load net worth data for health score
      final balances = await StatementsDatabase.getLatestAccountBalances();
      final assets = await StatementsDatabase.getManualAssets();
      final liabilities = await StatementsDatabase.getManualLiabilities();
      
      double totalAssets = 0;
      double liquidAssets = 0;
      for (final e in balances.values) {
        final amt = _currencyService.convertSync(e.balance, e.currency, preferred);
        totalAssets += amt;
        liquidAssets += amt; // Bank balances are liquid
      }
      for (final a in assets) {
        final amt = _currencyService.convertSync(a.amount, a.currency, preferred);
        totalAssets += amt;
        if (a.type == 'Cash' || a.type == 'FD') liquidAssets += amt;
      }
      double totalLiabilities = 0;
      for (final l in liabilities) {
        totalLiabilities += _currencyService.convertSync(l.amount, l.currency, preferred);
      }

      // Calculate financial health
      final annualIncome = incomeThis * 12;
      final health = FinancialHealth.calculate(
        monthlyIncome: incomeThis,
        monthlyExpense: expenseThis,
        totalAssets: totalAssets,
        liquidAssets: liquidAssets,
        totalLiabilities: totalLiabilities,
        annualIncome: annualIncome,
      );

      // Calculate KPIs for display
      final savingsRate = incomeThis > 0 ? ((incomeThis - expenseThis) / incomeThis * 100) : 0.0;
      final expenseRatio = incomeThis > 0 ? (expenseThis / incomeThis * 100) : 0.0;
      final emergencyMonths = expenseThis > 0 ? (liquidAssets / expenseThis) : 0.0;
      final debtRatio = annualIncome > 0 ? (totalLiabilities / annualIncome * 100) : 0.0;

      final tips = FinancialHealth.generateTips(
        savingsRate: savingsRate,
        expenseRatio: expenseRatio,
        emergencyMonths: emergencyMonths,
        debtRatio: debtRatio,
        topSpendingCategory: topCat.isNotEmpty ? topCat : null,
      );

      setState(() {
        _preferredCurrency = preferred;
        _incomeThis = incomeThis;
        _expenseThis = expenseThis;
        _incomeLast = incomeLast;
        _expenseLast = expenseLast;
        _topCategory = topCat;
        _topCategoryAmount = topAmt;
        _healthScore = health.score;
        _healthGrade = health.grade;
        _healthDescription = health.description;
        _kpis = health.kpis;
        _tips = tips;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final netThis = _incomeThis - _expenseThis;
    final spendingChange = _expenseLast > 0
        ? ((_expenseThis - _expenseLast) / _expenseLast * 100)
        : (_expenseThis > 0 ? 100.0 : 0.0);
    final incomeChange = _incomeLast > 0
        ? ((_incomeThis - _incomeLast) / _incomeLast * 100)
        : (_incomeThis > 0 ? 100.0 : 0.0);

    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary))))
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    color: AppColors.primary,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Financial Health Score Card
                          _healthScoreCard(),
                          const SizedBox(height: 16),
                          
                          // KPIs Grid
                          if (_kpis.isNotEmpty) ...[
                            Text('Key Metrics', style: AppTextStyles.heading3),
                            const SizedBox(height: 12),
                            _kpiGrid(),
                            const SizedBox(height: 24),
                          ],
                          
                          // Tips Section
                          if (_tips.isNotEmpty) ...[
                            Text('Tips & Insights', style: AppTextStyles.heading3),
                            const SizedBox(height: 12),
                            ..._tips.map((tip) => _tipCard(tip)),
                            const SizedBox(height: 24),
                          ],
                          
                          // Monthly Comparison
                          Text('Monthly Comparison', style: AppTextStyles.heading3),
                          const SizedBox(height: 12),
                          _insightCard(
                            Icons.trending_up_rounded,
                            'This month (${DateFormat('MMM yyyy').format(DateTime.now())})',
                            netThis >= 0
                                ? 'Surplus: $_preferredCurrency ${netThis.toStringAsFixed(0)}'
                                : 'Deficit: $_preferredCurrency ${(-netThis).toStringAsFixed(0)}',
                            netThis >= 0 ? AppColors.success : AppColors.error,
                          ),
                          _insightCard(
                            Icons.compare_arrows_rounded,
                            'Spending vs last month',
                            spendingChange >= 0
                                ? 'Up ${spendingChange.toStringAsFixed(1)}%'
                                : 'Down ${(-spendingChange).toStringAsFixed(1)}%',
                            spendingChange <= 0 ? AppColors.success : AppColors.error,
                          ),
                          _insightCard(
                            Icons.arrow_upward_rounded,
                            'Income vs last month',
                            incomeChange >= 0
                                ? 'Up ${incomeChange.toStringAsFixed(1)}%'
                                : 'Down ${(-incomeChange).toStringAsFixed(1)}%',
                            incomeChange >= 0 ? AppColors.success : AppColors.error,
                          ),
                          if (_topCategory.isNotEmpty)
                            _insightCard(
                              Icons.pie_chart_rounded,
                              'Top spending category',
                              '$_topCategory: $_preferredCurrency ${_topCategoryAmount.toStringAsFixed(0)}',
                              AppColors.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _healthScoreCard() {
    Color scoreColor = AppColors.success;
    if (_healthScore < 40) scoreColor = AppColors.error;
    else if (_healthScore < 60) scoreColor = AppColors.warning;
    else if (_healthScore < 80) scoreColor = AppColors.info;

    return AppWidgets.gradientCard(
      gradientColors: [
        scoreColor.withValues(alpha: 0.25),
        scoreColor.withValues(alpha: 0.1),
        AppColors.surface,
      ],
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 100,
                    height: 100,
                    child: CircularProgressIndicator(
                      value: _healthScore / 100,
                      strokeWidth: 10,
                      backgroundColor: AppColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$_healthScore',
                        style: AppTextStyles.heading1.copyWith(
                          color: scoreColor,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _healthGrade,
                        style: AppTextStyles.caption.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Financial Health', style: AppTextStyles.heading3),
                    SizedBox(height: AppSpacing.sm),
                    Text(
                      _healthDescription,
                      style: AppTextStyles.body.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpiGrid() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: _kpis.map((kpi) {
        Color statusColor = AppColors.success;
        IconData statusIcon = Icons.check_circle_rounded;
        if (kpi.status == 'poor') {
          statusColor = AppColors.error;
          statusIcon = Icons.error_rounded;
        } else if (kpi.status == 'fair') {
          statusColor = AppColors.warning;
          statusIcon = Icons.warning_rounded;
        } else if (kpi.status == 'good') {
          statusColor = AppColors.info;
          statusIcon = Icons.info_rounded;
        }

        String valueText = '';
        if (kpi.name == 'Savings Rate' || kpi.name == 'Expense-to-Income' || kpi.name == 'Debt-to-Income') {
          valueText = '${kpi.value.toStringAsFixed(1)}%';
        } else if (kpi.name == 'Emergency Fund') {
          valueText = '${kpi.value.toStringAsFixed(1)} mo';
        } else {
          valueText = kpi.value.toStringAsFixed(1);
        }

        return Container(
          width: (MediaQuery.of(context).size.width - 56) / 2,
          padding: const EdgeInsets.all(14),
          decoration: AppWidgets.cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(statusIcon, color: statusColor, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(kpi.name, style: AppTextStyles.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(valueText, style: AppTextStyles.heading3.copyWith(color: statusColor)),
              Text(kpi.status.toUpperCase(), style: AppTextStyles.caption.copyWith(fontSize: 10)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _tipCard(String tip) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: AppWidgets.cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tip.substring(0, 2), style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(tip.substring(2).trim(), style: AppTextStyles.body),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppWidgets.backButton(context),
          const SizedBox(width: 12),
          Text('Insights', style: AppTextStyles.heading2),
        ],
      ),
    );
  }

  Widget _insightCard(IconData icon, String title, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.caption),
                const SizedBox(height: 4),
                Text(value, style: AppTextStyles.bodyBold.copyWith(color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
