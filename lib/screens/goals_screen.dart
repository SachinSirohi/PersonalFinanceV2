import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/currency_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';

/// Financial goals screen - set and track savings, purchase, and debt payoff goals.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  List<FinancialGoalRecord> _goals = [];
  bool _loading = true;

  static const List<String> goalCategories = ['savings', 'purchase', 'debt_payoff', 'emergency', 'investment'];
  static const Map<String, IconData> categoryIcons = {
    'savings': Icons.savings_rounded,
    'purchase': Icons.shopping_bag_rounded,
    'debt_payoff': Icons.credit_card_off_rounded,
    'emergency': Icons.shield_rounded,
    'investment': Icons.trending_up_rounded,
  };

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
      final goals = await StatementsDatabase.getAllGoals();
      setState(() {
        _preferredCurrency = preferred;
        _goals = goals;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _addOrEditGoal(FinancialGoalRecord? existing) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final targetController = TextEditingController(text: existing?.targetAmount.toString() ?? '');
    final currentController = TextEditingController(text: existing?.currentAmount.toString() ?? '0');
    String category = existing?.category ?? 'savings';
    DateTime? targetDate = existing?.targetDate;

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          return Padding(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 24,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'New Goal' : 'Edit Goal',
                    style: AppTextStyles.heading2,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: nameController,
                    style: AppTextStyles.body,
                    decoration: const InputDecoration(
                      labelText: 'Goal Name',
                      hintText: 'e.g., Emergency Fund, New Car',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: targetController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppTextStyles.body,
                          decoration: InputDecoration(
                            labelText: 'Target Amount',
                            prefixText: '$_preferredCurrency ',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: currentController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: AppTextStyles.body,
                          decoration: InputDecoration(
                            labelText: 'Current Amount',
                            prefixText: '$_preferredCurrency ',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Category', style: AppTextStyles.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: goalCategories.map((cat) {
                      final isSelected = category == cat;
                      return ChoiceChip(
                        label: Text(cat.replaceAll('_', ' ').toUpperCase()),
                        selected: isSelected,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surfaceVariant,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : AppColors.textSecondary,
                          fontSize: 11,
                        ),
                        onSelected: (selected) {
                          if (selected) setSheet(() => category = cat);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: targetDate ?? DateTime.now().add(const Duration(days: 365)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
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
                      if (picked != null) setSheet(() => targetDate = picked);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            targetDate != null
                                ? 'Target: ${DateFormat('MMM dd, yyyy').format(targetDate!)}'
                                : 'Set Target Date (Optional)',
                            style: AppTextStyles.body,
                          ),
                          const Icon(Icons.calendar_today_rounded, color: AppColors.textTertiary, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      if (existing != null)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              await StatementsDatabase.deleteGoal(existing.id);
                              Navigator.pop(context, true);
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: const BorderSide(color: AppColors.error),
                            ),
                            child: const Text('Delete'),
                          ),
                        ),
                      if (existing != null) const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: () async {
                            final target = double.tryParse(targetController.text.trim());
                            final current = double.tryParse(currentController.text.trim()) ?? 0;
                            if (target == null || nameController.text.trim().isEmpty) return;

                            if (existing != null) {
                              await StatementsDatabase.updateGoal(FinancialGoalRecord(
                                id: existing.id,
                                name: nameController.text.trim(),
                                targetAmount: target,
                                currentAmount: current,
                                targetDate: targetDate,
                                category: category,
                                status: current >= target ? 'achieved' : 'active',
                                icon: categoryIcons[category]?.codePoint.toString() ?? 'savings',
                                color: '#6366F1',
                                createdAt: existing.createdAt,
                              ));
                            } else {
                              await StatementsDatabase.insertGoal(FinancialGoalRecord(
                                id: 0,
                                name: nameController.text.trim(),
                                targetAmount: target,
                                currentAmount: current,
                                targetDate: targetDate,
                                category: category,
                                status: 'active',
                                icon: 'savings',
                                color: '#6366F1',
                                createdAt: DateTime.now(),
                              ));
                            }
                            Navigator.pop(context, true);
                          },
                          child: Text(existing == null ? 'Create Goal' : 'Save'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (result == true) _load();
  }

  Future<void> _updateProgress(FinancialGoalRecord goal) async {
    final controller = TextEditingController(text: goal.currentAmount.toString());
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Update Progress', style: AppTextStyles.heading3),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTextStyles.body,
          decoration: InputDecoration(
            labelText: 'Current Amount',
            prefixText: '$_preferredCurrency ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: AppTextStyles.body),
          ),
          ElevatedButton(
            onPressed: () async {
              final current = double.tryParse(controller.text.trim()) ?? goal.currentAmount;
              await StatementsDatabase.updateGoalProgress(goal.id, current);
              if (current >= goal.targetAmount && goal.status == 'active') {
                await StatementsDatabase.updateGoalStatus(goal.id, 'achieved');
              }
              Navigator.pop(context, true);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (result == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final activeGoals = _goals.where((g) => g.status == 'active').toList();
    final achievedGoals = _goals.where((g) => g.status == 'achieved').toList();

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
                    child: _goals.isEmpty
                        ? _buildEmptyState()
                        : SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (activeGoals.isNotEmpty) ...[
                                  Text('Active Goals', style: AppTextStyles.heading3),
                                  const SizedBox(height: 12),
                                  ...activeGoals.map((g) => _goalCard(g)),
                                  const SizedBox(height: 24),
                                ],
                                if (achievedGoals.isNotEmpty) ...[
                                  Text('Achieved Goals', style: AppTextStyles.heading3),
                                  const SizedBox(height: 12),
                                  ...achievedGoals.map((g) => _goalCard(g)),
                                ],
                              ],
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addOrEditGoal(null),
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.add_rounded),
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
          Text('Financial Goals', style: AppTextStyles.heading2),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.flag_rounded, color: AppColors.textTertiary, size: 64),
          const SizedBox(height: 16),
          Text('No goals yet', style: AppTextStyles.heading3),
          const SizedBox(height: 8),
          Text(
            'Create your first financial goal\nto start tracking your progress',
            textAlign: TextAlign.center,
            style: AppTextStyles.body,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _addOrEditGoal(null),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create Goal'),
          ),
        ],
      ),
    );
  }

  Widget _goalCard(FinancialGoalRecord goal) {
    final progress = goal.progress;
    final remaining = goal.targetAmount - goal.currentAmount;
    final isAchieved = goal.status == 'achieved';
    final icon = categoryIcons[goal.category] ?? Icons.flag_rounded;
    final progressColor = isAchieved
        ? AppColors.success
        : progress >= 0.8
            ? AppColors.warning
            : AppColors.primary;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppWidgets.cardDecoration(),
      child: InkWell(
        onTap: () => _addOrEditGoal(goal),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: progressColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: progressColor, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(goal.name, style: AppTextStyles.bodyBold),
                        Text(
                          goal.category.replaceAll('_', ' ').toUpperCase(),
                          style: AppTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                  if (isAchieved)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 14),
                          const SizedBox(width: 4),
                          Text('Achieved', style: AppTextStyles.caption.copyWith(color: AppColors.success)),
                        ],
                      ),
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary),
                      onPressed: () => _updateProgress(goal),
                      tooltip: 'Update progress',
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$_preferredCurrency ${goal.currentAmount.toStringAsFixed(0)}',
                    style: AppTextStyles.bodyBold.copyWith(color: progressColor),
                  ),
                  Text(
                    'of $_preferredCurrency ${goal.targetAmount.toStringAsFixed(0)}',
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: AppColors.border,
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}% complete',
                    style: AppTextStyles.caption,
                  ),
                  if (!isAchieved && remaining > 0)
                    Text(
                      '$_preferredCurrency ${remaining.toStringAsFixed(0)} to go',
                      style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                    ),
                  if (goal.targetDate != null)
                    Text(
                      'Due: ${DateFormat('MMM yyyy').format(goal.targetDate!)}',
                      style: AppTextStyles.caption,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
