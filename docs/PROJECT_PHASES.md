# Project Phases – NRI Personal Finance (BRD-Aligned)

**Principle:** Statement emails (Gmail + PDF) are the source for all transaction and account data. Real estate is manual entry only. Everything else derives from statements or user input built on top of statement data.

---

## Phase 1: Email & statement extraction ✅ DONE
- Gmail auth, sender discovery (statement + PDF), batch PDF extraction, PII masking, local DB (account, statement).
- Add account, fetch new statements, manage accounts.

## Phase 2: Gemini analysis & transactions ✅ DONE
- Gemini key onboarding, verify key, model fallback.
- Transaction extraction from statement text (schema, prompt, sanity filter).
- Analysis screen, View transactions, transaction list with source.

---

## Phase 3: Refine & use transaction data
**Goal:** Make statement-sourced transactions the foundation for expense monitoring.

- **3.1** Transaction edit (category, attribute, amount, date, description); persist in DB.
- **3.2** Account metadata: optional display name, currency (AED/INR), geography (UAE/India).
- **3.3** Spending by category: group by attribute (or category), sum, period filter; list + simple chart.
- **3.4** Spending by account: same, grouped by account/sender.
- **3.5** Income vs expense: sum credits vs debits for period; show total income, total expense, net.
- **3.6** Trend: monthly (or quarterly) totals over last 6/12 months; one chart.
- **3.7** Transaction search/filter: date range, category, account, amount, keyword.
- **3.8** Export: transactions (or summary) to CSV/file.
- **3.9** Dashboard (lite): income vs expense, top categories, links to transactions and reports.

---

## Phase 4: Budget & cashflow ✅ DONE
**Goal:** BRD FR5.3/5.4 – budget vs actual, cashflow view.

- **4.1** Budget table: period (month/quarter), category or attribute, budgeted amount.
- **4.2** Budget entry UI: set monthly (or period) budget per category.
- **4.3** Budget vs actual: compare sum of transactions vs budget; progress bar, variance.
- **4.4** Cashflow view: income vs expense by month; savings rate; optional “safe to spend” (income − fixed − goals).

---

## Phase 5: Net worth (statement + manual) ✅ DONE
**Goal:** BRD FR1 – net worth visibility.

- **5.1** From statements: extract/store opening/closing balance per statement (or account) when available in text; use as “cash/bank” for that account.
- **5.2** Manual assets: table for other assets (cash, FD, real estate value, etc.) with amount, currency, type, optional date.
- **5.3** Manual liabilities: table for loans, credit card outstanding; link to property if needed later.
- **5.4** Net worth dashboard: total assets − total liabilities; breakdown by type; optional trend (monthly snapshot).

---

## Phase 6: Real estate (manual only)
**Goal:** BRD FR2 – property portfolio, P&L, deal analyzer, exit rules.

- **6.1** Property master: add/edit property (name, address, type, geography, purchase date, price, area, etc.).
- **6.2** Property financials: income (rent) and expenses (EMI, maintenance, tax, etc.); manual entry or from statements (tag transactions to property).
- **6.3** Property P&L / cashflow: monthly or annual view per property.
- **6.4** Deal analyzer (simulator): input purchase price, down payment, rent, expenses; compute IRR, cash-on-cash, DSCR; UAE/India cost templates.
- **6.5** Exit rules: define rules (target IRR, target equity, time-based, etc.); show status and “days to exit” style projection; optional alert when triggered.

---

## Phase 7: Investments (from statements + manual)
**Goal:** BRD FR3 – equity, MF, fixed income; link to goals later.

- **7.1** Investment transactions from statements: tag/categorize existing transactions as “investment” (SIP, redemption, dividend); or new extraction path for investment statements.
- **7.2** Holdings (manual): stocks, MF, FD, PPF, NPS, etc. – name, type, quantity/units, avg cost, current value (manual update).
- **7.3** Investment transactions linked to holdings: buy/sell/dividend/SIP; update quantity or value where applicable.
- **7.4** Basic performance: XIRR per holding or portfolio; simple allocation pie (equity/debt/cash).

---

## Phase 8: Goal planning
**Goal:** BRD FR4 – goals, SIP math, progress.

- **8.1** Goal definition: name, type (education, marriage, retirement, etc.), target amount, target date, inflation rate, expected return.
- **8.2** SIP calculation: future value, required monthly SIP; show year-by-year corpus projection.
- **8.3** Goal–investment mapping: link specific holdings or SIPs to goals; track “current corpus” for goal.
- **8.4** Goal progress: on-track status, shortfall, revised SIP recommendation; goal dashboard.

---

## Phase 9: Reporting & analytics ✅ DONE
**Goal:** BRD FR7 – standard reports, charts, insights.

- **9.1** Report menu: Net worth statement, Expense report, Cashflow, Goal progress, Investment summary, Transaction register, etc.; date range, filters.
- **9.2** Charts: line (trends), bar (comparison), pie (allocation); interactive where useful.
- **9.3** Export reports: PDF and/or Excel/CSV.
- **9.4** Simple insights: e.g. “Spending up 20% vs last month”, “Goal X behind schedule”; rule-based, no ML initially.

---

## Phase 10: UI/UX refinement
**Goal:** Polish entire app for clarity, consistency, and NRI use case.

- **10.1** Design pass: typography, spacing, colors, dark/light; align with BRD (Material 3, accessibility).
- **10.2** Navigation: clear hierarchy (dashboard → modules → detail); bottom nav or drawer.
- **10.3** Onboarding: optional short tour; help/tooltips for complex screens.
- **10.4** Localization prep: currency (AED/INR) and date formatting; English as primary.
- **10.5** Refinement pass (Opus 4.5 / design review): screens, flows, and copy reviewed and refined for production quality.

---

## Implementation order (summary)

| # | Phase | Status |
|---|--------|--------|
| 1 | Email & statement extraction | ✅ Done |
| 2 | Gemini analysis & transactions | ✅ Done |
| 3 | Refine & use transaction data | ✅ Done |
| 4 | Budget & cashflow | ✅ Done |
| 5 | Net worth | ✅ Done |
| 6 | Real estate | |
| 7 | Investments | |
| 8 | Goal planning | |
| 9 | Reporting & analytics | ✅ Done |
| 10 | UI/UX refinement | Last |

**Data source reminder:** Statements (email → PDF) feed: transactions, account identity, optional balances. Real estate = manual. Everything else builds on statements + manual entry where BRD requires it.
