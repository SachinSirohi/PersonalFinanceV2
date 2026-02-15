# Calculation Audit and Validation Report

## Scope

- Verified end-to-end formulas for:
  - Net worth
  - Income/expense and savings rate
  - Month-over-month deltas
  - Budget vs actual
  - Cashflow and trend aggregation
- Focused on consistency and transfer exclusion behavior across screens.

## Canonical Formulas

- Net worth = sum(account balances + manual assets) - sum(manual liabilities)
- Income = sum(non-transfer credits)
- Expense = sum(non-transfer debits)
- Savings = income - expense
- Savings rate = income > 0 ? savings / income : 0
- Budget variance = budget - actual

## Code Paths Audited

- `lib/screens/dashboard_screen.dart`
- `lib/screens/net_worth_screen.dart`
- `lib/screens/budget_screen.dart`
- `lib/screens/cashflow_screen.dart`
- `lib/screens/charts_screen.dart`
- `lib/screens/trend_screen.dart`
- `lib/screens/reports_screen.dart`
- `lib/services/statements_database.dart`
- `lib/utils/transaction_filters.dart`

## Defects Found and Status

### 1) Transfer leakage into aggregates (High)

- Issue: some screens counted transfer-like rows as expenses/income.
- Impact: inflated expense/cashflow metrics and budget utilization.
- Fix implemented:
  - Applied `TransactionFilters.excludeTransfers(...)` in:
    - `budget_screen.dart`
    - `cashflow_screen.dart`
    - `charts_screen.dart`
    - `trend_screen.dart`
    - `reports_screen.dart`
  - Updated recurring pattern SQL in `statements_database.dart` to exclude transfer semantics.

### 2) Category semantic mismatch (High)

- Issue: spending visuals sometimes grouped by transaction mode (`UPI/POS`) rather than spending purpose (`Groceries/Rent`).
- Impact: confusing analytics and weak budgeting guidance.
- Fix implemented:
  - Aligned spending aggregates to use `attribute` for spending buckets in:
    - `dashboard_screen.dart`
    - `spending_screen.dart`
    - `insights_screen.dart`
    - `charts_screen.dart`
    - `reports_screen.dart`

### 3) Missing spending class storage (Medium)

- Issue: no persisted `Need/Want/Luxury` class in transaction table.
- Fix implemented:
  - Added `spending_class` column via DB migration (v7).
  - Added model fields in `TransactionRecord` and `TransactionRow`.

## Validation Matrix

### Scenario A: transfer-heavy month

- Input:
  - Credit salary: 100000
  - Debit groceries: 15000
  - Transfer to savings: 20000
- Expected:
  - Income 100000
  - Expense 15000
  - Transfer excluded from expense

### Scenario B: budget threshold

- Input:
  - Budget Groceries 20000
  - Spend 17000
- Expected:
  - Utilization 85%
  - Budget warning alert at 80% once per period

### Scenario C: mode vs spending purpose

- Input narrative:
  - `POS AMAZON IN`
- Expected:
  - Category (mode): `POS`
  - Attribute (spending bucket): `Shopping`

## Remaining Risks

- Historic records inserted before migration may keep `spending_class='Unknown'` until re-analysis or manual edits.
- Screens that allow free-text edits can still introduce off-schema values unless validation is enforced in UI forms.
- Mixed-currency totals still depend on successful rate fetch for accurate cross-currency conversion.

## Recommended Tests

- Unit tests:
  - `TransactionFilters.isTransfer/excludeTransfers`
  - recurring pattern query transfer exclusion behavior
  - amount parsing normalization and category mapping
- Integration tests:
  - Budget alert threshold behavior (80/100) and dedup
  - Dashboard vs report consistency for same date range
