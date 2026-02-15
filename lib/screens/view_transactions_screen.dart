import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import 'edit_transaction_screen.dart';

/// Shows all transactions from local DB (created by Gemini Analysis).
/// Logs a summary to debugPrint so "adb logcat | grep flutter" shows data when app is run in debug.
class ViewTransactionsScreen extends StatefulWidget {
  const ViewTransactionsScreen({super.key});

  @override
  State<ViewTransactionsScreen> createState() => _ViewTransactionsScreenState();
}

class _ViewTransactionsScreenState extends State<ViewTransactionsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<TransactionRecord> _transactions = [];
  Map<int, AccountRecord> _accounts = {};
  Map<int, StatementRecord> _statements = {};
  bool _loading = true;
  bool _loadingMore = false;
  String? _errorMessage;
  bool _filterActive = false;
  DateTime? _filterDateFrom;
  DateTime? _filterDateTo;
  int? _filterAccountId;
  String? _filterCategory;
  String? _filterType;
  String? _filterKeyword;
  int _totalCount = 0;

  static const double _highValueThreshold = 500000; // 5 lakh – show "review" hint
  static const int _pageSize = 50;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
      _transactions = [];
      _totalCount = 0;
    });
    try {
      await _currencyService.ensureRatesLoaded();
      final preferred = await _currencyService.getPreferredCurrency();
      final accounts = await StatementsDatabase.getAccounts();
      final accountMap = {for (final a in accounts) a.id: a};
      final allStatements = await StatementsDatabase.getAllStatementsWithText();
      final statementMap = {for (final s in allStatements) s.id: s};

      final int totalCount = _filterActive
          ? await StatementsDatabase.getTransactionsFilteredCount(
              dateFrom: _filterDateFrom,
              dateTo: _filterDateTo,
              accountId: _filterAccountId,
              category: _filterCategory?.isEmpty ?? true ? null : _filterCategory,
              type: _filterType?.isEmpty ?? true ? null : _filterType,
              keyword: _filterKeyword?.isEmpty ?? true ? null : _filterKeyword,
            )
          : await StatementsDatabase.getTransactionCount();

      final list = _filterActive
          ? await StatementsDatabase.getTransactionsFiltered(
              dateFrom: _filterDateFrom,
              dateTo: _filterDateTo,
              accountId: _filterAccountId,
              category: _filterCategory?.isEmpty ?? true ? null : _filterCategory,
              type: _filterType?.isEmpty ?? true ? null : _filterType,
              keyword: _filterKeyword?.isEmpty ?? true ? null : _filterKeyword,
              limit: _pageSize,
              offset: 0,
            )
          : await StatementsDatabase.getTransactionsPaginated(limit: _pageSize, offset: 0);

      setState(() {
        _preferredCurrency = preferred;
        _accounts = accountMap;
        _statements = statementMap;
        _transactions = list;
        _totalCount = totalCount;
        _loading = false;
      });
      _logToLogcat(list, accountMap, statementMap);
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _transactions.length >= _totalCount) return;
    setState(() => _loadingMore = true);
    try {
      final list = _filterActive
          ? await StatementsDatabase.getTransactionsFiltered(
              dateFrom: _filterDateFrom,
              dateTo: _filterDateTo,
              accountId: _filterAccountId,
              category: _filterCategory?.isEmpty ?? true ? null : _filterCategory,
              type: _filterType?.isEmpty ?? true ? null : _filterType,
              keyword: _filterKeyword?.isEmpty ?? true ? null : _filterKeyword,
              limit: _pageSize,
              offset: _transactions.length,
            )
          : await StatementsDatabase.getTransactionsPaginated(limit: _pageSize, offset: _transactions.length);
      setState(() {
        _transactions = [..._transactions, ...list];
        _loadingMore = false;
      });
    } catch (_) {
      setState(() => _loadingMore = false);
    }
  }

  void _logToLogcat(List<TransactionRecord> list, Map<int, AccountRecord> accounts, Map<int, StatementRecord> statements) {
    debugPrint('=== DB Transactions (Gemini) === count=${list.length}');
    for (int i = 0; i < list.length && i < 50; i++) {
      final t = list[i];
      final acc = accounts[t.accountId]?.senderName ?? '?';
      final st = statements[t.statementId];
      final src = st != null ? '${DateFormat('yyyy-MM').format(st.statementDate)} ${st.subject}' : '?';
      debugPrint('  [$i] ${t.transactionDate.toIso8601String().substring(0, 10)} | ${t.type} | ${t.amount} ${t.currency} | ${t.description} | from: $src | $acc');
    }
    if (list.length > 50) debugPrint('  ... and ${list.length - 50} more');
    debugPrint('=== End DB Transactions ===');
  }

  void _clearFilter() {
    setState(() {
      _filterActive = false;
      _filterDateFrom = null;
      _filterDateTo = null;
      _filterAccountId = null;
      _filterCategory = null;
      _filterType = null;
      _filterKeyword = null;
    });
    _load();
  }

  Future<void> _openFilter() async {
    final accounts = _accounts.values.toList();
    final result = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _FilterSheet(
        dateFrom: _filterDateFrom,
        dateTo: _filterDateTo,
        accountId: _filterAccountId,
        accounts: accounts,
        category: _filterCategory,
        type: _filterType,
        keyword: _filterKeyword,
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _filterDateFrom = result['dateFrom'] as DateTime?;
        _filterDateTo = result['dateTo'] as DateTime?;
        _filterAccountId = result['accountId'] as int?;
        _filterCategory = result['category'] as String?;
        _filterType = result['type'] as String?;
        _filterKeyword = result['keyword'] as String?;
        _filterActive = true;
      });
      _load();
    }
  }

  Future<void> _exportCsv({bool exportAll = false}) async {
    try {
      List<TransactionRecord> toExport = _transactions;
      
      // If exportAll, fetch all transactions matching current filter
      if (exportAll && _totalCount > _transactions.length) {
        if (_filterActive) {
          toExport = await StatementsDatabase.getTransactionsFiltered(
            dateFrom: _filterDateFrom,
            dateTo: _filterDateTo,
            accountId: _filterAccountId,
            category: _filterCategory,
            type: _filterType,
            keyword: _filterKeyword,
          );
        } else {
          toExport = await StatementsDatabase.getAllTransactions();
        }
      }

      final dir = await getApplicationDocumentsDirectory();
      final name = 'transactions_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
      final file = File('${dir.path}/$name');
      final header = 'Date,Type,Amount,Currency,Amount$_preferredCurrency,Attribute,Category,SpendingClass,Description,Counterparty,Account\n';
      final rows = toExport.map((t) {
        final acc = _accounts[t.accountId]?.displayLabel ?? '${t.accountId}';
        final converted = _currencyService.convertSync(t.amount, t.currency, _preferredCurrency);
        return '${DateFormat('yyyy-MM-dd').format(t.transactionDate)},${t.type},${t.amount},${t.currency},$converted,${_escapeCsv(t.attribute)},${_escapeCsv(t.category)},${_escapeCsv(t.spendingClass)},${_escapeCsv(t.description)},${_escapeCsv(t.counterparty)},${_escapeCsv(acc)}';
      });
      await file.writeAsString(header + rows.join('\n'));
      await Share.shareXFiles([XFile(file.path)], text: 'Transactions export (${toExport.length} rows)', subject: name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported ${toExport.length} transactions'), behavior: SnackBarBehavior.floating),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e'), behavior: SnackBarBehavior.floating, backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _showExportOptions() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('Export Transactions', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Loaded: ${_transactions.length} of $_totalCount',
              style: TextStyle(color: Colors.grey[400], fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'current'),
            child: Text('Export loaded (${_transactions.length})', style: const TextStyle(color: Colors.white70)),
          ),
          if (_totalCount > _transactions.length)
            ElevatedButton(
              onPressed: () => Navigator.pop(context, 'all'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
              child: Text('Export all ($_totalCount)'),
            ),
        ],
      ),
    );
    if (choice == 'current') {
      await _exportCsv(exportAll: false);
    } else if (choice == 'all') {
      await _exportCsv(exportAll: true);
    }
  }

  String _escapeCsv(String s) {
    if (s.contains(',') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
    return s;
  }

  Future<void> _openEditTransaction(TransactionRecord t) async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => EditTransactionScreen(transaction: t),
      ),
    );
    if (updated == true) _load();
  }

  void _copySummaryToClipboard() {
    final sb = StringBuffer();
    sb.writeln('Transactions: ${_transactions.length}');
    for (final t in _transactions.take(100)) {
      final st = _statements[t.statementId];
      final src = st != null ? ' | from: ${DateFormat('yyyy-MM').format(st.statementDate)} ${st.subject}' : '';
      sb.writeln('${DateFormat('yyyy-MM-dd').format(t.transactionDate)} | ${t.type} | ${t.amount} ${t.currency} | ${t.attribute} | ${t.description}$src');
    }
    if (_transactions.length > 100) sb.writeln('... and ${_transactions.length - 100} more');
    Clipboard.setData(ClipboardData(text: sb.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Summary copied to clipboard'), behavior: SnackBarBehavior.floating),
    );
  }

  int get _highValueCount => _transactions.where((t) => t.amount >= _highValueThreshold).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(child: _buildBody()),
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
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
            ),
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'View transactions',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                if (!_loading && _errorMessage == null)
                  Text(
                    _totalCount > 0
                        ? 'Showing ${_transactions.length} of $_totalCount'
                        : '${_transactions.length} from DB',
                    style: TextStyle(color: Colors.grey[400], fontSize: 12),
                  ),
              ],
            ),
          ),
          if (!_loading && _transactions.isNotEmpty) ...[
            if (_filterActive)
              IconButton(
                icon: const Icon(Icons.filter_alt_off_rounded, color: Color(0xFFF59E0B)),
                onPressed: _clearFilter,
                tooltip: 'Clear filter',
              ),
            IconButton(
              icon: const Icon(Icons.filter_list_rounded, color: Color(0xFF6366F1)),
              onPressed: _openFilter,
              tooltip: 'Filter',
            ),
            IconButton(
              icon: const Icon(Icons.upload_rounded, color: Color(0xFF10B981)),
              onPressed: _showExportOptions,
              tooltip: 'Export CSV',
            ),
            IconButton(
              icon: const Icon(Icons.copy_rounded, color: Color(0xFF6366F1)),
              onPressed: _copySummaryToClipboard,
              tooltip: 'Copy summary',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return AppWidgets.loadingState(message: 'Loading transactions...');
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.red[300], size: 48),
              const SizedBox(height: 16),
              Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[400])),
            ],
          ),
        ),
      );
    }
    if (_transactions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long_rounded, size: 64, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              'No transactions yet',
              style: TextStyle(color: Colors.grey[400], fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Run Analysis from Manage Accounts to extract transactions via Gemini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[500], fontSize: 14),
            ),
          ],
        ),
      );
    }
    final hasMore = _transactions.length < _totalCount;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        if (_highValueCount > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Color(0xFFF59E0B), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$_highValueCount transaction(s) ≥ 5 lakh – verify against statement PDF if unsure.',
                    style: TextStyle(color: Colors.grey[200], fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ..._transactions.map((t) {
          final acc = _accounts[t.accountId];
          final accountName = acc?.displayLabel ?? 'Account ${t.accountId}';
          final st = _statements[t.statementId];
          final sourceLabel = st != null ? '${DateFormat('MMM yyyy').format(st.statementDate)} · ${st.subject}' : null;
          final displayAmount = _currencyService.convertSync(t.amount, t.currency, _preferredCurrency);
          return _TransactionTile(
            transaction: t,
            accountName: accountName,
            sourceLabel: sourceLabel,
            isHighValue: t.amount >= _highValueThreshold,
            onTap: () => _openEditTransaction(t),
            displayAmount: displayAmount,
            displayCurrency: _preferredCurrency,
          );
        }),
        if (hasMore)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: _loadingMore
                  ? const SizedBox(
                      height: 32,
                      width: 32,
                      child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1))),
                    )
                  : TextButton.icon(
                      onPressed: _loadMore,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                      label: Text('Load more (${_totalCount - _transactions.length} remaining)'),
                      style: TextButton.styleFrom(foregroundColor: const Color(0xFF6366F1)),
                    ),
            ),
          ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionRecord transaction;
  final String accountName;
  final String? sourceLabel;
  final bool isHighValue;
  final VoidCallback? onTap;
  final double displayAmount;
  final String displayCurrency;

  const _TransactionTile({
    required this.transaction,
    required this.accountName,
    this.sourceLabel,
    this.isHighValue = false,
    this.onTap,
    required this.displayAmount,
    required this.displayCurrency,
  });

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final isCredit = t.type.toLowerCase().contains('credit');
    final amountColor = isCredit ? AppColors.income : AppColors.expense;
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        margin: EdgeInsets.only(bottom: AppSpacing.sm),
        padding: EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isHighValue 
                ? AppColors.warning.withValues(alpha: 0.6) 
                : AppColors.border,
            width: isHighValue ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Type badge with color accent
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: amountColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    t.type,
                    style: AppTextStyles.caption.copyWith(
                      color: amountColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(width: AppSpacing.sm),
                Text(
                  DateFormat('dd MMM yyyy').format(t.transactionDate),
                  style: AppTextStyles.caption,
                ),
                const Spacer(),
                // Amount
                Text(
                  '$displayCurrency ${displayAmount.toStringAsFixed(2)}',
                  style: AppTextStyles.bodyBold.copyWith(
                    color: isHighValue ? AppColors.warning : amountColor,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            if (t.description.isNotEmpty) ...[ 
              SizedBox(height: AppSpacing.sm),
              Text(
                t.description,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (t.attribute.isNotEmpty || t.category.isNotEmpty || t.spendingClass.isNotEmpty) ...[
              SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  if (t.attribute.isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        t.attribute,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.primaryLight,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  if (t.category.isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        t.category,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.success,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  if (t.spendingClass.isNotEmpty && t.spendingClass != 'Unknown')
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        t.spendingClass,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.warning,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (t.classificationReason.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  'Why: ${t.classificationReason}',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            SizedBox(height: AppSpacing.xs),
            if (sourceLabel != null)
              Text(
                'From: $sourceLabel',
                style: AppTextStyles.caption.copyWith(fontSize: 10),
              ),
            Text(
              accountName,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final int? accountId;
  final List<AccountRecord> accounts;
  final String? category;
  final String? type;
  final String? keyword;

  const _FilterSheet({
    this.dateFrom,
    this.dateTo,
    this.accountId,
    required this.accounts,
    this.category,
    this.type,
    this.keyword,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DateTime? _dateFrom;
  late DateTime? _dateTo;
  late int? _accountId;
  late TextEditingController _categoryController;
  late TextEditingController _typeController;
  late TextEditingController _keywordController;

  @override
  void initState() {
    super.initState();
    _dateFrom = widget.dateFrom;
    _dateTo = widget.dateTo;
    _accountId = widget.accountId;
    _categoryController = TextEditingController(text: widget.category ?? '');
    _typeController = TextEditingController(text: widget.type ?? '');
    _keywordController = TextEditingController(text: widget.keyword ?? '');
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _typeController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).padding.bottom + 24),
      decoration: const BoxDecoration(
        color: Color(0xFF1A1A2E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Filter transactions', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('From: ${_dateFrom != null ? DateFormat('dd MMM yyyy').format(_dateFrom!) : 'Any'}', style: const TextStyle(color: Colors.white70)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _dateFrom ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime.now());
                if (d != null) setState(() => _dateFrom = d);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('To: ${_dateTo != null ? DateFormat('dd MMM yyyy').format(_dateTo!) : 'Any'}', style: const TextStyle(color: Colors.white70)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _dateTo ?? DateTime.now(), firstDate: _dateFrom ?? DateTime(2000), lastDate: DateTime.now());
                if (d != null) setState(() => _dateTo = d);
              },
            ),
            DropdownButton<int>(
              value: _accountId,
              isExpanded: true,
              dropdownColor: const Color(0xFF1A1A2E),
              hint: const Text('All accounts', style: TextStyle(color: Colors.white54)),
              style: const TextStyle(color: Colors.white),
              items: [null, ...widget.accounts.map((a) => a.id)].map((id) {
                return DropdownMenuItem(
                  value: id,
                  child: Text(id == null ? 'All accounts' : widget.accounts.firstWhere((x) => x.id == id).displayLabel),
                );
              }).toList(),
              onChanged: (v) => setState(() => _accountId = v),
            ),
            TextField(
              controller: _categoryController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Category (exact)',
                labelStyle: TextStyle(color: Colors.grey),
                filled: true,
                fillColor: Color(0xFF252542),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _typeController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Type (e.g. Credit, Debit)',
                labelStyle: TextStyle(color: Colors.grey),
                filled: true,
                fillColor: Color(0xFF252542),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _keywordController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Keyword (description/counterparty)',
                labelStyle: TextStyle(color: Colors.grey),
                filled: true,
                fillColor: Color(0xFF252542),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.grey),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context, {
                        'dateFrom': _dateFrom,
                        'dateTo': _dateTo,
                        'accountId': _accountId,
                        'category': _categoryController.text.trim().isEmpty ? null : _categoryController.text.trim(),
                        'type': _typeController.text.trim().isEmpty ? null : _typeController.text.trim(),
                        'keyword': _keywordController.text.trim().isEmpty ? null : _keywordController.text.trim(),
                      });
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
