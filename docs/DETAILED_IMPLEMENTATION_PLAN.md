# Detailed Implementation Plan – FinPulse Improvements

**Purpose:** A single, actionable plan to improve the app based on the calculation audit, industry benchmark scorecard, production backlog, budgeting roadmap, and categorization redesign. Use this doc to prioritize work and track progress.

**Source documents:**
- [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md) – What’s done and what’s not
- [CALCULATION_AUDIT_AND_VALIDATION.md](CALCULATION_AUDIT_AND_VALIDATION.md) – Formulas, risks, recommended tests
- [INDUSTRY_BENCHMARK_SCORECARD.md](INDUSTRY_BENCHMARK_SCORECARD.md) – Six-pillar scoring, UI/UX rubric, feature parity gaps
- [PRODUCTION_READINESS_BACKLOG.md](PRODUCTION_READINESS_BACKLOG.md) – P0/P1/P2 backlog, testing strategy, release gates
- [BUDGETING_ROADMAP_AND_RULE_ENGINE.md](BUDGETING_ROADMAP_AND_RULE_ENGINE.md) – Budget phases, data model, acceptance criteria
- [GEMINI_CATEGORIZATION_REDESIGN.md](GEMINI_CATEGORIZATION_REDESIGN.md) – Taxonomy, remaining enhancements

---

## 1. Current State Summary

### Already implemented (do not redo)
- **Calculation correctness:** Transfer exclusion and attribute-based spending across dashboard, budget, cashflow, charts, trend, reports; recurring detection excludes transfers.
- **Categorization:** Need/Want/Luxury schema, `spending_class` in DB (v7), analysis prompt/parser normalization, Add/Edit/View/Search aligned on attribute.
- **Budgeting:** Alerts at 80%/100% with dedup; NotificationService init in main; `budget_rule` table (v8); “Suggest from income” with default percentages and optional stored rules.
- **App icon:** Android launcher assets from logo; adaptive icon uses drawable foreground.
- **Pagination:** View Transactions loads 50 per page with “Load more” and count.
- **Unit tests:** `test/transaction_filters_test.dart` for TransactionFilters.

### Explicitly not done (in scope of this plan)
- Rollover (surplus/deficit carry-forward).
- Budget period granularity (weekly/quarterly/annual).
- Custom budget-rule UI (edit percentage per bucket); rules exist in DB, suggest-from-income uses them.
- Theme token cleanup (replace hardcoded colors with AppColors/AppTextStyles).
- Accessibility pass (semantic labels, dynamic text, contrast).
- Unified error/empty/skeleton states.
- Explainable AI (“why classified”) and confidence scores.
- Categorization correction feedback loop.
- iOS launcher assets.
- Full filtered export in View Transactions (export currently limited to loaded rows).
- Additional unit/integration/widget tests and manual QA matrix.
- Observability/telemetry and performance profiling.

---

## 2. Phase Overview

| Phase | Theme | Priority | Goal |
|-------|--------|----------|------|
| **1** | Release readiness | P0 | Verify no blockers; fix any regressions; pass release gates |
| **2** | Quality & trust | P1 | Theme consistency, accessibility, error states, test coverage |
| **3** | Budgeting depth | P1 | Rollover, custom rules UI, optional period granularity |
| **4** | Categorization & UX | P1/P2 | Explainable AI, guided setup, correction loop |
| **5** | Scale & operations | P2 | Export, iOS icon, telemetry, performance |

---

## 3. Phase 1 – Release Readiness (P0)

**Objective:** Ensure the app is safe to release: no analyzer errors, consistent numbers, working icon and alerts.

### 1.1 Static analysis and build
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 1.1.1 | Run `flutter analyze lib` | Zero errors and zero warnings in modified modules | Fix any reported issues |
| 1.1.2 | Run `flutter test test/transaction_filters_test.dart` | All tests pass | Add fixes if any test fails |

### 1.2 Calculation consistency verification
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 1.2.1 | Spot-check same-period totals | For a given month, Dashboard income/expense, Cashflow, Budget actuals, and Reports use same logic (transfers excluded, attribute-based spending) | Manual or small integration test |
| 1.2.2 | Document validation scenarios | Scenario A (transfer-heavy), B (budget threshold), C (mode vs attribute) from audit doc are either automated or in QA checklist | See CALCULATION_AUDIT_AND_VALIDATION.md |

### 1.3 Icon and alerts
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 1.3.1 | Verify launcher icon on Android | Clean install shows FinPulse logo; adaptive icon uses correct foreground | Manual on device/emulator |
| 1.3.2 | Verify budget alerts | Set budget, exceed 80% then 100%; exactly one notification per threshold per bucket per period; no repeat on reload | With notifications enabled in Settings |

### 1.4 Release gate checklist (from backlog)
- [ ] No analyzer errors in modified modules  
- [ ] No critical calculation mismatches (dashboard vs reports vs budget)  
- [ ] Icon and branding verified on target devices  
- [ ] Core flow smoke test: add account → analyze → view/edit → budget → export  

**Phase 1 output:** Green release gate and updated IMPLEMENTATION_STATUS “Quick checklist before release” if needed.

---

## 4. Phase 2 – Quality & Trust (P1)

**Objective:** Improve UI/UX score (benchmark), trust signals, and accessibility baseline.

### 2.1 Theme and design system
| # | Task | Acceptance criteria | Files / area |
|---|------|---------------------|--------------|
| 2.1.1 | Audit hardcoded colors | List screens/widgets using raw `Color(0x...)` or `Colors.` instead of `AppColors` | `lib/theme/app_theme.dart`, all screens |
| 2.1.2 | Replace with theme tokens | Use `AppColors` and `AppTextStyles` for primary flows: dashboard, budget, cashflow, reports, charts, view/edit transaction | Same |
| 2.1.3 | Semantic color usage | Income/positive = one token, expense/negative = one token, warning/alert = one token; document in app_theme or rubric | INDUSTRY_BENCHMARK_SCORECARD.md |

### 2.2 Error, empty, and loading states
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 2.2.1 | Define standard patterns | Loading: skeleton or spinner; Empty: illustration + message + primary action; Error: message + retry action | Single doc or shared widget |
| 2.2.2 | Apply to key screens | Dashboard, accounts list, analysis result, budget list, view transactions, reports | Reuse where possible |
| 2.2.3 | Recovery paths | Every error state offers retry or “go to X”; empty states offer “Add first transaction” / “Run analysis” etc. | Action-forward (backlog) |

### 2.3 Accessibility
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 2.3.1 | Semantic labels | All interactive elements and key KPIs have `Semantics` or `semanticLabel` where missing | Focus: dashboard, budget, forms |
| 2.3.2 | Dynamic text / scaling | Test with system font size large; no critical overflow or clipping | Manual |
| 2.3.3 | Contrast audit | Primary flows meet WCAG AA for text and controls; document exceptions if any | Benchmark: “No critical contrast violations” |

### 2.4 Test coverage (from backlog)
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 2.4.1 | Unit: `financial_health_test.dart` | Score ranges and KPI thresholds behave as specified | If financial_health logic exists |
| 2.4.2 | Unit: `analysis_normalization_test.dart` | Category/attribute/spending_class normalization and fallbacks | analysis_screen or extraction |
| 2.4.3 | Unit: `currency_service_test.dart` | Conversion when rates missing; default behavior | currency_service.dart |
| 2.4.4 | DB / migration test | v7 and v8 apply cleanly; spending_class default; budget_rule table present | Optional integration test |
| 2.4.5 | Widget/integration (optional) | Dashboard totals vs same-period report; budget alert once at 80% and 100%; search attribute filter | As time allows |

**Phase 2 output:** Theme token usage in primary flows; standardized loading/empty/error states; accessibility and test items ticked; benchmark “Acceptance Gates for Production UI/UX” progress.

---

## 5. Phase 3 – Budgeting Depth (P1)

**Objective:** Move toward benchmark “budgeting depth” parity: rollover, editable rules, optional multi-period.

### 3.1 Custom budget rules UI
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 3.1.1 | “Edit rules” entry point | From Budget screen, open a list of budget rules (bucket, rule_type, value) | Uses existing getAllBudgetRules / upsertBudgetRule |
| 3.1.2 | Add/edit/delete rule | User can set percentage (or fixed) per bucket; save persists to budget_rule; “Suggest from income” uses these | DB already supports |
| 3.1.3 | Preview before apply | When applying “Suggest from income”, show which rule (custom vs default) was used per bucket (optional) | Improves transparency |

### 3.2 Rollover (carry-forward)
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 3.2.1 | Data model | Add `budget_rollover` table: bucket, period_key (e.g. 2025-01), carry_amount (surplus/deficit), currency | BUDGETING_ROADMAP |
| 3.2.2 | Compute rollover | At period end (or on demand), compute surplus/deficit per bucket; store in budget_rollover | |
| 3.2.3 | Apply to next period | When showing “available” or “budget” for a bucket, add previous period’s carry_amount (with user toggle or setting) | Optional: “Include rollover” switch |
| 3.2.4 | UI indication | Budget screen shows “Carried from last month: +X / -X” per bucket when rollover exists | |

### 3.3 Period granularity (optional, P2)
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 3.3.1 | Period type on budget | Add period_type: monthly (default), weekly, quarterly, annual; period_key format depends on type | Roadmap |
| 3.3.2 | Period selector in UI | User can switch Budget screen to weekly/quarterly/annual; date range and actuals recompute | Larger scope |
| 3.3.3 | Rollover by period type | Rollover logic respects period_type | After 3.2 |

**Phase 3 output:** Users can edit budget rules and see rollover (surplus/deficit) with optional next-period application; roadmap “Acceptance Criteria” for rules and rollover met.

---

## 6. Phase 4 – Categorization & UX (P1/P2)

**Objective:** Explainable AI, guided setup, and correction loop (benchmark + GEMINI_CATEGORIZATION_REDESIGN).

### 4.1 Explainable AI and confidence
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 4.1.1 | Confidence score (optional) | If Gemini API returns confidence or we derive one, store in DB (e.g. categorization_confidence REAL); show in View/Edit transaction | GEMINI_CATEGORIZATION_REDESIGN “Remaining” |
| 4.1.2 | “Why classified” field | Store or generate short reason (e.g. “Merchant: AMAZON → Shopping”); show in transaction detail or analysis review | Benchmark: “transparent why classified” |
| 4.1.3 | Labels in UI | All transaction surfaces use clear labels: “Mode”, “Spending bucket”, “Need/Want/Luxury” (already partially done) | Benchmark #2 |

### 4.2 Guided budget setup
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 4.2.1 | First-time or “Setup budget” flow | Wizard: (1) Confirm income source / current month income, (2) Show default or rule-based suggested buckets, (3) Edit optional, (4) Apply | Benchmark #4 “guided budget setup wizard” |
| 4.2.2 | Link to “Suggest from income” | Wizard can call same logic as Budget screen “Suggest from income” and then land on Budget screen | Reuse existing |

### 4.3 Categorization correction loop
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 4.3.1 | Correction feedback storage | When user edits attribute/spending_class, optionally store “corrected_from → corrected_to” for future model tuning | GEMINI_CATEGORIZATION_REDESIGN |
| 4.3.2 | Reconciliation UX | Quick way to filter “likely miscategorized” (e.g. low confidence or same merchant → multiple attributes) and fix in batch | Backlog “reconciliation tooling” |

**Phase 4 output:** Users see why a transaction was classified (and optionally confidence); guided budget wizard exists; correction data can be captured for future improvements.

---

## 7. Phase 5 – Scale & Operations (P2)

**Objective:** Larger datasets, export, iOS, observability.

### 5.1 Export and data
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 5.1.1 | Export full filtered set | View Transactions: option to “Export all X transactions” (all pages) or keep “Export current page” | IMPLEMENTATION_STATUS |
| 5.1.2 | Export format | CSV columns aligned with schema (attribute, spending_class, category, etc.); same as current export if already so | |

### 5.2 Platform and assets
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 5.2.1 | iOS launcher | Set `ios: true` in flutter_launcher_icons.yaml; run generator; verify AppIcon set | IMPLEMENTATION_STATUS |

### 5.3 Observability and performance (optional)
| # | Task | Acceptance criteria | Notes |
|---|------|---------------------|--------|
| 5.3.1 | Telemetry for categorization | Events for: analysis run, user correction (attribute/class), so we can measure accuracy over time | Backlog “observability for categorization” |
| 5.3.2 | Performance profiling | Profile with 10k+ transactions: list scroll, dashboard load, report generation | Backlog |

**Phase 5 output:** Full export option; iOS icon if shipping on iOS; optional telemetry and performance baseline.

---

## 8. Testing Strategy (Summary)

| Type | Scope | Reference |
|------|--------|-----------|
| Unit | TransactionFilters, financial health, analysis normalization, currency service | PRODUCTION_READINESS_BACKLOG.md, CALCULATION_AUDIT |
| DB | Migrations v7/v8, spending_class default, recurring exclusion of transfers | Backlog, audit |
| Widget/Integration | Dashboard vs reports consistency, budget alerts, search attribute filter | Backlog |
| Manual QA | Cross-month boundaries, mixed currency, icon, notifications | Backlog, IMPLEMENTATION_STATUS |

---

## 9. Release Gates (Recurring)

Before any release:

1. **Analyzer:** `flutter analyze lib` – no errors (and preferably no warnings in changed code).  
2. **Calculations:** No critical mismatch between dashboard, reports, and budget for same period.  
3. **Assets:** Launcher icon and branding verified on target platforms.  
4. **Smoke test:** Add account → analyze → view/edit → budget → export (and, if implemented, suggest from income and alerts).  
5. **Benchmark gates (as implemented):** No critical contrast violations; consistent semantic colors; standardized loading/empty/error in primary flows.

---

## 10. Suggested Order of Execution

1. **Phase 1** (mandatory before release): 1.1 → 1.2 → 1.3 → 1.4 checklist.  
2. **Phase 2** (high value): 2.1.1–2.1.3 (theme), 2.2.1–2.2.3 (states), 2.3.1–2.3.3 (a11y), then 2.4.x tests as capacity allows.  
3. **Phase 3**: 3.1 (custom rules UI) first, then 3.2 (rollover); 3.3 only if multi-period is a product priority.  
4. **Phase 4**: 4.1.2 (“why classified”) and 4.2.1 (wizard) for quick wins; 4.1.1 and 4.3 when backend/API supports it.  
5. **Phase 5**: 5.1.1 and 5.2.1 when needed; 5.3 optional.

---

## 11. Document Maintenance

- **When completing a task:** Update [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md) and tick the corresponding item in this plan (e.g. add “[x]” in Phase 1.4).  
- **When changing scope:** Adjust this plan and the source docs (backlog, roadmap) so they stay in sync.  
- **After Phase 1:** Update “Quick checklist before release” in IMPLEMENTATION_STATUS if new steps are added.

---

*This plan is the single reference for “what to do next” based on audit and benchmark; use it alongside IMPLEMENTATION_STATUS for current state.*
