# Budgeting Roadmap and Rule Engine Plan

## Current State

- Implemented:
  - Monthly fixed budget per bucket (`budget` table)
  - Budget vs actual visual tracking
  - Budget alert service
- Newly connected:
  - Budget alert trigger from budget calculations
  - 80% and 100% notifications with dedup per period

## Gap to Market Parity

- Missing:
  - Rule-based budget templates
  - Income-percentage auto allocation
  - Rollover/carry-forward behavior
  - Multi-period budgeting (weekly/quarterly/annual)

## Phased Implementation

## Phase 1 (Completed/In Progress): Correctness + Alert Wiring

- Exclude transfers from budget actuals
- Trigger budget alerts from actual utilization
- Prevent repeated alerts with dedup keys

## Phase 2: Rule-Based Budgeting

- Add table: `budget_rule`
  - `rule_type` (`fixed`, `percentage`, `income_based`)
  - `bucket`
  - `value`
  - `priority`
  - `is_active`
- Add service: `budget_rule_service.dart`
  - Compute recommended budgets from current month/average income
- Add UI:
  - "Generate budget from income" quick setup
  - Preview before applying rules

## Phase 3: Rollover and Period Granularity

- Add rollover behavior per bucket:
  - carry surplus/deficit into next period
- Add period support:
  - `monthly`, `weekly`, `quarterly`, `annual`
- Add period selector and unified range computation.

## Phase 4: Tracking and Guidance

- In-app nudges:
  - remaining safe-to-spend for period
  - projected overspend warnings
- Budget adherence analytics:
  - streaks, variance trends, and missed categories

## Data Model Proposal

- `budget`:
  - include period type and optional period key
- `budget_rule`:
  - rule definitions and activation status
- `budget_rollover`:
  - per bucket per period carry amount
- `budget_alert_state`:
  - durable threshold tracking if moving beyond preferences-based dedup

## Acceptance Criteria

- User can create fixed budgets and optional rules.
- Rule-generated budgets are transparent and editable.
- Alerts fire once at threshold crossing and remain stable across reloads.
- Transfers never inflate budget spend.
- Budget tracking remains consistent with dashboard and reports.
