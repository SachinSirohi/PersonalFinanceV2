# ADB Log Review – App Behavior & PII Performance

**Date:** 2025-02-10  
**Device:** RFCX413FL3M (Samsung)  
**Package:** com.example.gmail_statement_reader (FinPulse)

---

## 1. App behavior summary

| Area | Status | Notes |
|------|--------|--------|
| **Process** | OK | App runs (PID 18799), MainActivity active, no crashes observed |
| **Network** | OK | DNS requests for app succeed (2–9 ms). API calls attempted |
| **Rendering** | OK | SurfaceFlinger shows normal layer rendering |
| **Gemini API** | Mixed | Rate limit hit (see below); earlier network failure when device was offline |

### 1.1 Logged events

- **Gmail flow:** Fetch email by sender → search → fetch latest (ID) → email subject → PDF attachment count. Flow completes as expected.
- **Transactions:** `=== DB Transactions (Gemini) === count=0` (view transactions screen; count can be 0 if no data).
- **Analysis:** Errors logged for statement IDs 2, 3 (network), and 22 (rate limit). Only statement IDs and error types are logged; no statement content or user data.

### 1.2 Errors in logs

1. **Rate limit (Gemini free tier)**  
   - `Rate limit error for statement 22: RateLimitException: Max retries (3) exceeded`  
   - Quota: `generate_content_free_tier_requests`, limit 20, model `gemini-2.5-flash-lite`  
   - Retry-after suggested. Rate limiter is behaving as designed.

2. **Network (temporary)**  
   - `Analysis error for statement 2/3: ClientException with SocketException: Failed host lookup: 'generativelanguage.googleapis.com'`  
   - Indicates device had no connectivity (e.g. app in background or network off). No PII in message.

3. **Flutter engine**  
   - `Reported frame time is older than the last one; clamping`  
   - Single frame timing clamp; no impact on correctness or stability.

---

## 2. PII performance

### 2.1 What is not logged (good)

- **Statement text:** No raw or masked statement body is printed. Only `[EmailBody] length=N preview=<html>...` (HTML/boilerplate). So **no account holder name, account number, PAN, Aadhaar, phone, address, or CRN** from statements appear in logcat.
- **PiiHashUtil:** No debug prints in `pii_hash_util.dart`. Masking runs without logging PII or mask results.
- **Analysis path:** Text sent to Gemini is masked with `PiiHashUtil.hashPiiInText(st.extractedText)` before the API call. Only statement ID and error type are logged on failure.
- **DB transactions debug:** `view_transactions_screen.dart` uses `debugPrint` with date, type, amount, description, and account/source. In **release** builds, `debugPrint` is typically compiled out, so this does not appear in your release logcat. If you ever ship a debug build, consider removing or guarding that block.

### 2.2 What is logged (low risk, optional hardening)

- **Sender emails:** e.g. `Fetching latest email from: bankstatements@kotak.com`, `communications@email.wio.io`. These are **institutional senders**, not the user’s personal email.
- **Email subject:** e.g. `Fetched email: Bank Account Statement Nov-25`, `Your Wio Credit statement for this month`. Generic, no user names or account numbers.

**Update:** GmailService has been updated so that sender email, subject, and email-body preview are only logged when `kDebugMode` is true (debug builds). Release builds no longer log these.

### 2.3 PII flow check

- **Sync / batch:** `sync_new_statements_screen.dart` and `batch_process_screen.dart` call `PiiHashUtil.hashPiiInText()` before storing or sending; no PII is printed.
- **PDF / display:** `pdf_data_screen.dart` masks extracted text and table cells with `PiiHashUtil.hashPiiInText()` before display/save/copy; no raw PII in logs from this path.
- **Analysis:** `analysis_screen.dart` sends only masked text to Gemini and logs only statement ID and exception.

**Conclusion:** Statement content and other sensitive PII are not written to logcat. Only institutional sender addresses and generic subjects are currently logged; optional hardening is to disable those in release.

---

## 3. Recommendations

1. **Rate limiting:** Already handled. Optionally show a clear in-app message when `RateLimitException` or quota exceeded occurs (e.g. “API limit reached; try again in X minutes”).
2. **Network errors:** Optionally show a “No internet” or “Check connection” message when analysis fails with `SocketException` / host lookup failure.
3. **Release logging:** Guard or remove `print()` in `gmail_service.dart` (and any other service that logs sender/subject) for release, e.g. `if (kDebugMode) print(...)`.
4. **Transaction debugPrint:** Keep `debugPrint` in `view_transactions_screen.dart` only for debug builds, or remove if not needed.

---

## 4. How to capture logs again

```bash
# Clear and capture (run app, then stop after 30–60 s)
adb logcat -c && sleep 60 && adb logcat -d > logcat.txt

# Only Flutter and errors
adb logcat -d -s "flutter:I" "flutter:W" "flutter:E" "AndroidRuntime:E"
```

---

**Summary:** App is running and stable; no crashes. PII from statements is not logged. Masking is applied before storage and before sending to Gemini. Only minor hardening (release-mode logging and user-facing messages for rate limit/network) is suggested.
