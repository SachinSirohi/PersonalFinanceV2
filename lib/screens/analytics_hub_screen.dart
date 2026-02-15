import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import 'budget_screen.dart';
import 'cashflow_screen.dart';
import 'charts_screen.dart';
import 'goals_screen.dart';
import 'income_expense_screen.dart';
import 'insights_screen.dart';
import 'net_worth_screen.dart';
import 'reports_screen.dart';
import 'spending_screen.dart';
import 'subscriptions_screen.dart';
import 'trend_screen.dart';
import 'view_transactions_screen.dart';

/// Analytics tab: grid of cards linking to reports, charts, budget, etc.
class AnalyticsHubScreen extends StatelessWidget {
  const AnalyticsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Analytics', style: AppTextStyles.heading1),
                      const SizedBox(height: 4),
                      Text(
                        'Reports, charts, and insights',
                        style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.1,
                  children: [
                    _HubCard(
                      icon: Icons.bar_chart_rounded,
                      title: 'Charts',
                      subtitle: 'Line, bar, pie',
                      color: AppColors.primary,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChartsScreen())),
                    ),
                    _HubCard(
                      icon: Icons.lightbulb_outline_rounded,
                      title: 'Insights',
                      subtitle: 'Rule-based tips',
                      color: AppColors.warning,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())),
                    ),
                    _HubCard(
                      icon: Icons.summarize_rounded,
                      title: 'Reports',
                      subtitle: 'Export CSV',
                      color: AppColors.info,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
                    ),
                    _HubCard(
                      icon: Icons.savings_outlined,
                      title: 'Budget vs Actual',
                      subtitle: 'Spending vs budget',
                      color: AppColors.accent,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetScreen())),
                    ),
                    _HubCard(
                      icon: Icons.account_balance_rounded,
                      title: 'Cashflow',
                      subtitle: 'Monthly income/expense',
                      color: AppColors.success,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CashflowScreen())),
                    ),
                    _HubCard(
                      icon: Icons.pie_chart_outline_rounded,
                      title: 'Spending',
                      subtitle: 'By category/account',
                      color: AppColors.primary,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SpendingScreen())),
                    ),
                    _HubCard(
                      icon: Icons.compare_arrows_rounded,
                      title: 'Income vs Expense',
                      subtitle: 'Compare totals',
                      color: AppColors.success,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const IncomeExpenseScreen())),
                    ),
                    _HubCard(
                      icon: Icons.show_chart_rounded,
                      title: 'Trend',
                      subtitle: 'Over time',
                      color: AppColors.warning,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TrendScreen())),
                    ),
                    _HubCard(
                      icon: Icons.account_balance_wallet_rounded,
                      title: 'Net Worth',
                      subtitle: 'Assets & liabilities',
                      color: AppColors.accent,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NetWorthScreen())),
                    ),
                    _HubCard(
                      icon: Icons.receipt_long_rounded,
                      title: 'Transactions',
                      subtitle: 'View & filter',
                      color: AppColors.info,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ViewTransactionsScreen())),
                    ),
                    _HubCard(
                      icon: Icons.flag_rounded,
                      title: 'Goals',
                      subtitle: 'Financial targets',
                      color: AppColors.success,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GoalsScreen())),
                    ),
                    _HubCard(
                      icon: Icons.repeat_rounded,
                      title: 'Subscriptions',
                      subtitle: 'Recurring expenses',
                      color: AppColors.error,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionsScreen())),
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
              SliverToBoxAdapter(child: AppWidgets.brandingFooter()),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _HubCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),
              Text(title, style: AppTextStyles.bodyBold, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(subtitle, style: AppTextStyles.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}
