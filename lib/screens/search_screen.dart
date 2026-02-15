import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_extraction_schema.dart';
import 'edit_transaction_screen.dart';

/// Global search across transactions, accounts, categories.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final CurrencyService _currencyService = CurrencyService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<TransactionRecord> _results = [];
  List<AccountRecord> _accountResults = [];
  List<String> _recentSearches = [];
  bool _loading = false;
  bool _hasSearched = false;

  static final List<String> _categoryFilters = ['All', ...kAttributes];
  String _selectedCategory = 'All';
  String _selectedType = 'All'; // All, Credit, Debit

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _currencyService.ensureRatesLoaded();
    final preferred = await _currencyService.getPreferredCurrency();
    setState(() => _preferredCurrency = preferred);
    // Auto-focus search field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _accountResults = [];
        _hasSearched = false;
      });
      return;
    }

    setState(() => _loading = true);

    try {
      // Search transactions
      final transactions = await StatementsDatabase.getTransactionsFiltered(
        keyword: query,
        type: _selectedType == 'All' ? null : _selectedType,
        attribute: _selectedCategory == 'All' ? null : _selectedCategory,
      );

      // Search accounts
      final allAccounts = await StatementsDatabase.getAccounts();
      final matchingAccounts = allAccounts.where((a) =>
        a.displayLabel.toLowerCase().contains(query.toLowerCase()) ||
        a.senderEmail.toLowerCase().contains(query.toLowerCase())
      ).toList();

      // Add to recent searches
      if (!_recentSearches.contains(query)) {
        _recentSearches.insert(0, query);
        if (_recentSearches.length > 5) {
          _recentSearches = _recentSearches.take(5).toList();
        }
      }

      setState(() {
        _results = transactions.take(50).toList();
        _accountResults = matchingAccounts;
        _loading = false;
        _hasSearched = true;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _hasSearched = true;
      });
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
              _buildSearchHeader(),
              _buildFilters(),
              Expanded(
                child: _loading
                    ? AppWidgets.loadingState()
                    : _hasSearched
                        ? _buildResults()
                        : _buildRecentSearches(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchHeader() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppWidgets.backButton(context),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _focusNode,
              style: AppTextStyles.body,
              decoration: InputDecoration(
                hintText: 'Search transactions, accounts...',
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textTertiary),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, color: AppColors.textTertiary),
                        onPressed: () {
                          _searchController.clear();
                          _search('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (value) => _search(value),
              onSubmitted: (value) => _search(value),
              textInputAction: TextInputAction.search,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Type filter
          _filterChip(
            label: _selectedType,
            options: ['All', 'Credit', 'Debit'],
            onSelected: (value) {
              setState(() => _selectedType = value);
              _search(_searchController.text);
            },
          ),
          const SizedBox(width: 8),
          // Category filter
          _filterChip(
            label: _selectedCategory,
            options: _categoryFilters,
            onSelected: (value) {
              setState(() => _selectedCategory = value);
              _search(_searchController.text);
            },
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required List<String> options,
    required ValueChanged<String> onSelected,
  }) {
    return PopupMenuButton<String>(
      onSelected: onSelected,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: label != 'All' ? AppColors.primary.withValues(alpha: 0.2) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: label != 'All' ? AppColors.primary : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: label != 'All' ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down_rounded,
              color: label != 'All' ? AppColors.primary : AppColors.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
      itemBuilder: (context) => options
          .map((o) => PopupMenuItem(
                value: o,
                child: Text(o, style: AppTextStyles.body),
              ))
          .toList(),
    );
  }

  Widget _buildRecentSearches() {
    if (_recentSearches.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_rounded, color: AppColors.textTertiary, size: 64),
            const SizedBox(height: 16),
            Text('Search for transactions', style: AppTextStyles.heading3),
            const SizedBox(height: 8),
            Text(
              'Search by description, counterparty,\ncategory, or amount',
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Recent Searches', style: AppTextStyles.heading3),
        const SizedBox(height: 12),
        ..._recentSearches.map((search) => ListTile(
              leading: const Icon(Icons.history_rounded, color: AppColors.textTertiary),
              title: Text(search, style: AppTextStyles.body),
              onTap: () {
                _searchController.text = search;
                _search(search);
              },
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, color: AppColors.textTertiary, size: 18),
                onPressed: () {
                  setState(() => _recentSearches.remove(search));
                },
              ),
            )),
      ],
    );
  }

  Widget _buildResults() {
    if (_results.isEmpty && _accountResults.isEmpty) {
      return AppWidgets.emptyState(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        description: 'Try a different search term or adjust filters',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Accounts section
        if (_accountResults.isNotEmpty) ...[
          Text('Accounts (${_accountResults.length})', style: AppTextStyles.heading3),
          const SizedBox(height: 12),
          ..._accountResults.map((a) => _accountTile(a)),
          const SizedBox(height: 24),
        ],
        
        // Transactions section
        if (_results.isNotEmpty) ...[
          Text('Transactions (${_results.length})', style: AppTextStyles.heading3),
          const SizedBox(height: 12),
          ..._results.map((t) => _transactionTile(t)),
        ],
      ],
    );
  }

  Widget _accountTile(AccountRecord account) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: AppWidgets.cardDecoration(),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.account_balance_rounded, color: AppColors.primary, size: 20),
        ),
        title: Text(account.displayLabel, style: AppTextStyles.bodyBold),
        subtitle: Text(account.senderEmail, style: AppTextStyles.caption),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
      ),
    );
  }

  Widget _transactionTile(TransactionRecord t) {
    final amt = _currencyService.convertSync(t.amount, t.currency, _preferredCurrency);
    final isCredit = t.type.toLowerCase().contains('credit');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: AppWidgets.cardDecoration(),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EditTransactionScreen(transaction: t)),
        ),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                    Text(
                      t.description.isNotEmpty ? t.description : t.category,
                      style: AppTextStyles.bodyBold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Row(
                      children: [
                        Text(
                          DateFormat('MMM dd, yyyy').format(t.transactionDate),
                          style: AppTextStyles.caption,
                        ),
                        if (t.category.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              t.category,
                              style: AppTextStyles.caption.copyWith(fontSize: 10, color: AppColors.primary),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (t.counterparty.isNotEmpty)
                      Text(t.counterparty, style: AppTextStyles.caption.copyWith(fontSize: 11)),
                  ],
                ),
              ),
              Text(
                '${isCredit ? '+' : '-'}$_preferredCurrency ${amt.toStringAsFixed(0)}',
                style: AppTextStyles.bodyBold.copyWith(
                  color: isCredit ? AppColors.success : AppColors.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
