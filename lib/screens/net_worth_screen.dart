import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';

/// Net worth: assets (account balances + manual assets) − liabilities (manual).
class NetWorthScreen extends StatefulWidget {
  const NetWorthScreen({super.key});

  @override
  State<NetWorthScreen> createState() => _NetWorthScreenState();
}

class _NetWorthScreenState extends State<NetWorthScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<AccountRecord> _accounts = [];
  Map<int, AccountBalanceRecord> _accountBalances = {};
  List<ManualAssetRecord> _assets = [];
  List<ManualLiabilityRecord> _liabilities = [];
  List<NetWorthSnapshotRecord> _snapshots = [];
  bool _loading = true;
  int _selectedTouchIndex = -1;

  static const List<String> assetTypes = ['Cash', 'FD', 'Real Estate', 'Equity', 'Mutual Fund', 'Other'];
  static const List<String> liabilityTypes = ['Loan', 'Credit Card', 'EMI', 'Other'];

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
      final balances = await StatementsDatabase.getLatestAccountBalances();
      final assets = await StatementsDatabase.getManualAssets();
      final liabilities = await StatementsDatabase.getManualLiabilities();
      
      // Load snapshots for trend chart
      final now = DateTime.now();
      final snapshots = await StatementsDatabase.getNetWorthSnapshotsInRange(
        dateFrom: DateTime(now.year - 1, now.month, 1),
        dateTo: now,
      );
      
      setState(() {
        _preferredCurrency = preferred;
        _accounts = accounts;
        _accountBalances = balances;
        _assets = assets;
        _liabilities = liabilities;
        _snapshots = snapshots;
        _loading = false;
      });
      
      // Save today's snapshot
      await _saveSnapshot();
    } catch (e) {
      setState(() => _loading = false);
    }
  }
  
  Future<void> _saveSnapshot() async {
    await StatementsDatabase.saveNetWorthSnapshot(
      netWorth: _netWorth,
      totalAssets: _totalAssets,
      totalLiabilities: _totalLiabilities,
      currency: _preferredCurrency,
    );
  }

  double _toPreferred(double amount, String currency) =>
      _currencyService.convertSync(amount, currency, _preferredCurrency);

  double get _totalAccountBalances {
    double sum = 0;
    for (final e in _accountBalances.values) {
      sum += _toPreferred(e.balance, e.currency);
    }
    return sum;
  }

  double get _totalAssets {
    double sum = _totalAccountBalances;
    for (final a in _assets) {
      sum += _toPreferred(a.amount, a.currency);
    }
    return sum;
  }

  double get _totalLiabilities {
    double sum = 0;
    for (final l in _liabilities) {
      sum += _toPreferred(l.amount, l.currency);
    }
    return sum;
  }

  double get _netWorth => _totalAssets - _totalLiabilities;

  Future<void> _addAccountBalance(AccountRecord account) async {
    final balanceController = TextEditingController();
    final currencyController = TextEditingController(text: account.currency.isNotEmpty ? account.currency : _preferredCurrency);
    final date = DateTime.now();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Balance: ${account.displayLabel}', style: AppTextStyles.heading3),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: balanceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: AppTextStyles.body,
              decoration: const InputDecoration(labelText: 'Balance', labelStyle: TextStyle(color: AppColors.textTertiary)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: currencyController,
              style: AppTextStyles.body,
              decoration: const InputDecoration(labelText: 'Currency', labelStyle: TextStyle(color: AppColors.textTertiary)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel', style: AppTextStyles.body)),
          ElevatedButton(
            onPressed: () async {
              final amt = double.tryParse(balanceController.text.trim());
              if (amt != null) {
                await StatementsDatabase.setAccountBalance(
                  account.id,
                  amt,
                  currencyController.text.trim().isEmpty ? _preferredCurrency : currencyController.text.trim(),
                  date,
                );
                Navigator.pop(context, true);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == true) _load();
  }

  Future<void> _addOrEditAsset(ManualAssetRecord? existing) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final amountController = TextEditingController(text: existing?.amount.toString() ?? '');
    final currencyController = TextEditingController(text: existing?.currency ?? _preferredCurrency);
    String type = existing?.type ?? 'Other';
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: Text(existing == null ? 'Add asset' : 'Edit asset', style: AppTextStyles.heading3),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Name', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Amount', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String>(
                    value: type,
                    isExpanded: true,
                    dropdownColor: AppColors.surface,
                    style: AppTextStyles.body,
                    items: assetTypes.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setDialog(() => type = v ?? type),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: currencyController,
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Currency', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await StatementsDatabase.deleteManualAsset(existing.id);
                    Navigator.pop(context, true);
                  },
                  child: const Text('Delete', style: TextStyle(color: AppColors.error)),
                ),
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel', style: AppTextStyles.body)),
              ElevatedButton(
                onPressed: () async {
                  final amt = double.tryParse(amountController.text.trim());
                  final currency = currencyController.text.trim().isNotEmpty ? currencyController.text.trim() : _preferredCurrency;
                  if (amt != null && nameController.text.trim().isNotEmpty) {
                    if (existing != null) {
                      await StatementsDatabase.updateManualAsset(ManualAssetRecord(
                        id: existing.id,
                        name: nameController.text.trim(),
                        amount: amt,
                        currency: currency,
                        type: type,
                        asOfDate: existing.asOfDate,
                        createdAt: existing.createdAt,
                      ));
                    } else {
                      await StatementsDatabase.insertManualAsset(ManualAssetRecord(
                        id: 0,
                        name: nameController.text.trim(),
                        amount: amt,
                        currency: currency,
                        type: type,
                        asOfDate: null,
                        createdAt: DateTime.now(),
                      ));
                    }
                    Navigator.pop(context, true);
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (result == true) _load();
  }

  Future<void> _addOrEditLiability(ManualLiabilityRecord? existing) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final amountController = TextEditingController(text: existing?.amount.toString() ?? '');
    final currencyController = TextEditingController(text: existing?.currency ?? _preferredCurrency);
    String type = existing?.type ?? 'Other';
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: Text(existing == null ? 'Add liability' : 'Edit liability', style: AppTextStyles.heading3),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Name', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Amount', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String>(
                    value: type,
                    isExpanded: true,
                    dropdownColor: AppColors.surface,
                    style: AppTextStyles.body,
                    items: liabilityTypes.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setDialog(() => type = v ?? type),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: currencyController,
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(labelText: 'Currency', labelStyle: TextStyle(color: AppColors.textTertiary)),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await StatementsDatabase.deleteManualLiability(existing.id);
                    Navigator.pop(context, true);
                  },
                  child: const Text('Delete', style: TextStyle(color: AppColors.error)),
                ),
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel', style: AppTextStyles.body)),
              ElevatedButton(
                onPressed: () async {
                  final amt = double.tryParse(amountController.text.trim());
                  final currency = currencyController.text.trim().isNotEmpty ? currencyController.text.trim() : _preferredCurrency;
                  if (amt != null && nameController.text.trim().isNotEmpty) {
                    if (existing != null) {
                      await StatementsDatabase.updateManualLiability(ManualLiabilityRecord(
                        id: existing.id,
                        name: nameController.text.trim(),
                        amount: amt,
                        currency: currency,
                        type: type,
                        asOfDate: existing.asOfDate,
                        createdAt: existing.createdAt,
                      ));
                    } else {
                      await StatementsDatabase.insertManualLiability(ManualLiabilityRecord(
                        id: 0,
                        name: nameController.text.trim(),
                        amount: amt,
                        currency: currency,
                        type: type,
                        asOfDate: null,
                        createdAt: DateTime.now(),
                      ));
                    }
                    Navigator.pop(context, true);
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (result == true) _load();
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
                Expanded(child: Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary))))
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
                          _summaryCard('Net worth', _netWorth, _netWorth >= 0 ? AppColors.success : AppColors.error),
                          const SizedBox(height: 8),
                          _summaryCard('Total assets', _totalAssets, AppColors.success),
                          const SizedBox(height: 8),
                          _summaryCard('Total liabilities', _totalLiabilities, AppColors.error),
                          if (_snapshots.length >= 2) ...[
                            const SizedBox(height: 24),
                            _netWorthTrendChart(),
                          ],
                          const SizedBox(height: 24),
                          _sectionTitle('Account balances'),
                          ..._accounts.map((acc) {
                            final bal = _accountBalances[acc.id];
                            final amt = bal != null ? _toPreferred(bal.balance, bal.currency) : 0.0;
                            return _listTile(
                              acc.displayLabel,
                              amt,
                              bal != null ? DateFormat('dd MMM yyyy').format(bal.asOfDate) : null,
                              onTap: () => _addAccountBalance(acc),
                            );
                          }),
                          if (_accounts.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text('No accounts. Add accounts in Manage accounts.', style: AppTextStyles.caption),
                            ),
                          const SizedBox(height: 16),
                          _sectionTitle('Manual assets'),
                          ..._assets.map((a) => _listTile(
                                '${a.name} (${a.type})',
                                _toPreferred(a.amount, a.currency),
                                null,
                                onTap: () => _addOrEditAsset(a),
                              )),
                          OutlinedButton.icon(
                            onPressed: () => _addOrEditAsset(null),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add asset'),
                            style: OutlinedButton.styleFrom(foregroundColor: AppColors.success, side: const BorderSide(color: AppColors.success)),
                          ),
                          const SizedBox(height: 16),
                          _sectionTitle('Liabilities'),
                          ..._liabilities.map((l) => _listTile(
                                '${l.name} (${l.type})',
                                -_toPreferred(l.amount, l.currency),
                                null,
                                onTap: () => _addOrEditLiability(l),
                              )),
                          OutlinedButton.icon(
                            onPressed: () => _addOrEditLiability(null),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add liability'),
                            style: OutlinedButton.styleFrom(foregroundColor: AppColors.error, side: const BorderSide(color: AppColors.error)),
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

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.arrow_back_ios_rounded, color: AppColors.textPrimary, size: 20),
            ),
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 8),
          Text('Net worth', style: AppTextStyles.heading2),
        ],
      ),
    );
  }

  Widget _summaryCard(String label, double amount, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppTextStyles.body)),
          Text(
            '$_preferredCurrency ${amount.toStringAsFixed(2)}',
            style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title, style: AppTextStyles.heading3),
    );
  }

  Widget _listTile(String title, double amount, String? subtitle, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.bodyBold),
                  if (subtitle != null) Text(subtitle, style: AppTextStyles.caption),
                ],
              ),
            ),
            Text(
              '$_preferredCurrency ${amount.toStringAsFixed(2)}',
              style: TextStyle(
                color: amount >= 0 ? AppColors.success : AppColors.error,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _netWorthTrendChart() {
    if (_snapshots.isEmpty) return const SizedBox.shrink();
    
    final spots = <FlSpot>[];
    double minY = double.infinity;
    double maxY = double.negativeInfinity;
    
    for (int i = 0; i < _snapshots.length; i++) {
      final nw = _snapshots[i].netWorth;
      spots.add(FlSpot(i.toDouble(), nw));
      if (nw < minY) minY = nw;
      if (nw > maxY) maxY = nw;
    }
    
    // Add padding to Y range
    final range = maxY - minY;
    minY = minY - range * 0.1;
    maxY = maxY + range * 0.1;
    
    // Calculate growth
    final firstValue = _snapshots.first.netWorth;
    final lastValue = _snapshots.last.netWorth;
    final growth = firstValue != 0 ? ((lastValue - firstValue) / firstValue.abs() * 100) : 0.0;
    final isPositive = growth >= 0;
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppWidgets.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Net Worth Trend', style: AppTextStyles.heading3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (isPositive ? AppColors.success : AppColors.error).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      color: isPositive ? AppColors.success : AppColors.error,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${isPositive ? '+' : ''}${growth.toStringAsFixed(1)}%',
                      style: AppTextStyles.caption.copyWith(
                        color: isPositive ? AppColors.success : AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_selectedTouchIndex >= 0 && _selectedTouchIndex < _snapshots.length) ...[
            const SizedBox(height: 8),
            Text(
              '${DateFormat('MMM dd, yyyy').format(_snapshots[_selectedTouchIndex].date)}: $_preferredCurrency ${_snapshots[_selectedTouchIndex].netWorth.toStringAsFixed(0)}',
              style: AppTextStyles.caption.copyWith(color: AppColors.primary),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (v) => FlLine(color: AppColors.border.withValues(alpha: 0.3)),
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 50,
                      getTitlesWidget: (v, _) => Text(
                        _formatCompact(v),
                        style: AppTextStyles.caption.copyWith(fontSize: 10),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: (_snapshots.length / 4).ceilToDouble().clamp(1, 10),
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i >= 0 && i < _snapshots.length) {
                          return Text(
                            DateFormat('MMM').format(_snapshots[i].date),
                            style: AppTextStyles.caption.copyWith(fontSize: 10),
                          );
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
                maxX: (_snapshots.length - 1).toDouble(),
                minY: minY,
                maxY: maxY,
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchCallback: (event, response) {
                    if (response?.lineBarSpots != null && response!.lineBarSpots!.isNotEmpty) {
                      setState(() {
                        _selectedTouchIndex = response.lineBarSpots!.first.spotIndex;
                      });
                    }
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surface,
                    tooltipRoundedRadius: 8,
                    getTooltipItems: (spots) => spots.map((spot) {
                      final snapshot = _snapshots[spot.spotIndex];
                      return LineTooltipItem(
                        '$_preferredCurrency ${snapshot.netWorth.toStringAsFixed(0)}\n${DateFormat('MMM dd').format(snapshot.date)}',
                        AppTextStyles.caption.copyWith(color: AppColors.textPrimary),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: isPositive ? AppColors.success : AppColors.error,
                    barWidth: 3,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                        radius: index == _selectedTouchIndex ? 6 : 3,
                        color: isPositive ? AppColors.success : AppColors.error,
                        strokeWidth: 2,
                        strokeColor: AppColors.surface,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          (isPositive ? AppColors.success : AppColors.error).withValues(alpha: 0.3),
                          (isPositive ? AppColors.success : AppColors.error).withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              duration: const Duration(milliseconds: 250),
            ),
          ),
        ],
      ),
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
}
