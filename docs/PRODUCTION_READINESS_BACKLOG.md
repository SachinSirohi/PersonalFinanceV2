# Production Readiness Backlog and Testing Strategy

## Prioritized Backlog

## P0 (Must Fix Before Release)

1. Calculation consistency and transfer filtering
   - Ensure all financial aggregates exclude internal transfers.
2. Taxonomy consistency
   - Enforce mode vs attribute semantics across views and filters.
3. Launcher icon correctness
   - Verify icon generation and adaptive icon behavior on Android.
4. Alert reliability
   - Budget threshold notifications with dedup and permission handling.

## P1 (High Value, Next)

1. Rule-based budget generation
2. Rollover support
3. Accessibility hardening
   - semantic labels, dynamic text, contrast checks
4. Unified error-state system

## P2 (Scale and Quality)

1. Data pagination in transaction-heavy screens
2. Expand export and reconciliation tooling
3. Observability and telemetry for categorization corrections
4. Performance profiling for large datasets

## Testing Strategy

## 1) Unit Tests

- `transaction_filters_test.dart`
  - transfer detection and exclusion
- `financial_health_test.dart`
  - score ranges and KPI thresholds
- `analysis_normalization_test.dart`
  - category/attribute/spending_class normalization
- `currency_service_test.dart`
  - conversion behavior when rates are missing

## 2) Database Tests

- migration v7 applies cleanly
- `spending_class` default value behavior on legacy rows
- recurring pattern detection excludes transfers

## 3) Widget/Integration Tests

- Dashboard totals align with same-period report exports
- Budget screen triggers alert at 80% and 100% once
- Search attribute filter works with canonical buckets
- Add/Edit transaction preserves schema consistency

## 4) Manual QA Matrix

- Cross-month boundary validation (end/start of month)
- Mixed-currency account and transaction checks
- App icon on Android launcher (adaptive and non-adaptive)
- Notification behavior with permissions denied/granted

## Release Gates

- No analyzer errors in modified modules.
- No critical calculation mismatches across dashboard/reports/budget.
- Icon and branding assets verified on target devices.
- Core financial flows pass smoke tests:
  - add account -> analyze -> view/edit -> budget -> export
