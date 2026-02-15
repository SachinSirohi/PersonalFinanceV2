import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/currency_service.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../services/statements_database.dart';
import '../utils/transaction_filters.dart';

/// Charts: line (income vs expense trend), bar (spending by category), pie (allocation).
class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<({String month, double income, double expense})> _monthlyData = [];
  Map<String, double> _categoryData = {};
  bool _loading = true;
  int _months = 12;
  int _touchedLineIndex = -1;
  int _touchedBarIndex = -1;
  int _touchedPieIndex = -1;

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
      final monthlyList = byMonth.entries
          .map((e) => (month: e.key, income: e.value.income, expense: e.value.expense))
          .toList()
        ..sort((a, b) => a.month.compareTo(b.month));

      final Map<String, double> byCat = {};
      for (final t in nonTransfers) {
        if (!t.type.toLowerCase().contains('debit')) continue;
        final cat = t.attribute.isEmpty ? 'Other' : t.attribute;
        final amt = _currencyService.convertSync(t.amount, t.currency, preferred);
        byCat[cat] = (byCat[cat] ?? 0) + amt;
      }

      setState(() {
        _preferredCurrency = preferred;
        _monthlyData = monthlyList;
        _categoryData = byCat;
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
                Expanded(child: AppWidgets.loadingState(message: 'Loading charts...'))
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    color: const Color(0xFF6366F1),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _chartCard('Income vs expense (last $_months months)', _buildLineChart()),
                          const SizedBox(height: 24),
                          _chartCard('Spending by bucket', _buildBarChart()),
                          const SizedBox(height: 24),
                          _chartCard('Spending allocation', _buildPieChart()),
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

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppWidgets.backButton(context),
          const SizedBox(width: 12),
          Text('Charts', style: AppTextStyles.heading2),
          const Spacer(),
          DropdownButton<int>(
            value: _months,
            dropdownColor: AppColors.surface,
            style: AppTextStyles.body,
            items: [6, 12, 24].map((m) => DropdownMenuItem(value: m, child: Text('$m mo'))).toList(),
            onChanged: (v) {
              if (v != null) setState(() { _months = v; _load(); });
            },
          ),
        ],
      ),
    );
  }

  Widget _chartCard(String title, Widget chart, {Widget? subtitle}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppWidgets.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTextStyles.heading3),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            subtitle,
          ],
          const SizedBox(height: 16),
          SizedBox(height: 220, child: chart),
        ],
      ),
    );
  }

  Widget _buildLineChart() {
    if (_monthlyData.isEmpty) return Center(child: Text('No data', style: AppTextStyles.body));
    final maxY = _monthlyData.fold<double>(0, (m, e) {
      final top = e.income > e.expense ? e.income : e.expense;
      return top > m ? top : m;
    });
    final spotsIncome = <FlSpot>[];
    final spotsExpense = <FlSpot>[];
    for (int i = 0; i < _monthlyData.length; i++) {
      spotsIncome.add(FlSpot(i.toDouble(), _monthlyData[i].income));
      spotsExpense.add(FlSpot(i.toDouble(), _monthlyData[i].expense));
    }
    return LineChart(
      LineChartData(
        gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (v) => FlLine(color: AppColors.border.withValues(alpha: 0.3))),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 50, getTitlesWidget: (v, _) => Text(_formatCompact(v), style: AppTextStyles.caption.copyWith(fontSize: 10)))),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (v, _) {
                if (v.toInt() >= 0 && v.toInt() < _monthlyData.length) {
                  final m = _monthlyData[v.toInt()].month;
                  return Text(m.length >= 7 ? m.substring(5, 7) : m, style: AppTextStyles.caption.copyWith(fontSize: 10));
                }
                return const SizedBox();
              },
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        minX: 0,
        maxX: (_monthlyData.length - 1).toDouble(),
        minY: 0,
        maxY: maxY * 1.1 + 1,
        lineTouchData: LineTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response?.lineBarSpots != null && response!.lineBarSpots!.isNotEmpty) {
              HapticFeedback.selectionClick();
              setState(() => _touchedLineIndex = response.lineBarSpots!.first.spotIndex);
            }
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.surface,
            tooltipRoundedRadius: 8,
            getTooltipItems: (spots) {
              return spots.map((spot) {
                final data = _monthlyData[spot.spotIndex];
                final isIncome = spot.barIndex == 0;
                return LineTooltipItem(
                  '${isIncome ? "Income" : "Expense"}\n$_preferredCurrency ${spot.y.toStringAsFixed(0)}\n${data.month}',
                  AppTextStyles.caption.copyWith(
                    color: isIncome ? AppColors.success : AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spotsIncome,
            isCurved: true,
            color: AppColors.success,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: index == _touchedLineIndex ? 5 : 2,
                color: AppColors.success,
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(show: true, color: AppColors.success.withValues(alpha: 0.15)),
          ),
          LineChartBarData(
            spots: spotsExpense,
            isCurved: true,
            color: AppColors.error,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: index == _touchedLineIndex ? 5 : 2,
                color: AppColors.error,
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(show: true, color: AppColors.error.withValues(alpha: 0.15)),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 250),
    );
  }

  String _formatCompact(double value) {
    if (value.abs() >= 10000000) {
      return '${(value / 10000000).toStringAsFixed(1)}Cr';
    } else if (value.abs() >= 100000) {
      return '${(value / 100000).toStringAsFixed(1)}L';
    } else if (value.abs() >= 1000) {
      return '${(value / 1000).toStringAsFixed(0)}K';
    }
    return value.toStringAsFixed(0);
  }

  Widget _buildBarChart() {
    final entries = _categoryData.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final displayEntries = entries.take(8).toList(); // Limit to 8 categories for readability
    if (displayEntries.isEmpty) return Center(child: Text('No data', style: AppTextStyles.body));
    final maxY = displayEntries.fold<double>(0, (m, e) => e.value > m ? e.value : m);
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY * 1.2 + 1,
        barTouchData: BarTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (response?.spot != null) {
              HapticFeedback.selectionClick();
              setState(() => _touchedBarIndex = response!.spot!.touchedBarGroupIndex);
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.surface,
            tooltipRoundedRadius: 8,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final category = displayEntries[groupIndex].key;
              return BarTooltipItem(
                '$category\n$_preferredCurrency ${rod.toY.toStringAsFixed(0)}',
                AppTextStyles.caption.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 50, getTitlesWidget: (v, _) => Text(_formatCompact(v), style: AppTextStyles.caption.copyWith(fontSize: 10)))),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (v, _) {
                final i = v.toInt();
                if (i >= 0 && i < displayEntries.length) {
                  final label = displayEntries[i].key;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(label.length > 6 ? '${label.substring(0, 6)}..' : label, style: AppTextStyles.caption.copyWith(fontSize: 9), textAlign: TextAlign.center),
                  );
                }
                return const SizedBox();
              },
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (v) => FlLine(color: AppColors.border.withValues(alpha: 0.3))),
        borderData: FlBorderData(show: false),
        barGroups: displayEntries.asMap().entries.map((e) {
          final isTouched = e.key == _touchedBarIndex;
          return BarChartGroupData(
            x: e.key,
            barRods: [
              BarChartRodData(
                toY: e.value.value,
                color: isTouched ? AppColors.primaryLight : AppColors.primary,
                width: isTouched ? 20 : 16,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ],
          );
        }).toList(),
      ),
      duration: const Duration(milliseconds: 250),
    );
  }

  Widget _buildPieChart() {
    final entries = _categoryData.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final displayEntries = entries.take(6).toList();
    if (displayEntries.isEmpty) return Center(child: Text('No data', style: AppTextStyles.body));
    final total = entries.fold<double>(0, (s, e) => s + e.value);
    if (total <= 0) return Center(child: Text('No data', style: AppTextStyles.body));
    const colors = [AppColors.primary, AppColors.success, AppColors.warning, AppColors.error, AppColors.accent, AppColors.info];
    final sections = displayEntries.asMap().entries.map((e) {
      final isTouched = e.key == _touchedPieIndex;
      final pct = (e.value.value / total * 100);
      return PieChartSectionData(
        value: e.value.value,
        title: '${pct.toStringAsFixed(0)}%',
        color: colors[e.key % colors.length],
        radius: isTouched ? 90 : 80,
        titleStyle: TextStyle(
          color: Colors.white,
          fontSize: isTouched ? 14 : 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }).toList();
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: PieChart(
            PieChartData(
              sections: sections,
              sectionsSpace: 2,
              centerSpaceRadius: 30,
              pieTouchData: PieTouchData(
                enabled: true,
                touchCallback: (event, response) {
                  if (response?.touchedSection != null) {
                    HapticFeedback.selectionClick();
                    setState(() => _touchedPieIndex = response!.touchedSection!.touchedSectionIndex);
                  }
                },
              ),
            ),
            duration: const Duration(milliseconds: 250),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: displayEntries.asMap().entries.map((entry) {
              final e = entry.value;
              final pct = (e.value / total * 100).toStringAsFixed(0);
              final isTouched = entry.key == _touchedPieIndex;
              return InkWell(
                onTap: () => setState(() => _touchedPieIndex = entry.key),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: isTouched ? 14 : 10,
                        height: isTouched ? 14 : 10,
                        decoration: BoxDecoration(
                          color: colors[entry.key % colors.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${e.key} $pct%',
                              style: AppTextStyles.caption.copyWith(
                                color: isTouched ? AppColors.textPrimary : AppColors.textSecondary,
                                fontWeight: isTouched ? FontWeight.w600 : FontWeight.w400,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (isTouched)
                              Text(
                                '$_preferredCurrency ${e.value.toStringAsFixed(0)}',
                                style: AppTextStyles.caption.copyWith(fontSize: 10, color: colors[entry.key % colors.length]),
                              ),
                          ],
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
    );
  }
}
