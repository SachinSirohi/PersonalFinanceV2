import 'package:flutter/material.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';

/// Subscriptions & recurring transactions screen.
class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<RecurringTransactionRecord> _recurring = [];
  List<({String description, String? counterparty, double amount, String currency, int count, String frequency})> _detected = [];
  bool _loading = true;
  bool _detecting = false;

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
      final recurring = await StatementsDatabase.getRecurringTransactions();
      setState(() {
        _preferredCurrency = preferred;
        _recurring = recurring;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _detectRecurring() async {
    setState(() => _detecting = true);
    try {
      final detected = await StatementsDatabase.detectRecurringPatterns();
      setState(() {
        _detected = detected;
        _detecting = false;
      });
      if (detected.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No recurring patterns detected')),
        );
      }
    } catch (e) {
      setState(() => _detecting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error detecting patterns: $e')),
      );
    }
  }

  Future<void> _addFromDetected(({String description, String? counterparty, double amount, String currency, int count, String frequency}) pattern) async {
    final record = RecurringTransactionRecord(
      id: 0,
      description: pattern.description,
      counterparty: pattern.counterparty,
      amount: pattern.amount,
      currency: pattern.currency,
      frequency: pattern.frequency,
      isActive: true,
      createdAt: DateTime.now(),
      type: 'Debit',
    );
    await StatementsDatabase.insertRecurringTransaction(record);
    _load();
    setState(() {
      _detected.remove(pattern);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added "${pattern.description}" as recurring')),
    );
  }

  Future<void> _toggleActive(RecurringTransactionRecord rec) async {
    final updated = RecurringTransactionRecord(
      id: rec.id,
      description: rec.description,
      counterparty: rec.counterparty,
      amount: rec.amount,
      currency: rec.currency,
      frequency: rec.frequency,
      category: rec.category,
      attribute: rec.attribute,
      type: rec.type,
      lastOccurrence: rec.lastOccurrence,
      nextExpected: rec.nextExpected,
      isActive: !rec.isActive,
      createdAt: rec.createdAt,
    );
    await StatementsDatabase.updateRecurringTransaction(updated);
    _load();
  }

  Future<void> _deleteRecurring(RecurringTransactionRecord rec) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete Recurring?', style: AppTextStyles.heading3),
        content: Text('Remove "${rec.description}" from recurring transactions?', style: AppTextStyles.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel', style: AppTextStyles.body)),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await StatementsDatabase.deleteRecurringTransaction(rec.id);
      _load();
    }
  }

  double get _monthlyTotal {
    double total = 0;
    for (final r in _recurring.where((r) => r.isActive)) {
      final amt = _currencyService.convertSync(r.amount, r.currency, _preferredCurrency);
      switch (r.frequency) {
        case 'weekly':
          total += amt * 4.33;
        case 'monthly':
          total += amt;
        case 'quarterly':
          total += amt / 3;
        case 'yearly':
          total += amt / 12;
        default:
          total += amt;
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _recurring.where((r) => r.isActive).length;
    
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              if (_loading)
                const Expanded(
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                )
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
                          // Summary card
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: AppWidgets.cardDecoration(),
                            child: Column(
                              children: [
                                Text('Monthly Recurring', style: AppTextStyles.caption),
                                const SizedBox(height: 8),
                                Text(
                                  '$_preferredCurrency ${_monthlyTotal.toStringAsFixed(0)}',
                                  style: AppTextStyles.heading1.copyWith(color: AppColors.error),
                                ),
                                const SizedBox(height: 4),
                                Text('$activeCount active subscriptions', style: AppTextStyles.caption),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          
                          // Detect button
                          OutlinedButton.icon(
                            onPressed: _detecting ? null : _detectRecurring,
                            icon: _detecting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.search_rounded),
                            label: Text(_detecting ? 'Detecting...' : 'Detect Recurring Transactions'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                            ),
                          ),
                          
                          // Detected patterns
                          if (_detected.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            Text('Detected Patterns', style: AppTextStyles.heading3),
                            const SizedBox(height: 8),
                            Text(
                              'These transactions appear to be recurring. Tap to add.',
                              style: AppTextStyles.caption,
                            ),
                            const SizedBox(height: 12),
                            ..._detected.take(10).map((d) => _detectedCard(d)),
                          ],
                          
                          // Saved recurring
                          if (_recurring.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            Text('Tracked Subscriptions', style: AppTextStyles.heading3),
                            const SizedBox(height: 12),
                            ..._recurring.map((r) => _recurringCard(r)),
                          ],
                          
                          if (_recurring.isEmpty && _detected.isEmpty)
                            _buildEmptyState(),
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
          Text('Subscriptions', style: AppTextStyles.heading2),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.repeat_rounded, color: AppColors.textTertiary, size: 64),
          const SizedBox(height: 16),
          Text('No recurring transactions', style: AppTextStyles.heading3),
          const SizedBox(height: 8),
          Text(
            'Tap "Detect" to find patterns\nin your transaction history',
            textAlign: TextAlign.center,
            style: AppTextStyles.body,
          ),
        ],
      ),
    );
  }

  Widget _detectedCard(({String description, String? counterparty, double amount, String currency, int count, String frequency}) pattern) {
    final amt = _currencyService.convertSync(pattern.amount, pattern.currency, _preferredCurrency);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        onTap: () => _addFromDetected(pattern),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.add_rounded, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pattern.description,
                      style: AppTextStyles.bodyBold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${pattern.count}x • ${pattern.frequency}',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              Text(
                '$_preferredCurrency ${amt.toStringAsFixed(0)}',
                style: AppTextStyles.bodyBold.copyWith(color: AppColors.error),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recurringCard(RecurringTransactionRecord rec) {
    final amt = _currencyService.convertSync(rec.amount, rec.currency, _preferredCurrency);
    final isActive = rec.isActive;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: AppWidgets.cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (isActive ? AppColors.error : AppColors.textTertiary).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.repeat_rounded,
                color: isActive ? AppColors.error : AppColors.textTertiary,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rec.description,
                    style: isActive ? AppTextStyles.bodyBold : AppTextStyles.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    rec.frequency.toUpperCase(),
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
            Text(
              '$_preferredCurrency ${amt.toStringAsFixed(0)}',
              style: AppTextStyles.bodyBold.copyWith(
                color: isActive ? AppColors.error : AppColors.textTertiary,
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: AppColors.textTertiary),
              color: AppColors.surface,
              onSelected: (value) {
                if (value == 'toggle') _toggleActive(rec);
                if (value == 'delete') _deleteRecurring(rec);
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'toggle',
                  child: Text(isActive ? 'Mark Inactive' : 'Mark Active', style: AppTextStyles.body),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete', style: AppTextStyles.body.copyWith(color: AppColors.error)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
