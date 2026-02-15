# Phase 3 Analysis: Refining & Using the Data

**Purpose:** Map the BRD to current capabilities, define what we have vs what we can build, and plan Phase 3 (refining and using data) without changing the existing tech stack.

**Reference:** BRD – NRI Personal Finance Management Application (PFM-NRI-2026).  
**Current stack:** Flutter app, Gmail/IMAP, PDF extraction, PII masking, SQLite (accounts, statements, finance_transaction), Gemini for transaction extraction.

---

## 1. What We Have Today

### 1.1 Data pipeline (Phase 1 + 2)

| Layer | What exists | Where it lives |
|-------|-------------|----------------|
| **Ingestion** | Gmail → statement emails (subject "statement", PDF attachment), last 2 years | `GmailService`, sender discovery |
| **Extraction** | PDF text extraction (Syncfusion), per-sender PDF password | `BatchProcessScreen`, `SyncNewStatementsScreen` |
| **PII** | Masking for names, address, phone, email, account numbers, PAN, Aadhaar | `PiiHashUtil`, applied before DB store and display |
| **Storage** | Accounts (sender_email, pdf_password), Statements (extracted_text, statement_date, etc.), Finance_transaction (date, type, amount, currency, attribute, category, description, counterparty) | `StatementsDatabase` (SQLite) |
| **Enrichment** | Gemini-based transaction extraction from statement text; schema-driven (type, attribute, category); sanity filter (e.g. skip amount > 50 lakh) | `transaction_extraction.dart`, `transaction_extraction_schema.dart`, `AnalysisScreen` |
| **Discovery** | Senders by email, add account, fetch new statements, manage accounts | `SendersListScreen`, `AddAccountScreen`, `SyncNewStatementsScreen`, `ManageAccountsScreen` |

### 1.2 Current data model (relevant to “using the data”)

- **Account:** bank/sender identity (email, name, password); no explicit “account type” or “currency” or “geography” yet.
- **Statement:** one PDF’s extracted text per email; link to account.
- **Transaction:** one row per extracted transaction; links to `statement_id` and `account_id`; has date, type, amount, currency, attribute, category, description, counterparty.

We do **not** yet have: net worth, liabilities, properties, investments (equity/MF/fixed income), goals, budgets, or multi-currency reporting. Our data is **transaction-centric** and **statement-sourced**.

### 1.3 UI today

- Onboarding: Welcome → Gemini key → Mail setup.
- Senders list → select senders → batch PDF password + extraction.
- Manage accounts: list accounts, add account, fetch new, analysis, view transactions.
- View transactions: list from DB with source statement, high-value hint, copy summary; optional logcat dump in debug.

---

## 2. BRD vs current system – high-level mapping

| BRD area | Our coverage | Gap / note |
|----------|--------------|------------|
| **FR1 Net worth** | None | We have no assets/liabilities; only transactions from statements. Net worth needs manual asset/liability entry or another source. |
| **FR2 Real estate** | None | No property or deal/exit module. Fully new domain. |
| **FR3 Investments (equity, MF, fixed income)** | None | No holdings, NAV, XIRR. We could later tag transactions as “investment” (attribute/category) and use that in analytics. |
| **FR4 Goal planning** | None | No goals, SIP math, or goal–investment mapping. New domain. |
| **FR5 Expense monitoring & budgeting** | **Partial** | We have **transaction data** (from statements) and **categories/attributes**. Missing: budget definition, budget vs actual, cashflow view, “safe to spend,” annual budget. |
| **FR6 Annual planning** | None | No yearly budget or year-end review. Depends on FR5. |
| **FR7 Reporting & analytics** | **Partial** | We have raw transaction list and “view by source.” No standard reports, charts, or insights. |
| **FR5.1 Expense data import** | **Done (statement path)** | We import via Gmail PDF, not generic PDF/Excel. BRD also wants Excel and multiple banks; we have “statement” PDFs. |
| **FR5.2 Transaction management & categorization** | **Partial** | We have attribute + category from Gemini; no subcategory, tags, split, edit, or “learning” rules yet. |
| **FR5.3 Budget planning** | None | No budget config or monitoring. |
| **FR5.4 Cashflow** | None | No income vs expense summary, savings rate, or forecast. |

So: we are strongest where the BRD talks about **expense-related transaction data** and **categorization**. We are weak or absent on net worth, real estate, investments, goals, budgets, and formal reporting.

---

## 3. What we can build in Phase 3 (without changing tech)

Phase 3 is “refining and using the data.” So we focus on **better use of what we already have**: accounts, statements, and **finance_transaction** rows.

### 3.1 Refining the data (improve what we store)

- **Transaction editing:** Allow user to correct date, amount, category, attribute, description (and optionally counterparty). Persist in `finance_transaction`. Improves quality for all downstream use.
- **Category/attribute alignment with BRD:** Extend `transaction_extraction_schema.dart` (and prompt) so attributes/categories align with BRD’s expense categories (e.g. Housing, Transportation, Food, Healthcare, etc.) where it makes sense for “statement narrative” only. No need to implement full BRD category hierarchy at once; we can keep a flat list that maps conceptually.
- **Account-level metadata (lightweight):** Add optional fields to account (e.g. display name, currency AED/INR, geography UAE/India) for future reporting. Schema change only; no new data source.
- **Re-run analysis with improved prompt/schema:** Keep existing flow; improvements in prompt/schema automatically improve new extractions. Option to “Re-run analysis for this statement” for spot-correction.

This keeps our tech (Flutter, SQLite, Gemini, same screens) and only refines data model and UX around transactions and accounts.

### 3.2 Using the data – reports and views (no new data sources)

All of these work with **existing** `finance_transaction` (+ account/statement) only:

- **Spending by category/attribute:** Group transactions by attribute (or category), sum amount, show as list or pie/bar. Period filter (month, quarter, custom range). This is the first “report” and matches BRD’s “category-wise expense” idea.
- **Spending by account/sender:** Same as above but grouped by account (e.g. by bank/sender). Helps NRI see UAE vs India if they tag accounts by geography later.
- **Income vs expense (statement view):** Sum credits vs debits in selected period; simple “total income” and “total expense” and net. No need for separate “income account” yet; we use transaction type.
- **Time trend:** Monthly (or quarterly) totals (by category or overall) over last 6/12 months. One chart (e.g. bar or line) is enough for v1.
- **Transaction search/filter:** By date range, category, attribute, amount range, account, keyword in description. Reuse existing list UI with filters.
- **Export:** Export filtered transaction list (or summary) to CSV/text for “record-keeping” and “share with advisor” (BRD). We already have “copy summary”; adding “Export to file” (e.g. to app documents dir) is a small step.

No new entities (no properties, no goals, no budgets). We only add **screens and queries** on top of `finance_transaction`.

### 3.3 UX and business process (aligned with BRD intent)

- **Dashboard (lite):** One screen after “View transactions” that shows: (1) total income vs expense for current month (or selected period), (2) top categories by spend, (3) link to “View all transactions” and “Spending by category.” No net worth, no goals—just “what did my statements say.”
- **Flow:** Login → Senders / Manage accounts → (optional) Analysis → **Dashboard** or **View transactions** → **Spending by category** / **By account** / **Trend** / **Export.** Matches BRD’s “expense monitoring” flow without implementing full budgeting yet.
- **NRI-friendly without new data:** If we add account-level “currency” and “geography” (UAE/India), we can label reports as “UAE” vs “India” and show amounts in AED vs INR (with manual rate or future FX API). No change to extraction or Gemini.

---

## 4. What would be “great to have” (prioritized)

### 4.1 Quick wins (high impact, low effort)

- **Spending by category/attribute** (and by account): First real “use” of transaction data; builds trust and matches BRD “expense monitoring.”
- **Simple income vs expense** for a period: One number each; no complex cashflow yet.
- **Transaction edit:** Fix wrong category/amount/date; improves everything downstream.
- **Export transactions (CSV/file):** User can use data in Excel; aligns with BRD “migration from Excel” and “export for advisor.”

### 4.2 Medium term (still within “refining and using the data”)

- **Budget (lite):** User sets a monthly (or per-period) “budget” per category (or per attribute). We compare sum of transactions in that category vs budget and show “spent X of Y.” No envelope, no rollover—just one number per category. Uses same `finance_transaction` data.
- **Dashboard with one trend chart:** e.g. “Spending last 6 months” by month. Reinforces “using the data” without new modules.
- **Category/attribute list aligned with BRD:** Extend schema and prompt so attributes map to BRD expense categories (Housing, Transportation, Food, etc.) where possible from narrative; keep “Other” for the rest.

### 4.3 Later (closer to full BRD)

- **Multi-currency and geography:** Once we have account currency/geography, add “view in base currency” and “UAE vs India” split in reports.
- **Real estate, goals, net worth:** New modules and new data models; not “refining and using statement-derived transactions.” Treat as Phase 4+.
- **Advanced analytics (anomalies, insights):** E.g. “Food up 25% vs last month”—doable on top of same transaction table with date/category aggregates; can follow after basic reports are stable.

---

## 5. What we are explicitly not building in Phase 3 (by design)

- **No net worth module** (no asset/liability ledger, no balance sheet). We only have transactions from statements.
- **No real estate** (no property master, deal analyzer, exit rules). BRD FR2 is out of scope for Phase 3.
- **No investment portfolio** (no holdings, NAV, XIRR). We might tag some transactions as “investment” for reporting later.
- **No goal planning** (no goals, SIP math, goal–investment mapping). BRD FR4 is out of scope.
- **No change to ingestion:** We keep Gmail + statement PDF path. No generic PDF/Excel import, no bank APIs, no notification-based capture in Phase 3.
- **No new backend or auth change:** Still local-first; no Hostinger or cloud in Phase 3 unless we add optional backup later.

This keeps Phase 3 bounded to “refine and use **existing** transaction data” and avoids scope creep.

---

## 6. Data model extensions (minimal, for Phase 3)

- **Transaction:** Already sufficient. Optional: add `edited_at` / `is_edited` if we support edit; optional `user_note` for free-text note.
- **Account:** Optional: `display_name`, `currency` (AED/INR), `geography` (UAE/India). Used only for labels and reporting split.
- **Budget (if we add budget lite):** New table e.g. `budget` (period_start, period_end, category_or_attribute, budgeted_amount, currency). No link to goals or assets.

No new entities for real estate, investments, or goals.

---

## 7. Suggested Phase 3 scope (for implementation later)

**In scope (refining and using the data):**

1. **Refining**  
   - Transaction edit (category, attribute, amount, date, description).  
   - Optional account metadata (display name, currency, geography).  
   - Schema/prompt tweaks to align categories/attributes with BRD expense categories where possible.

2. **Using – reports and views**  
   - Spending by category (and by attribute).  
   - Spending by account.  
   - Income vs expense for a period.  
   - Simple trend (e.g. monthly spend last 6/12 months).  
   - Transaction search/filter (date, category, account, amount, keyword).  
   - Export transactions (or summary) to file/CSV.

3. **UX**  
   - Dashboard (lite): income vs expense, top categories, links to transactions and reports.  
   - Navigation: from Manage accounts / View transactions to Dashboard and to each report.  
   - No change to onboarding or Gmail extraction flow.

**Out of scope for Phase 3:**  
Net worth, real estate, investments, goals, full budgeting (envelope, rollover), annual plan, Hostinger/FX, multi-user.

---

## 8. Summary table

| Dimension | What we have | What we can build (Phase 3) | Great to have later |
|-----------|----------------|-----------------------------|----------------------|
| **Data** | Accounts, statements, transactions (from Gemini) | Edit transactions; optional account currency/geography | Budget rows; no new source types yet |
| **Reports** | List of transactions + source | By category, by account, income vs expense, trend, export | Anomaly insights; multi-currency view |
| **UX** | Manage accounts, Analysis, View transactions | Dashboard (lite), filters, export | Full budget UX; goal/real estate later |
| **BRD alignment** | Expense import (statement path), categorization start | Expense monitoring, categorization refinement, simple reporting | Full FR5/FR6/FR7; FR1–FR4 in later phases |

---

## 9. Next step

Use this document to agree Phase 3 scope (refine + use only), then break it into concrete tasks (e.g. “Transaction edit screen,” “Spending by category screen,” “Dashboard wireframe”) and implement in small iterations without changing the existing tech stack.
