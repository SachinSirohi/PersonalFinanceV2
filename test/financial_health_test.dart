import 'package:flutter_test/flutter_test.dart';
import 'package:finpulse/utils/financial_health.dart';

void main() {
  group('FinancialHealth', () {
    group('calculate', () {
      test('returns excellent score for strong finances', () {
        final result = FinancialHealth.calculate(
          monthlyIncome: 100000,
          monthlyExpense: 60000, // 60% expense ratio
          totalAssets: 1000000,
          liquidAssets: 600000, // 10 months emergency fund
          totalLiabilities: 100000, // 8.3% debt ratio on annual income
          annualIncome: 1200000,
        );

        expect(result.score, greaterThanOrEqualTo(70));
        expect(result.grade, anyOf(['A', 'B']));
        expect(result.kpis, hasLength(4));
      });

      test('returns poor score for weak finances', () {
        final result = FinancialHealth.calculate(
          monthlyIncome: 50000,
          monthlyExpense: 55000, // Over 100% expense ratio
          totalAssets: 10000,
          liquidAssets: 5000, // Less than 1 month emergency
          totalLiabilities: 500000, // Over 80% debt ratio
          annualIncome: 600000,
        );

        expect(result.score, lessThan(40));
        expect(result.grade, anyOf(['D', 'F']));
      });

      test('handles zero income gracefully', () {
        final result = FinancialHealth.calculate(
          monthlyIncome: 0,
          monthlyExpense: 10000,
          totalAssets: 50000,
          liquidAssets: 30000,
          totalLiabilities: 10000,
          annualIncome: 0,
        );

        // Should not crash, savings rate should be 0
        expect(result.kpis[0].name, equals('Savings Rate'));
        expect(result.kpis[0].value, equals(0.0));
      });

      test('KPIs have correct status labels', () {
        final result = FinancialHealth.calculate(
          monthlyIncome: 100000,
          monthlyExpense: 50000, // 50% = excellent
          totalAssets: 500000,
          liquidAssets: 500000, // 10 months = excellent
          totalLiabilities: 50000, // 4% debt = excellent
          annualIncome: 1200000,
        );

        final savingsKpi = result.kpis.firstWhere((k) => k.name == 'Savings Rate');
        expect(savingsKpi.value, equals(50.0)); // 50% savings rate
        expect(savingsKpi.status, equals('excellent'));

        final expenseKpi = result.kpis.firstWhere((k) => k.name == 'Expense-to-Income');
        expect(expenseKpi.value, equals(50.0));
        expect(expenseKpi.status, equals('excellent'));

        final emergencyKpi = result.kpis.firstWhere((k) => k.name == 'Emergency Fund');
        expect(emergencyKpi.value, equals(10.0));
        expect(emergencyKpi.status, equals('excellent'));

        final debtKpi = result.kpis.firstWhere((k) => k.name == 'Debt-to-Income');
        expect(debtKpi.status, equals('excellent'));
      });
    });

    group('averageDailySpend', () {
      test('calculates correctly', () {
        expect(FinancialHealth.averageDailySpend(30000), equals(1000));
        expect(FinancialHealth.averageDailySpend(0), equals(0));
      });
    });

    group('daysOfBuffering', () {
      test('calculates days until budget exhausted', () {
        expect(FinancialHealth.daysOfBuffering(10000, 1000), equals(10));
        expect(FinancialHealth.daysOfBuffering(10000, 500), equals(20));
      });

      test('returns 999 when daily spend is zero', () {
        expect(FinancialHealth.daysOfBuffering(10000, 0), equals(999));
        expect(FinancialHealth.daysOfBuffering(10000, -100), equals(999));
      });
    });

    group('netWorthGrowthRate', () {
      test('calculates growth rate correctly', () {
        expect(FinancialHealth.netWorthGrowthRate(110, 100), equals(10.0));
        expect(FinancialHealth.netWorthGrowthRate(200, 100), equals(100.0));
        expect(FinancialHealth.netWorthGrowthRate(90, 100), equals(-10.0));
      });

      test('handles zero previous net worth', () {
        expect(FinancialHealth.netWorthGrowthRate(100, 0), equals(100));
        expect(FinancialHealth.netWorthGrowthRate(0, 0), equals(0));
      });
    });

    group('generateTips', () {
      test('generates savings tip for low savings rate', () {
        final tips = FinancialHealth.generateTips(
          savingsRate: 5,
          expenseRatio: 95,
          emergencyMonths: 1,
          debtRatio: 60,
          topSpendingCategory: 'Entertainment',
        );

        expect(tips, contains(contains('save at least 10%')));
        expect(tips, contains(contains('expenses are very close')));
        expect(tips, contains(contains('emergency fund')));
        expect(tips, contains(contains('debt')));
        expect(tips, contains(contains('Entertainment')));
      });

      test('returns congratulatory message for excellent health', () {
        final tips = FinancialHealth.generateTips(
          savingsRate: 30,
          expenseRatio: 70,
          emergencyMonths: 12,
          debtRatio: 20,
          topSpendingCategory: null,
        );

        expect(tips, contains(contains('Excellent financial health')));
      });
    });
  });
}
