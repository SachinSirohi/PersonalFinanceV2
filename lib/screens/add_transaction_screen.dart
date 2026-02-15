import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/transaction_extraction_schema.dart';

/// Manual transaction entry screen.
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final CurrencyService _currencyService = CurrencyService();
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _counterpartyController = TextEditingController();
  
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<AccountRecord> _accounts = [];
  int? _selectedAccountId;
  String _type = 'Debit';
  String _category = 'Other';
  String _attribute = 'Other';
  String _spendingClass = 'Unknown';
  DateTime _date = DateTime.now();
  bool _loading = true;
  bool _saving = false;

  static const List<String> _types = ['Debit', 'Credit', 'Transfer'];
  static final List<String> _categories = List<String>.from(kCategories);
  static final List<String> _attributes = List<String>.from(kAttributes);
  static final List<String> _spendingClasses = List<String>.from(kSpendingClasses);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _counterpartyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _currencyService.ensureRatesLoaded();
    final preferred = await _currencyService.getPreferredCurrency();
    final accounts = await StatementsDatabase.getAccounts();
    setState(() {
      _preferredCurrency = preferred;
      _accounts = accounts;
      if (accounts.isNotEmpty) _selectedAccountId = accounts.first.id;
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.primary,
            surface: AppColors.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an account')),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final amount = double.parse(_amountController.text.trim());
      
      // Insert the transaction
      await StatementsDatabase.insertTransactions([
        TransactionRow(
          statementId: 0, // Manual entry
          accountId: _selectedAccountId!,
          transactionDate: _date,
          type: _type,
          amount: amount,
          currency: _preferredCurrency,
          attribute: _attribute,
          category: _category,
          spendingClass: _spendingClass,
          description: _descriptionController.text.trim(),
          counterparty: _counterpartyController.text.trim(),
          createdAt: DateTime.now(),
        ),
      ]);

      HapticFeedback.mediumImpact();
      
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaction added successfully')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        body: Container(
          decoration: AppWidgets.screenGradient(),
          child: AppWidgets.loadingState(),
        ),
      );
    }

    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Type selector
                        _buildTypeSelector(),
                        const SizedBox(height: 20),
                        
                        // Amount
                        TextFormField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppTextStyles.heading2,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            hintText: '0.00',
                            prefixText: '$_preferredCurrency ',
                            prefixStyle: AppTextStyles.heading2.copyWith(color: AppColors.textTertiary),
                            filled: true,
                            fillColor: AppColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Enter amount';
                            if (double.tryParse(value) == null) return 'Invalid amount';
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        
                        // Date
                        _buildFormField(
                          label: 'Date',
                          icon: Icons.calendar_today_rounded,
                          onTap: _pickDate,
                          child: Text(
                            DateFormat('EEEE, MMM dd, yyyy').format(_date),
                            style: AppTextStyles.body,
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Account
                        _buildFormField(
                          label: 'Account',
                          icon: Icons.account_balance_rounded,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: _selectedAccountId,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              style: AppTextStyles.body,
                              hint: Text('Select account', style: AppTextStyles.body),
                              items: _accounts.map((a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(a.displayLabel),
                              )).toList(),
                              onChanged: (value) => setState(() => _selectedAccountId = value),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Transaction mode/category
                        _buildFormField(
                          label: 'Mode',
                          icon: Icons.category_rounded,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _category,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              style: AppTextStyles.body,
                              items: _categories.map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c),
                              )).toList(),
                              onChanged: (value) => setState(() => _category = value ?? _category),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Description
                        TextFormField(
                          controller: _descriptionController,
                          style: AppTextStyles.body,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                            prefixIcon: Icon(Icons.description_rounded, color: AppColors.textTertiary),
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Counterparty
                        TextFormField(
                          controller: _counterpartyController,
                          style: AppTextStyles.body,
                          decoration: const InputDecoration(
                            labelText: 'Merchant / Counterparty (optional)',
                            prefixIcon: Icon(Icons.store_rounded, color: AppColors.textTertiary),
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Attribute
                        _buildFormField(
                          label: 'Attribute',
                          icon: Icons.label_rounded,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _attribute,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              style: AppTextStyles.body,
                              items: _attributes.map((a) => DropdownMenuItem(
                                value: a,
                                child: Text(a),
                              )).toList(),
                              onChanged: (value) => setState(() => _attribute = value ?? _attribute),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        _buildFormField(
                          label: 'Needs/Wants/Luxury',
                          icon: Icons.tune_rounded,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _spendingClass,
                              isExpanded: true,
                              dropdownColor: AppColors.surface,
                              style: AppTextStyles.body,
                              items: _spendingClasses.map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(s),
                              )).toList(),
                              onChanged: (value) => setState(() => _spendingClass = value ?? _spendingClass),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                        
                        // Save button
                        ElevatedButton(
                          onPressed: _saving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _type == 'Credit' ? AppColors.success : 
                                           _type == 'Transfer' ? AppColors.primary : AppColors.error,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : Text(
                                  _type == 'Credit' ? 'Add Income' : 
                                  _type == 'Transfer' ? 'Add Transfer' : 'Add Expense',
                                  style: AppTextStyles.bodyBold.copyWith(color: Colors.white),
                                ),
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
          AppWidgets.backButton(context),
          const SizedBox(width: 12),
          Text('Add Transaction', style: AppTextStyles.heading2),
        ],
      ),
    );
  }

  Widget _buildTypeSelector() {
    return Row(
      children: _types.map((type) {
        final isSelected = _type == type;
        Color color = AppColors.error;
        IconData icon = Icons.arrow_upward_rounded;
        if (type == 'Credit') {
          color = AppColors.success;
          icon = Icons.arrow_downward_rounded;
        } else if (type == 'Transfer') {
          color = AppColors.primary;
          icon = Icons.swap_horiz_rounded;
        }
        
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: type != _types.last ? 8 : 0),
            child: InkWell(
              onTap: () => setState(() => _type = type),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: isSelected ? color.withValues(alpha: 0.2) : AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? color : AppColors.border,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(icon, color: isSelected ? color : AppColors.textTertiary, size: 24),
                    const SizedBox(height: 4),
                    Text(
                      type,
                      style: AppTextStyles.caption.copyWith(
                        color: isSelected ? color : AppColors.textTertiary,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFormField({
    required String label,
    required IconData icon,
    required Widget child,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.textTertiary, size: 22),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.caption.copyWith(fontSize: 11)),
                const SizedBox(height: 2),
              ],
            ),
            const Spacer(),
            Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: child)),
          ],
        ),
      ),
    );
  }
}
