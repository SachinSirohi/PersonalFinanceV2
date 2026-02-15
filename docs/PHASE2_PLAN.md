# Phase 2 Plan: Gemini Module & Statement Analysis

**Personal Finance App – Phase 2**  
This document is for **review** before implementation. It builds on Phase 1 (email extraction, PII-masked statements in local DB).

---

## 1. High-level flow (user journey)

| Step | Screen / Action | Description |
|------|-----------------|-------------|
| 1 | **Welcome** | User opens app → welcome message + short intro. |
| 2 | **Gemini setup** | User enters Gemini API key; help text on how to get key. |
| 3 | **Verify key** | App verifies key (e.g. one lightweight call). On success → Mail setup. |
| 4 | **Mail setup** | User enters email + app password → verify credentials. |
| 5 | **Discover senders** | Extract emails (last 24 months) with PDF attachment + subject contains "statement". |
| 6 | **Sender list** | Group by sender; show count of attachments per sender. |
| 7 | **Select senders** | User selects one or more senders → Continue. |
| 8 | **PDF password (per sender)** | For each selected sender: open latest mail, show content, ask for PDF password; verify by opening PDF; then next sender. |
| 9 | **Extraction** | Extract all PDFs from selected senders (last 24 months); remove PII, store PII-hashed text in local DB. |
| 10 | **Progress** | During extraction: “Statement extraction in progress” + simple graphics. |
| 11 | **Extraction status** | Summary: senders count, success/fail counts; view PII-hashed data by sender; option to add/remove senders. |
| 12 | **Add sender (optional)** | Same as 6–11; already-extracted senders greyed out so user doesn’t select twice. |
| 13 | **Analysis** | User taps “Analysis”. |
| 14 | **Gemini processing** | Process statement text in batches via Gemini (respect free tier, e.g. ~30 RPM); show progress; notify when done. |
| 15 | **Stored data** | Extracted transaction fields saved in local DB (new table(s)). |

Phase 1 already implements steps 4–11 (with 2-year window; we can align to 24 months). Phase 2 adds: **new entry flow (Welcome → Gemini → Mail)**, **Gemini key handling**, **model selection**, and **Analysis (batch Gemini + transaction DB)**.

---

## 2. New / changed components

### 2.1 App entry and navigation

- **First launch:** Show Welcome → Gemini setup → (after key verified) Mail setup.
- **Returning user (key + mail already set):** Skip to appropriate home (e.g. Senders list or Dashboard), or a “Home” that offers: Mail setup, Manage accounts, Analysis.
- **Persistence:** Store “onboarding completed” and “gemini key verified” (e.g. in SharedPreferences or secure storage). Store Gemini API key securely (e.g. flutter_secure_storage); only hash or “verified” flag if we don’t need to send the key again.

### 2.2 Gemini setup screen

- **UI:**
  - Short intro: “We use Google Gemini to analyze your statements.”
  - Input: API key (obfuscated when typing).
  - “How to get a Gemini key” expandable or link: Google AI Studio / API key creation steps.
  - “Verify” button.
- **Verify key:**
  - One minimal call (e.g. `generateContent` with a tiny prompt or models/list) to confirm key works.
  - On success: save key (secure storage), set “key verified”, go to Mail setup.
  - On failure: show error, let user fix key or retry.
- **Model selection (no extra call at setup):**
  - Do **not** call “list models” during setup to save quota.
  - After first successful verification we can cache “model name” we used (e.g. `gemini-2.0-flash`).
  - **Fallback:** If later a request fails with “model not found” or “deprecated”, then (and only then) call Gemini to list models, pick latest “flash” by name pattern (e.g. `gemini-*-flash*`), update cached model, retry. This keeps free tier usage low.

### 2.3 Gemini model strategy

- **Preferred:** Use a stable, well-known model name (e.g. `gemini-2.0-flash` or `gemini-1.5-flash`) for all requests.
- **Discovery:** When we need to “find latest flash” (e.g. after a model error), call Gemini “list models” API, filter by name (e.g. contains `flash`), sort by version/date, take latest.
- **Storage:** Save in local config:
  - `gemini_api_key` (secure)
  - `gemini_model` (e.g. `gemini-2.0-flash`) — optional; default in code if not set.
- **No wasteful calls:** No list-models call during initial setup; only on fallback when a request fails due to model.

### 2.4 Mail setup and verification

- Reuse Phase 1: email + app password → `GmailService.authenticate()` (or equivalent). On success → proceed to “discover senders” (step 5).

### 2.5 Sender discovery and selection (align with Phase 1)

- **Scope:** Last **24 months** (Phase 1 uses “last 2 years”; we can make this configurable or set to 24 months for Phase 2).
- **Logic:** Same as Phase 1: emails with subject containing “statement” + PDF attachment; group by sender; show count per sender.
- **Selection:** Multi-select senders; “Continue” → PDF password flow (one sender at a time).

### 2.6 PDF password and extraction (reuse Phase 1)

- For each selected sender: open latest statement email, show body, ask for PDF password, verify by opening PDF, save password (already in `account` table).
- Then run batch extraction (last 24 months) for selected senders; PII mask before storing in `statement.extracted_text`. Reuse existing batch + sync logic; only ensure window is 24 months if we change it.

### 2.7 Extraction progress and status (reuse + light tweaks)

- Progress: “Statement extraction in progress” + graphics (reuse/refine Phase 1 batch progress).
- Status screen: senders, success/fail counts, view PII-hashed data by sender, add/remove senders (add = same flow with already-extracted greyed out). Phase 1 already has “Manage accounts” and “Add account”; we align naming and entry points.

### 2.8 “Analysis” and Gemini batch processing

- **Trigger:** “Analysis” button on extraction status / dashboard.
- **Input:** All PII-masked `statement.extracted_text` from local DB (per account/sender).
- **Batching:**
  - Split statements into chunks (e.g. by size or by statement) so each Gemini request is within token limits and we stay under ~30 RPM.
  - Optional: rate limiting (e.g. 1 request every 2 seconds) to stay safely under 30 RPM.
- **Prompt:** Ask Gemini to extract structured transaction data from each chunk (see §3).
- **Progress:** Show “Analyzing… X of Y batches” and/or “X statements processed”; when done, show “Analysis complete” and optionally a short summary.
- **Errors:** If model fails (e.g. 404), trigger fallback: list models → pick latest flash → update cache → retry (with backoff). User-facing: “Temporary error, retrying…” or “Model updated, please try again.”

### 2.9 Transaction data and local DB

- **New table(s):** Store Gemini output (see §3 for fields).
- **Link:** Each row should reference `statement.id` (and thus account/sender) so we know which statement a transaction came from.
- **Idempotency:** If user runs “Analysis” again, decide: replace all analysis for that statement set, or append with a “run_id”. Recommendation: per-statement overwrite or “analysis_run” id so we don’t duplicate transactions.

---

## 3. Transaction schema (from Gemini)

Extract from statement text and store in local DB:

| Field | Description | Example |
|-------|-------------|--------|
| **transaction_date** | Date of transaction | 2024-01-15 |
| **type** | Debit or Credit | Debit / Credit |
| **amount** | Transaction amount | 1500.00 |
| **currency** | If present in statement | INR / USD |
| **attribute** | High-level attribute | Salary, Groceries, Rent (Payment to real estate) |
| **category** | Category / type of transaction | Utilities, Shopping, Transfer, etc. |
| **description / narrative** | Bank’s description or memo | “POS SUPERMARKET” or “NEFT SALARY” |
| **counterparty** | Payee / payer if identifiable | Employer name, Landlord, etc. |
| **statement_id** (FK) | Link to `statement.id` | — |
| **account_id** (FK) | Link to `account.id` | — |
| **created_at** | When row was inserted | — |

Additional useful fields (if Gemini can infer):

- **balance_after** (if in statement text)
- **reference / cheque no** (if present)
- **tags** (user or model-added later; optional in v1)

We’ll define exact column types and indexes in implementation (e.g. SQLite: `transaction` table with FKs to `statement` and `account`).

---

## 4. Gemini API usage (free tier)

- **Limit:** ~30 RPM (requests per minute); check current Gemini free tier docs.
- **Strategy:**
  - Batch statement text so each request is meaningful but not oversized (e.g. one statement or a few pages per request).
  - Rate limit: e.g. 1 request every 2–3 seconds → ~20–30 RPM.
  - No “list models” at startup; only on fallback when model fails.
  - Verify key with a single, minimal `generateContent` (or models/list if we prefer) at setup.

---

## 5. Implementation order (suggested)

1. **Config and onboarding state**
   - Secure storage for Gemini key; SharedPreferences (or similar) for “key verified”, “mail configured”, “onboarding done”.
   - App entry: if no key → Welcome + Gemini setup; if key but no mail → Mail setup; else → Home/Dashboard.

2. **Welcome + Gemini setup screen**
   - UI: welcome, intro, key input, help link, Verify.
   - Verify key (one call); save key and model name if returned; navigate to Mail setup.

3. **Wire Mail setup**
   - After Gemini success, show Mail setup (reuse Phase 1 login/setup); on success → Senders discovery (24 months).

4. **Model fallback**
   - When any Gemini call fails with model-related error: list models → select latest flash → save → retry (with limit).

5. **Analysis flow**
   - “Analysis” button → load statements from DB → batch by size/count → for each batch: call Gemini with extraction prompt → parse response → insert into `transaction` table; show progress.

6. **Transaction DB**
   - New migration/table: `transaction` (and any supporting tables); FKs to `statement`, `account`.

7. **Transaction extraction prompt**
   - Design prompt so Gemini returns structured data (JSON or CSV-like) for: date, type, amount, currency, attribute, category, description, counterparty. Parse and map to DB columns.

8. **Polish**
   - Progress UI, error messages, “View transactions” or “View by sender” from status screen; optional “Re-run analysis” with clear semantics (e.g. overwrite for selected statements).

---

## 6. Open points for your decision

- **24 months vs 2 years:** Phase 1 uses “last 2 years”. Phase 2 says “24 months”. Confirm: use 24 months everywhere or keep “2 years” for consistency.
- **Welcome screen:** One-time only, or show again after “Log out” / “Reset”? Suggest: one-time until user resets app data or explicitly “Clear API key”.
- **Where to show “Analysis”:** From “Extraction status” only, or also from a persistent “Dashboard” / “Home” after first run?
- **Transaction table name:** `transaction` may be a reserved word in some DBs; alternative: `statement_transaction` or `finance_transaction`.
- **Idempotency of Analysis:** Replace all transactions for the statements we just analyzed, or keep history of runs? Suggested: replace per statement (or per analysis_run) to avoid duplicates.

---

## 7. Summary

- **Phase 1:** Stays as-is (email extraction, PII masking, accounts, add/sync senders).
- **Phase 2 adds:**
  - Welcome → Gemini key (with help) → verify → save key (and optional model only on fallback).
  - Mail setup as next step after key; then reuse Phase 1 sender discovery, PDF password, extraction (24 months), progress, status, add sender (greyed out).
  - “Analysis”: batch Gemini over PII-masked statement text, rate-limited; extract transactions into a new local table; show progress and completion.
- **DB:** New transaction table linked to `statement` and `account`; fields as in §3.
- **Free tier:** No list-models at setup; fallback to “latest flash” only on model error; batch + rate limit to stay under ~30 RPM.

If you confirm or adjust this plan (especially §3 schema, §5 order, and §6 open points), next step is implementation according to this plan.
