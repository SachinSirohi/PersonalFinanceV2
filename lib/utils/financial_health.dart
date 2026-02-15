/// Financial health score calculator and KPIs.
class FinancialHealth {
  /// Calculate overall financial health score (0-100).
  /// Based on: savings rate, expense ratio, emergency fund, debt ratio.
  static ({int score, String grade, String description, List<({String name, double value, String status})> kpis}) calculate({
    required double monthlyIncome,
    required double monthlyExpense,
    required double totalAssets,
    required double liquidAssets, // Cash, savings, FDs
    required double totalLiabilities,
    required double annualIncome,
  }) {
    final kpis = <({String name, double value, String status})>[];
    double totalScore = 0;

    // 1. Savings Rate (Income - Expense) / Income
    // Target: 20%+ is excellent, <10% is concerning
    final savingsRate = monthlyIncome > 0 ? ((monthlyIncome - monthlyExpense) / monthlyIncome * 100) : 0.0;
    final savingsScore = _scoreFromRange(savingsRate, 0, 30, 0, 25);
    kpis.add((
      name: 'Savings Rate',
      value: savingsRate,
      status: savingsRate >= 20 ? 'excellent' : savingsRate >= 10 ? 'good' : savingsRate >= 0 ? 'fair' : 'poor',
    ));
    totalScore += savingsScore;

    // 2. Expense-to-Income Ratio
    // Target: <70% is excellent, >100% is concerning
    final expenseRatio = monthlyIncome > 0 ? (monthlyExpense / monthlyIncome * 100) : 100.0;
    final expenseScore = _scoreFromRange(100 - expenseRatio, 0, 30, 0, 25);
    kpis.add((
      name: 'Expense-to-Income',
      value: expenseRatio,
      status: expenseRatio <= 70 ? 'excellent' : expenseRatio <= 85 ? 'good' : expenseRatio <= 100 ? 'fair' : 'poor',
    ));
    totalScore += expenseScore;

    // 3. Emergency Fund (Liquid Assets / Monthly Expenses)
    // Target: 6+ months is excellent, <3 is concerning
    final emergencyMonths = monthlyExpense > 0 ? (liquidAssets / monthlyExpense) : 0.0;
    final emergencyScore = _scoreFromRange(emergencyMonths, 0, 12, 0, 25);
    kpis.add((
      name: 'Emergency Fund',
      value: emergencyMonths,
      status: emergencyMonths >= 6 ? 'excellent' : emergencyMonths >= 3 ? 'good' : emergencyMonths >= 1 ? 'fair' : 'poor',
    ));
    totalScore += emergencyScore;

    // 4. Debt-to-Income Ratio (Total Debt / Annual Income)
    // Target: <30% is excellent, >50% is concerning
    final debtRatio = annualIncome > 0 ? (totalLiabilities / annualIncome * 100) : 0.0;
    final debtScore = _scoreFromRange(100 - debtRatio, 0, 100, 0, 25);
    kpis.add((
      name: 'Debt-to-Income',
      value: debtRatio,
      status: debtRatio <= 30 ? 'excellent' : debtRatio <= 50 ? 'good' : debtRatio <= 80 ? 'fair' : 'poor',
    ));
    totalScore += debtScore;

    // Final score (0-100)
    final score = (totalScore).round().clamp(0, 100);
    
    // Grade
    final grade = score >= 80 ? 'A' : score >= 60 ? 'B' : score >= 40 ? 'C' : score >= 20 ? 'D' : 'F';
    
    // Description
    final description = score >= 80
        ? 'Excellent financial health! Keep up the great work.'
        : score >= 60
            ? 'Good financial health. There\'s room for improvement.'
            : score >= 40
                ? 'Fair financial health. Consider reviewing your spending.'
                : score >= 20
                    ? 'Your finances need attention. Create a plan to improve.'
                    : 'Critical: Take immediate action to stabilize your finances.';

    return (score: score, grade: grade, description: description, kpis: kpis);
  }

  static double _scoreFromRange(double value, double minVal, double maxVal, double minScore, double maxScore) {
    if (value <= minVal) return minScore;
    if (value >= maxVal) return maxScore;
    return minScore + (value - minVal) / (maxVal - minVal) * (maxScore - minScore);
  }

  /// Calculate average daily spend.
  static double averageDailySpend(double monthlyExpense) {
    return monthlyExpense / 30;
  }

  /// Calculate days until budget exhausted at current rate.
  static int daysOfBuffering(double remainingBudget, double dailySpendRate) {
    if (dailySpendRate <= 0) return 999;
    return (remainingBudget / dailySpendRate).floor();
  }

  /// Calculate net worth growth rate (month over month).
  static double netWorthGrowthRate(double currentNetWorth, double previousNetWorth) {
    if (previousNetWorth == 0) return currentNetWorth > 0 ? 100 : 0;
    return ((currentNetWorth - previousNetWorth) / previousNetWorth.abs()) * 100;
  }

  /// Generate personalized financial tips based on KPIs.
  static List<String> generateTips({
    required double savingsRate,
    required double expenseRatio,
    required double emergencyMonths,
    required double debtRatio,
    required String? topSpendingCategory,
  }) {
    final tips = <String>[];

    if (savingsRate < 10) {
      tips.add('💡 Try to save at least 10% of your income. Start small and increase gradually.');
    } else if (savingsRate < 20) {
      tips.add('📈 Great start! Aim to save 20% for long-term financial security.');
    }

    if (expenseRatio > 90) {
      tips.add('⚠️ Your expenses are very close to your income. Review non-essential spending.');
    } else if (expenseRatio > 80) {
      tips.add('💰 Consider reducing expenses to build a bigger financial cushion.');
    }

    if (emergencyMonths < 3) {
      tips.add('🏦 Build your emergency fund to cover at least 3 months of expenses.');
    } else if (emergencyMonths < 6) {
      tips.add('✨ Good emergency fund! Aim for 6 months for optimal security.');
    }

    if (debtRatio > 50) {
      tips.add('📉 High debt levels. Consider a debt payoff strategy.');
    } else if (debtRatio > 30) {
      tips.add('💳 Watch your debt-to-income ratio. Try to keep it below 30%.');
    }

    if (topSpendingCategory != null) {
      tips.add('🔍 Review your "$topSpendingCategory" spending - it\'s your top category.');
    }

    if (tips.isEmpty) {
      tips.add('🎉 Excellent financial health! Consider investing for long-term growth.');
    }

    return tips;
  }
}
