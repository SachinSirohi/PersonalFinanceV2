import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/statements_database.dart';
import '../theme/app_widgets.dart';

/// Edit a single transaction: date, type, amount, currency, attribute, category, description, counterparty.
class EditTransactionScreen extends StatefulWidget {
  final TransactionRecord transaction;

  const EditTransactionScreen({super.key, required this.transaction});

  @override
  State<EditTransactionScreen> createState() => _EditTransactionScreenState();
}

class _EditTransactionScreenState extends State<EditTransactionScreen> {
  late TextEditingController _dateController;
  late TextEditingController _typeController;
  late TextEditingController _amountController;
  late TextEditingController _currencyController;
  late TextEditingController _attributeController;
  late TextEditingController _categoryController;
  late TextEditingController _descriptionController;
  late TextEditingController _counterpartyController;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;
    _dateController = TextEditingController(text: DateFormat('yyyy-MM-dd').format(t.transactionDate));
    _typeController = TextEditingController(text: t.type);
    _amountController = TextEditingController(text: t.amount.toString());
    _currencyController = TextEditingController(text: t.currency);
    _attributeController = TextEditingController(text: t.attribute);
    _categoryController = TextEditingController(text: t.category);
    _descriptionController = TextEditingController(text: t.description);
    _counterpartyController = TextEditingController(text: t.counterparty);
  }

  @override
  void dispose() {
    _dateController.dispose();
    _typeController.dispose();
    _amountController.dispose();
    _currencyController.dispose();
    _attributeController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _counterpartyController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: widget.transaction.transactionDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null) _dateController.text = DateFormat('yyyy-MM-dd').format(date);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null) {
      setState(() => _errorMessage = 'Enter a valid amount');
      return;
    }
    DateTime? date = DateTime.tryParse(_dateController.text.trim());
    if (date == null) {
      setState(() => _errorMessage = 'Enter date yyyy-MM-dd');
      return;
    }
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final t = widget.transaction;
      final updated = TransactionRecord(
        id: t.id,
        statementId: t.statementId,
        accountId: t.accountId,
        transactionDate: date,
        type: _typeController.text.trim().isEmpty ? t.type : _typeController.text.trim(),
        amount: amount,
        currency: _currencyController.text.trim(),
        attribute: _attributeController.text.trim(),
        category: _categoryController.text.trim(),
        spendingClass: t.spendingClass,
        description: _descriptionController.text.trim(),
        counterparty: _counterpartyController.text.trim(),
        createdAt: t.createdAt,
      );
      await StatementsDatabase.updateTransaction(updated);
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            content: Text('Transaction updated'),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _saving = false;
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
              _buildAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _field('Date', _dateController, onTap: _pickDate),
                      _field('Type (e.g. Credit/Debit)', _typeController),
                      _field('Amount', _amountController, keyboardType: TextInputType.numberWithOptions(decimal: true)),
                      _field('Currency', _currencyController),
                      _field('Attribute', _attributeController),
                      _field('Category', _categoryController),
                      _field('Description', _descriptionController, maxLines: 2),
                      _field('Counterparty', _counterpartyController),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(_errorMessage!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _saving ? null : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _saving
                            ? const SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                              )
                            : const Text('Save', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ],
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
              decoration: BoxDecoration(color: const Color(0xFF1A1A2E), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
            ),
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 8),
          const Text(
            'Edit transaction',
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController controller, {VoidCallback? onTap, TextInputType? keyboardType, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[400], fontSize: 12)),
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF252542),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: controller,
              onTap: onTap,
              readOnly: onTap != null,
              keyboardType: keyboardType,
              maxLines: maxLines,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
