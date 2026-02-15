# FinPulse – Technical Documentation: Gmail, Email Discovery, PDF Decryption & Batch Extraction

This document describes how FinPulse verifies Gmail, discovers statement emails and PDF attachments, decrypts password-protected PDFs (with per-sender password storage), and performs batch extraction from historical PDFs. All code references use the project root as base (e.g. `lib/`).

---

## Table of Contents

1. [Gmail Account Verification](#1-gmail-account-verification)
2. [Email Discovery for Statements and PDF Attachments](#2-email-discovery-for-statements-and-pdf-attachments)
3. [PDF Decryption, Password Verification, and Storage by Sender](#3-pdf-decryption-password-verification-and-storage-by-sender)
4. [Batch Extraction from Historical PDFs Using Saved Passwords](#4-batch-extraction-from-historical-pdfs-using-saved-passwords)
5. [References](#5-references)

---

## 1. Gmail Account Verification

### 1.1 Overview

FinPulse does **not** use the Gmail REST API or OAuth. It uses **IMAP over TLS** with the user’s Gmail address and a **Google App Password**. Verification is “connect + login”: if IMAP login succeeds, the account is treated as verified.

**Why App Password?**  
Gmail requires 2-Step Verification and then an App Password for non-browser clients. The 16-character App Password is used instead of the normal account password for IMAP.

### 1.2 Flow

1. User enters **Gmail address** and **App Password** on the Login screen.
2. App calls `GmailService.authenticate(email, appPassword)`.
3. `GmailService` connects to `imap.gmail.com:993` (TLS) and runs IMAP `LOGIN`.
4. On success, `PasswordStorageService` is initialised and the app navigates to either **SendersListScreen** (onboarding) or **MainShell** (returning user).

### 1.3 Code: Login Screen (entry point)

**File:** `lib/screens/login_screen.dart`

User input is validated (Gmail format, 16-character app password), then authentication is triggered:

```dart
Future<void> _authenticate() async {
  if (!_formKey.currentState!.validate()) return;

  setState(() {
    _isLoading = true;
    _errorMessage = null;
  });

  try {
    final success = await _gmailService.authenticate(
      _emailController.text.trim(),
      _appPasswordController.text.trim(),
    );

    if (success) {
      await _passwordStorage.init();
      if (mounted) {
        if (widget.isOnboarding) {
          Navigator.pushReplacement(context, ... SendersListScreen(...));
        } else {
          Navigator.pushReplacement(context, ... MainShell(...));
        }
      }
    } else {
      setState(() {
        _errorMessage = 'Authentication failed. Please check your credentials.';
      });
    }
  } catch (e) {
    setState(() => _errorMessage = 'Error: ${e.toString()}');
  } finally {
    if (mounted) setState(() => _isLoading = false);
  }
}
```

**Why it works:**  
- Validation ensures a Gmail address and a non-empty 16-character app password.  
- A single IMAP login is the verification; no separate “verify” API.  
- On success, the same `GmailService` and `PasswordStorageService` instances are passed to the next screen so the app stays connected and can load/save passwords.

### 1.4 Code: GmailService – IMAP connect and login

**File:** `lib/services/gmail_service.dart`

Uses the **enough_mail** package (`ImapClient`) to connect and log in:

```dart
import 'package:enough_mail/enough_mail.dart';

class GmailService {
  ImapClient? _imapClient;
  String? _email;
  String? _appPassword;

  bool get isConnected => _imapClient?.isLoggedIn ?? false;

  Future<bool> authenticate(String email, String appPassword) async {
    try {
      _email = email;
      _appPassword = appPassword;

      _imapClient = ImapClient(isLogEnabled: false);

      await _imapClient!.connectToServer(
        'imap.gmail.com',
        993,
        isSecure: true,
      );

      await _imapClient!.login(email, appPassword);

      return true;
    } catch (e) {
      print('Authentication error: $e');
      await disconnect();
      return false;
    }
  }
}
```

**Why it works:**  
- `connectToServer(..., isSecure: true)` uses TLS (port 993).  
- `login(email, appPassword)` sends IMAP `LOGIN`; Gmail accepts the App Password here.  
- Credentials are kept in memory for reconnection (see `ensureConnected()`).  
- On any error, `disconnect()` clears state and returns `false`, so the UI can show “Authentication failed”.

### 1.5 Connection keep-alive and reconnection

**File:** `lib/services/gmail_service.dart`

Before any IMAP operation, the app ensures the connection is still valid and reconnects once if needed:

```dart
Future<bool> ensureConnected() async {
  try {
    if (_imapClient != null && _imapClient!.isLoggedIn) {
      try {
        await _imapClient!.noop();
        return true;
      } catch (e) {
        if (kDebugMode) print('Connection check failed, reconnecting: $e');
      }
    }

    if (_email == null || _appPassword == null) return false;

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        _imapClient = ImapClient(isLogEnabled: false);
        await _imapClient!.connectToServer('imap.gmail.com', 993, isSecure: true);
        await _imapClient!.login(_email!, _appPassword!);
        return true;
      } catch (e) {
        if (attempt == 0) await Future.delayed(const Duration(seconds: 1));
      }
    }
    return false;
  } catch (e) {
    return false;
  }
}
```

**Why it works:**  
- `noop()` checks if the session is still alive.  
- If not, one reconnection attempt is made (with a short delay before retry).  
- All discovery and fetch methods call `ensureConnected()` first, so later steps (discovery, fetching emails, downloading attachments) run over a valid IMAP session.

### 1.6 References (Gmail verification)

| Item | Reference |
|------|-----------|
| IMAP client | [enough_mail](https://pub.dev/packages/enough_mail) (pub), `ImapClient` |
| Gmail IMAP | [Gmail IMAP](https://support.google.com/mail/answer/7126229) |
| App Passwords | [Sign in with App Passwords](https://support.google.com/accounts/answer/185833) |
| Login screen | `lib/screens/login_screen.dart` |
| Gmail service | `lib/services/gmail_service.dart` (`authenticate`, `ensureConnected`, `disconnect`) |

---

## 2. Email Discovery for Statements and PDF Attachments

### 2.1 Overview

Discovery finds senders that have **statement-like emails with PDF attachments** in the last **two years**. It does not download bodies or attachments yet; it only uses envelope and body structure to decide “has PDF” and to group by sender.

Criteria:

- **Subject:** contains the word `"statement"` (IMAP search).
- **Date:** since `statementWindowStart` (1 Jan of last calendar year).
- **Attachment:** at least one part with `application/pdf` or filename ending in `.pdf`.

Result: a list of **SenderInfo** (email, name, message count), sorted by message count descending.

### 2.2 Time window

**File:** `lib/services/gmail_service.dart`

```dart
/// Start of "last 2 years" window: Jan 1 of last full year (current year + last full year).
static DateTime get statementWindowStart {
  final now = DateTime.now();
  return DateTime(now.year - 1, 1, 1);
}
```

So the window is from **1 Jan (year - 1)** up to “now”. Example: in 2026, from 1 Jan 2025.

### 2.3 Code: Discovering senders with statement PDFs

**File:** `lib/services/gmail_service.dart`

```dart
Future<List<SenderInfo>> getSendersWithStatementPdf() async {
  final connected = await ensureConnected();
  if (!connected) {
    throw Exception('Not authenticated - please sign in again');
  }

  try {
    await _imapClient!.selectInbox();

    final since = statementWindowStart;
    final sinceStr = '${since.day}-${_monthName(since.month)}-${since.year}';

    // Search for emails with "statement" in subject, last 2 years only
    final searchResult = await _imapClient!.searchMessages(
      searchCriteria: 'SUBJECT "statement" SINCE $sinceStr',
    );

    if (searchResult.matchingSequence == null ||
        searchResult.matchingSequence!.isEmpty) {
      return [];
    }

    // Fetch messages to check for PDF attachments (envelope + body structure only)
    final messages = await _imapClient!.fetchMessages(
      searchResult.matchingSequence!,
      '(ENVELOPE BODYSTRUCTURE)',
    );

    // Group by sender and filter for PDF attachments
    final Map<String, List<MimeMessage>> senderMessages = {};

    for (final message in messages.messages) {
      if (_hasPdfAttachment(message)) {
        final from = message.from?.first;
        if (from != null) {
          final email = from.email.toLowerCase();
          senderMessages.putIfAbsent(email, () => []);
          senderMessages[email]!.add(message);
        }
      }
    }

    return senderMessages.entries.map((entry) {
      final firstMessage = entry.value.first;
      final from = firstMessage.from?.first;
      return SenderInfo(
        email: entry.key,
        name: from?.personalName ?? '',
        messageCount: entry.value.length,
      );
    }).toList()
      ..sort((a, b) => b.messageCount.compareTo(a.messageCount));
  } catch (e) {
    print('Error fetching senders: $e');
    rethrow;
  }
}
```

**Why it works:**  
- `searchMessages(..., 'SUBJECT "statement" SINCE $sinceStr')` limits to relevant emails in the time window without downloading body content.  
- `fetchMessages(..., '(ENVELOPE BODYSTRUCTURE)')` gets only envelope (e.g. From, Subject, Date) and MIME structure, so we can detect PDF attachments without downloading them.  
- `_hasPdfAttachment(message)` walks the MIME tree and returns true if any part is PDF.  
- Grouping by sender email (lowercased) and counting gives one `SenderInfo` per sender with at least one statement PDF.

### 2.4 Detecting PDF in MIME structure

**File:** `lib/services/gmail_service.dart`

```dart
bool _hasPdfAttachment(MimeMessage message) {
  final bodyStructure = message.body;
  if (bodyStructure == null) return false;
  return _checkPartForPdf(bodyStructure);
}

bool _checkPartForPdf(BodyPart part) {
  final mediaType = part.contentType?.mediaType.toString().toLowerCase() ?? '';
  final filename = part.contentDisposition?.filename?.toLowerCase() ?? '';

  if (mediaType == 'application/pdf' || filename.endsWith('.pdf')) {
    return true;
  }

  if (part.parts != null) {
    for (final subPart in part.parts!) {
      if (_checkPartForPdf(subPart)) return true;
    }
  }

  return false;
}
```

**Why it works:**  
- Multipart messages (e.g. multipart/mixed) contain nested parts.  
- Checking both `Content-Type: application/pdf` and filename `.pdf` covers different server encodings.  
- Recursion handles nested multipart (e.g. multipart/alternative inside multipart/mixed) so any PDF attachment is found.

### 2.5 Fetching a single email (latest from sender) for password step

When the user is on the “password validation” step for one sender, the app needs the **latest** statement email from that sender (with body and attachment metadata) so the user can read the email and enter the PDF password.

**File:** `lib/services/gmail_service.dart`

```dart
Future<EmailMessage?> getLatestEmailFromSender(String senderEmail) async {
  final connected = await ensureConnected();
  if (!connected) throw Exception('Not authenticated - please login again');

  await _imapClient!.selectInbox();

  var searchResult = await _imapClient!.searchMessages(
    searchCriteria: 'FROM "$senderEmail" SUBJECT "statement"',
  );

  if (searchResult.matchingSequence == null ||
      searchResult.matchingSequence!.isEmpty) {
    searchResult = await _imapClient!.searchMessages(
      searchCriteria: 'FROM $senderEmail SUBJECT statement',
    );
  }

  if (searchResult.matchingSequence == null ||
      searchResult.matchingSequence!.isEmpty) {
    return null;
  }

  final sequenceIds = searchResult.matchingSequence!.toList();
  final latestId = sequenceIds.last;
  final latestSequence = MessageSequence.fromId(latestId);

  final messages = await _imapClient!.fetchMessages(
    latestSequence,
    '(ENVELOPE BODY[] BODYSTRUCTURE)',
  );

  if (messages.messages.isEmpty) return null;

  final message = messages.messages.first;
  final body = _extractMessageBody(message);
  final attachments = <AttachmentInfo>[];
  _extractPdfAttachments(message.body, attachments, '');

  return EmailMessage(
    subject: message.decodeSubject() ?? 'No Subject',
    from: message.from?.first.email ?? 'Unknown',
    fromName: message.from?.first.personalName ?? '',
    date: message.decodeDate() ?? DateTime.now(),
    body: body,
    attachments: attachments,
    sequenceId: latestId,
  );
}
```

**Why it works:**  
- Search is by `FROM` + `SUBJECT "statement"`; fallback without quotes helps with some servers.  
- Taking the last ID in the sequence gives the newest message.  
- `(ENVELOPE BODY[] BODYSTRUCTURE)` fetches full body plus structure so we can extract HTML/plain text and PDF part IDs.  
- Body is used for the password screen; attachment metadata is used later to download the PDF.

### 2.6 Fetching all emails from a sender (for batch extraction)

**File:** `lib/services/gmail_service.dart`

```dart
Future<List<EmailMessage>> getAllEmailsFromSender(
  String senderEmail, {
  Set<int>? excludeIds,
}) async {
  final connected = await ensureConnected();
  if (!connected) throw Exception('Not authenticated - please login again');

  await _imapClient!.selectInbox();

  final since = statementWindowStart;
  final dateStr = '${since.day}-${_monthName(since.month)}-${since.year}';

  final searchResult = await _imapClient!.searchMessages(
    searchCriteria: 'FROM "$senderEmail" SUBJECT "statement" SINCE $dateStr',
  );

  if (searchResult.matchingSequence == null ||
      searchResult.matchingSequence!.isEmpty) {
    return [];
  }

  final allIds = searchResult.matchingSequence!.toList();
  final idsToFetch = excludeIds != null
      ? allIds.where((id) => !excludeIds.contains(id)).toList()
      : allIds;

  if (idsToFetch.isEmpty) return [];

  final emails = <EmailMessage>[];
  for (int i = 0; i < idsToFetch.length; i += 10) {
    final batchEnd = (i + 10 < idsToFetch.length) ? i + 10 : idsToFetch.length;
    final batchIds = idsToFetch.sublist(i, batchEnd);

    for (final msgId in batchIds) {
      try {
        final msgSequence = MessageSequence.fromId(msgId);
        final messages = await _imapClient!.fetchMessages(
          msgSequence,
          '(ENVELOPE BODY[] BODYSTRUCTURE)',
        );
        if (messages.messages.isNotEmpty) {
          final message = messages.messages.first;
          final attachments = <AttachmentInfo>[];
          _extractPdfAttachments(message.body, attachments, '');
          if (attachments.isNotEmpty) {
            emails.add(EmailMessage(
              subject: message.decodeSubject() ?? 'No Subject',
              from: message.from?.first.email ?? 'Unknown',
              fromName: message.from?.first.personalName ?? '',
              date: message.decodeDate() ?? DateTime.now(),
              body: _extractMessageBody(message),
              attachments: attachments,
              sequenceId: msgId,
            ));
          }
        }
      } catch (e) {
        print('Error fetching message $msgId: $e');
      }
    }
  }

  emails.sort((a, b) => b.date.compareTo(a.date));
  return emails;
}
```

**Why it works:**  
- Same time window and subject/sender criteria as discovery.  
- `excludeIds` are already-extracted email sequence IDs so we don’t re-process the same statement.  
- Batching (e.g. 10 messages per batch) reduces risk of timeouts and keeps memory usage bounded.  
- Only emails that have at least one PDF attachment (according to body structure) are added.  
- Sort by date descending matches “newest first” behaviour elsewhere.

### 2.7 Downloading the PDF attachment bytes

**File:** `lib/services/gmail_service.dart`

```dart
Future<Uint8List?> downloadAttachment(EmailMessage email, AttachmentInfo attachment) async {
  final connected = await ensureConnected();
  if (!connected) throw Exception('Not authenticated - please sign in again');

  await _imapClient!.selectInbox();
  final sequence = MessageSequence.fromId(email.sequenceId);

  final fetchResult = await _imapClient!.fetchMessages(
    sequence,
    '(BODY[])',
  );

  if (fetchResult.messages.isEmpty) return null;

  final message = fetchResult.messages.first;
  return _findPdfInMimeParts(message);
}

Uint8List? _findPdfInMimeParts(MimeMessage message) {
  if (message.mediaType.toString().toLowerCase() == 'application/pdf') {
    return message.decodeContentBinary();
  }
  if (message.parts != null) {
    for (final part in message.parts!) {
      final result = _searchMimePartForPdf(part);
      if (result != null) return result;
    }
  }
  return null;
}

Uint8List? _searchMimePartForPdf(MimePart part) {
  final contentType = part.mediaType.toString().toLowerCase();
  final filename = part.decodeFileName()?.toLowerCase() ?? '';

  if (contentType == 'application/pdf' || filename.endsWith('.pdf')) {
    return part.decodeContentBinary();
  }
  if (part.parts != null) {
    for (final subPart in part.parts!) {
      final result = _searchMimePartForPdf(subPart);
      if (result != null) return result;
    }
  }
  return null;
}
```

**Why it works:**  
- Full message is fetched with `(BODY[])` so the PDF part’s content is included.  
- The first PDF part found in the MIME tree (by type or filename) is decoded to raw bytes and returned.  
- That `Uint8List` is what is later passed to the PDF library for decryption and text extraction.

### 2.8 Where discovery is used in the UI

**File:** `lib/screens/senders_list_screen.dart`

On load, the app fetches senders and merges with existing accounts (for extraction counts):

```dart
Future<void> _loadData() async {
  setState(() { _isLoading = true; _errorMessage = null; });

  try {
    final senders = await widget.gmailService.getSendersWithStatementPdf();
    final accounts = await StatementsDatabase.getAccounts();
    final historyMap = <String, ExtractionRecord>{};
    for (final acc in accounts) {
      final count = await StatementsDatabase.getStatementCountForAccount(acc.id);
      final lastDate = await StatementsDatabase.getLastStatementDateForAccount(acc.id);
      historyMap[acc.senderEmail.toLowerCase()] = ExtractionRecord(
        senderEmail: acc.senderEmail,
        senderName: acc.senderName,
        extractedEmails: {},
        lastExtractionDate: lastDate ?? acc.createdAt,
        totalPdfsExtracted: count,
      );
    }

    setState(() {
      _senders = senders;
      _extractionHistory = historyMap;
      _isLoading = false;
    });
  } catch (e) {
    setState(() {
      _errorMessage = 'Failed to load senders: ${e.toString()}';
      _isLoading = false;
    });
  }
}
```

User selects senders and starts batch processing, which leads to password validation and then batch extraction.

### 2.9 References (email discovery)

| Item | Reference |
|------|-----------|
| IMAP search | RFC 3501 (IMAP4rev1), SEARCH command |
| enough_mail | `ImapClient.searchMessages`, `fetchMessages`, `MessageSequence` |
| SenderInfo / EmailMessage | `lib/services/gmail_service.dart` |
| Senders list screen | `lib/screens/senders_list_screen.dart` |

---

## 3. PDF Decryption, Password Verification, and Storage by Sender

### 3.1 Overview

- **Decryption:** Password-protected PDFs are opened with the user-provided password using Syncfusion’s `PdfDocument(inputBytes, password)`. There is no custom encryption; we rely on the PDF library’s support for standard PDF encryption.
- **Verification:** “Verifying” the password means successfully opening the PDF (and optionally disposing it). If opening throws (e.g. password error), the password is rejected.
- **Storage:** The validated password is stored **per sender email** in the SQLite **account** table (`pdf_password`). Sender is identified by the **From** address of the statement email. One row per sender; one password per sender.

So: one password per sender (by sender email), verified by actually opening one of that sender’s PDFs, then stored in the DB.

### 3.2 How the password is verified

Verification = “can we open this PDF with this password?”. The app uses **Syncfusion Flutter PDF** (`syncfusion_flutter_pdf`). If the PDF is protected, opening without a correct password throws; with the correct password, the document opens and text can be extracted.

**File:** `lib/screens/batch_process_screen.dart`

Manual “Validate and proceed” (user entered password in UI):

```dart
Future<void> _validateAndProceed() async {
  if (_currentPdfData == null) return;

  setState(() {
    _isValidatingPdf = true;
    _pdfError = null;
  });

  try {
    final password = _passwordController.text;

    final PdfDocument document;
    if (password.isNotEmpty) {
      document = PdfDocument(
        inputBytes: _currentPdfData!,
        password: password,
      );
    } else {
      document = PdfDocument(inputBytes: _currentPdfData!);
    }
    document.dispose();

    // Save the validated password to local DB (account)
    _validatedPasswords[_currentSender.email] = password;
    await StatementsDatabase.insertOrUpdateAccount(
      senderEmail: _currentSender.email,
      senderName: _currentSender.displayName,
      pdfPassword: password,
    );

    setState(() => _isValidatingPdf = false);
    _moveToNext();
  } catch (e) {
    setState(() {
      _isValidatingPdf = false;
      _pdfError = e.toString().contains('password')
          ? 'Incorrect password. Please try again.'
          : 'Failed to open PDF: ${e.toString()}';
    });
  }
}
```

**Why it works:**  
- `PdfDocument(inputBytes: ..., password: password)` uses the PDF library’s built-in decryption.  
- If the password is wrong (or the PDF is corrupted), the constructor or subsequent use throws.  
- We only save the password and move to the next sender when no exception is thrown.  
- Empty password is allowed (unprotected PDF).  
- The **sender** for this step is `_currentSender`, which comes from the email’s From address (see SenderInfo in discovery).

Auto-validation when we already have a saved password for this sender:

```dart
Future<void> _autoValidate(String password) async {
  if (_currentPdfData == null) return;

  try {
    final PdfDocument document;
    if (password.isNotEmpty) {
      document = PdfDocument(
        inputBytes: _currentPdfData!,
        password: password,
      );
    } else {
      document = PdfDocument(inputBytes: _currentPdfData!);
    }
    document.dispose();

    _moveToNext();
  } catch (e) {
    _passwordController.clear();
    _validatedPasswords.remove(_currentSender.email);
  }
}
```

**Why it works:**  
- Same “open + dispose” check.  
- If it fails (e.g. user changed their statement password), we clear the field and remove that sender from `_validatedPasswords` so the user must re-enter.

### 3.3 Where the password is stored (by sender email)

Storage is in the **SQLite** `account` table, keyed by **sender email** (one row per sender). There is no separate “passwords” table; the password is the `pdf_password` column.

**File:** `lib/services/statements_database.dart`

Schema:

```dart
await db.execute('''
  CREATE TABLE account (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sender_email TEXT UNIQUE NOT NULL,
    sender_name TEXT NOT NULL,
    pdf_password TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    display_name TEXT DEFAULT '',
    currency TEXT DEFAULT '',
    geography TEXT DEFAULT ''
  )
''');
```

Insert or update by sender email:

```dart
static Future<int> insertOrUpdateAccount({
  required String senderEmail,
  required String senderName,
  required String pdfPassword,
}) async {
  final db = await database;
  final existing = await getAccountByEmail(senderEmail);
  final now = DateTime.now();

  if (existing != null) {
    await db.update(
      'account',
      {
        'sender_name': senderName,
        'pdf_password': pdfPassword,
      },
      where: 'id = ?',
      whereArgs: [existing.id],
    );
    return existing.id;
  }

  return await db.insert('account', {
    'sender_email': senderEmail.toLowerCase(),
    'sender_name': senderName,
    'pdf_password': pdfPassword,
    'created_at': now.toIso8601String(),
  });
}
```

Lookup by sender email:

```dart
static Future<AccountRecord?> getAccountByEmail(String senderEmail) async {
  final db = await database;
  final maps = await db.query(
    'account',
    where: 'LOWER(sender_email) = ?',
    whereArgs: [senderEmail.toLowerCase()],
  );
  if (maps.isEmpty) return null;
  return AccountRecord.fromMap(maps.first);
}

static Future<String?> getPassword(String senderEmail) async {
  final acc = await getAccountByEmail(senderEmail);
  return acc?.pdfPassword;
}
```

**Why store by sender email:**  
- Each bank/institution uses one sender address (e.g. `statements@bank.com`).  
- One password per sender is enough for all statements from that sender.  
- Batch and sync use `senderEmail` to load the right password for each account.

**Security note:** Passwords are stored in plain text in the local SQLite database. The database file is in the app’s private storage. For stronger security you could use Flutter’s secure storage for passwords and keep only a reference in the DB; the current implementation does not do that.

### 3.4 Loading saved passwords at batch start

Before showing the password UI for each sender, the app pre-loads any already-stored password from the **account** table (by sender email):

**File:** `lib/screens/batch_process_screen.dart`

```dart
Future<void> _loadSavedPasswords() async {
  for (final sender in widget.selectedSenders) {
    final savedPassword = await StatementsDatabase.getPassword(sender.email);
    if (savedPassword != null) {
      _validatedPasswords[sender.email] = savedPassword;
    }
  }
  _loadCurrentSenderEmail();
}
```

Then, when loading the current sender’s latest email:

```dart
final savedPassword = _validatedPasswords[_currentSender.email];
if (savedPassword != null) {
  _passwordController.text = savedPassword;
  // ...
} else {
  _passwordController.clear();
}
// ... fetch email and PDF ...
if (savedPassword != null && savedPassword.isNotEmpty) {
  _autoValidate(savedPassword);
}
```

So: **one sender at a time** in the password phase; for each sender we use the email as key to load/save password and to validate against that sender’s latest PDF.

### 3.5 Changing password later (Manage account)

**File:** `lib/screens/manage_accounts_screen.dart`

When the user edits an account and changes the PDF password, the app re-verifies by opening the latest PDF from that sender, then updates the DB:

```dart
final password = _passwordController.text;
if (password != widget.account.pdfPassword) {
  final email = await widget.gmailService.getLatestEmailFromSender(widget.account.senderEmail);
  if (email != null && email.attachments.isNotEmpty) {
    final pdfData = await widget.gmailService.downloadAttachment(email, email.attachments.first);
    if (pdfData != null) {
      try {
        if (password.isNotEmpty) {
          PdfDocument(inputBytes: pdfData, password: password).dispose();
        } else {
          PdfDocument(inputBytes: pdfData).dispose();
        }
        await StatementsDatabase.updateAccountPassword(widget.account.id, password);
      } catch (e) {
        setState(() {
          _errorMessage = e.toString().contains('password')
              ? 'Incorrect PDF password.'
              : 'Failed to open PDF.';
          _saving = false;
        });
        return;
      }
    }
  } else {
    await StatementsDatabase.updateAccountPassword(widget.account.id, password);
  }
}
```

So: again, verification = open PDF with password; storage = update `account.pdf_password` for that account (identified by `account.id`, which is tied to `sender_email`).

### 3.6 PasswordStorageService (legacy / optional use)

**File:** `lib/services/password_storage_service.dart`

There is a `PasswordStorageService` that stores passwords in **SharedPreferences** under the key `sender_passwords` (JSON map: sender email → password). In the current flow, the **authoritative** store for “password by sender” is the **account** table; batch and sync read from `StatementsDatabase.getPassword(senderEmail)`. The SharedPreferences map can be used for other features (e.g. extraction history) but the main “store password by sender” used for extraction is the DB.

### 3.7 References (PDF and password)

| Item | Reference |
|------|-----------|
| PDF library | [syncfusion_flutter_pdf](https://pub.dev/packages/syncfusion_flutter_pdf) – `PdfDocument`, `PdfTextExtractor` |
| Password opening | `PdfDocument(inputBytes: bytes, password: password)` in Syncfusion API |
| Account table | `lib/services/statements_database.dart` – `account`, `insertOrUpdateAccount`, `getPassword`, `updateAccountPassword` |
| Password phase UI | `lib/screens/batch_process_screen.dart` – `_validateAndProceed`, `_autoValidate`, `_loadSavedPasswords` |
| Manage account | `lib/screens/manage_accounts_screen.dart` – `_save` (password update and re-verify) |

---

## 4. Batch Extraction from Historical PDFs Using Saved Passwords

### 4.1 Overview

After the user has validated (and stored) a password for each chosen sender, the app runs **batch extraction**:

- For each sender with a validated password, fetch **all** statement emails in the same 2-year window (excluding already-extracted email IDs).
- For each email, download the PDF attachment, decrypt with that sender’s password, extract text page by page, mask PII, and persist one row in the `statement` table (and later run AI analysis on `statement.extracted_text`).

Saved passwords are read from the **account** table by sender email; the same password is used for every PDF from that sender in the batch.

### 4.2 High-level flow (batch_process_screen)

**File:** `lib/screens/batch_process_screen.dart`

1. **Password phase** (already described): for each selected sender, load latest email + PDF, verify password, save to `account` via `insertOrUpdateAccount(senderEmail, senderName, pdfPassword)`.  
2. **Extraction phase:**  
   - Build list of senders that have a validated password:  
     `validatedSenders = selectedSenders.where((s) => _validatedPasswords.containsKey(s.email)).toList()`  
   - For each sender in `validatedSenders`:  
     - Get password: `password = _validatedPasswords[sender.email] ?? ''`  
     - Optionally get `excludeIds` from DB (for re-runs): `StatementsDatabase.getExtractedEmailIds(sender.email)`  
     - Fetch emails: `getAllEmailsFromSender(sender.email, excludeIds: excludeIds)`  
     - For each email: download attachment → `_extractPdfText(pdfData, password)` → build `StatementRow` with PII-masked text → collect in `statementRows`  
     - Ensure account exists and get `accountId`: `StatementsDatabase.insertOrUpdateAccount(senderEmail, senderName, pdfPassword)`  
     - Persist: `StatementsDatabase.insertStatements(accountId, statementRows)`

So historical PDFs are processed in one go per sender, using the **single saved password per sender**.

### 4.3 Code: Starting the extraction phase

**File:** `lib/screens/batch_process_screen.dart`

```dart
Future<void> _startExtractionPhase() async {
  if (_validatedPasswords.isEmpty) {
    Navigator.pop(context);
    return;
  }

  setState(() {
    _isExtractionPhase = true;
    _isExtracting = true;
    _extractionSenderIndex = 0;
    _extractedCount = 0;
  });

  final validatedSenders = widget.selectedSenders
      .where((s) => _validatedPasswords.containsKey(s.email))
      .toList();

  for (int i = 0; i < validatedSenders.length; i++) {
    final sender = validatedSenders[i];
    final password = _validatedPasswords[sender.email] ?? '';

    setState(() {
      _extractionSenderIndex = i;
      _currentExtractionStatus = 'Fetching emails from ${sender.displayName}...';
    });

    try {
      Set<int>? excludeIds;
      if (widget.isRerun) {
        excludeIds = await StatementsDatabase.getExtractedEmailIds(sender.email);
      }

      final emails = await widget.gmailService.getAllEmailsFromSender(
        sender.email,
        excludeIds: excludeIds,
      );

      final extractedEmails = <String, ExtractedEmailInfo>{};
      int successCount = 0;
      int failCount = 0;

      for (int j = 0; j < emails.length; j++) {
        final email = emails[j];
        setState(() {
          _currentExtractionStatus =
              'Extracting ${j + 1}/${emails.length} from ${sender.displayName}';
        });

        try {
          final pdfData = await widget.gmailService.downloadAttachment(
            email,
            email.attachments.first,
          );

          if (pdfData != null) {
            final extractedText = await _extractPdfText(pdfData, password);

            if (extractedText != null) {
              extractedEmails[email.sequenceId.toString()] = ExtractedEmailInfo(
                subject: email.subject,
                date: email.date,
                pdfFilename: email.attachments.first.filename,
                extractedText: extractedText.text,
                pageCount: extractedText.pageCount,
              );
              successCount++;
            } else {
              failCount++;
            }
          } else {
            failCount++;
          }
        } catch (e) {
          print('Error extracting email ${email.sequenceId}: $e');
          failCount++;
        }

        setState(() => _extractedCount++);
      }

      final accountId = await StatementsDatabase.insertOrUpdateAccount(
        senderEmail: sender.email,
        senderName: sender.displayName,
        pdfPassword: password,
      );
      final statementRows = extractedEmails.entries.map((entry) {
        final e = entry.value;
        final textForDb = PiiHashUtil.hashPiiInText(e.extractedText);
        return StatementRow(
          emailSequenceId: int.tryParse(entry.key) ?? 0,
          subject: e.subject,
          statementDate: e.date,
          pdfFilename: e.pdfFilename,
          extractedText: textForDb,
          pageCount: e.pageCount,
          createdAt: DateTime.now(),
        );
      }).toList();
      await StatementsDatabase.insertStatements(accountId, statementRows);

      _extractionResults[sender.email] = SenderExtractionResult(...);
    } catch (e) {
      print('Error processing sender ${sender.email}: $e');
      _extractionResults[sender.email] = SenderExtractionResult(..., error: e.toString());
    }
  }

  setState(() => _isExtracting = false);
}
```

**Why it works:**  
- Only senders with a validated password are processed.  
- Re-run skips already-extracted emails via `getExtractedEmailIds(sender.email)` (IDs stored in `statement.email_sequence_id`).  
- Same 2-year window and sender/subject as discovery.  
- One password per sender is used for every PDF of that sender.  
- Text is PII-masked before being written to `statement.extracted_text`.  
- `insertOrUpdateAccount` ensures the account row exists and has the current password; `insertStatements` writes one row per successfully extracted email.

### 4.4 PDF text extraction (with password)

**File:** `lib/screens/batch_process_screen.dart`

```dart
Future<_ExtractedPdfResult?> _extractPdfText(Uint8List pdfData, String password) async {
  try {
    final PdfDocument document;
    if (password.isNotEmpty) {
      document = PdfDocument(inputBytes: pdfData, password: password);
    } else {
      document = PdfDocument(inputBytes: pdfData);
    }

    final extractor = PdfTextExtractor(document);
    final buffer = StringBuffer();

    for (int i = 0; i < document.pages.count; i++) {
      buffer.writeln(extractor.extractText(startPageIndex: i, endPageIndex: i));
    }

    final pageCount = document.pages.count;
    final extractedText = buffer.toString();
    document.dispose();

    return _ExtractedPdfResult(text: extractedText, pageCount: pageCount);
  } catch (e) {
    print('PDF extraction error: $e');
    return null;
  }
}
```

**Why it works:**  
- Same pattern as verification: `PdfDocument(inputBytes, password)` decrypts if needed.  
- Syncfusion’s `PdfTextExtractor` + `extractText(startPageIndex, endPageIndex)` gives plain text per page.  
- Concatenating all pages gives the full statement text for AI and storage.  
- On wrong password or broken PDF, the library throws and we return `null`, so that email is counted as failed and not stored.

### 4.5 Persisting statements

**File:** `lib/services/statements_database.dart`

```dart
static Future<void> insertStatements(
  int accountId,
  List<StatementRow> rows,
) async {
  if (rows.isEmpty) return;
  final db = await database;
  const conflictAlgorithm = ConflictAlgorithm.replace;
  for (final row in rows) {
    await db.insert(
      'statement',
      {
        'account_id': accountId,
        'email_sequence_id': row.emailSequenceId,
        'subject': row.subject,
        'statement_date': row.statementDate.toIso8601String(),
        'pdf_filename': row.pdfFilename,
        'extracted_text': row.extractedText,
        'page_count': row.pageCount,
        'created_at': row.createdAt.toIso8601String(),
      },
      conflictAlgorithm: conflictAlgorithm,
    );
  }
}
```

**Why it works:**  
- Each extracted email becomes one `statement` row linked to `account_id`.  
- `email_sequence_id` is the IMAP sequence ID of that email; with `UNIQUE(account_id, email_sequence_id)` (in schema), re-runs replace the same statement row instead of duplicating.  
- `extracted_text` is the PII-masked string; it is what analysis (e.g. AI) uses later.

### 4.6 Sync “new” statements (incremental)

**File:** `lib/screens/sync_new_statements_screen.dart`

Sync uses the **same** “saved password by sender” and the same extraction logic, but only for emails not yet in the DB:

```dart
for (final account in widget.accounts) {
  final excludeIds = await StatementsDatabase.getExtractedEmailIds(account.senderEmail);
  final emails = await widget.gmailService.getAllEmailsFromSender(
    account.senderEmail,
    excludeIds: excludeIds.isEmpty ? null : excludeIds,
  );
  if (emails.isEmpty) continue;

  final password = account.pdfPassword;
  final rows = <StatementRow>[];

  for (final email in emails) {
    if (email.attachments.isEmpty) continue;
    try {
      final pdfData = await widget.gmailService.downloadAttachment(email, email.attachments.first);
      if (pdfData == null) continue;

      final extracted = await _extractPdfText(pdfData, password);
      if (extracted == null) continue;

      final maskedText = PiiHashUtil.hashPiiInText(extracted.text);
      rows.add(StatementRow(
        emailSequenceId: email.sequenceId,
        subject: email.subject,
        statementDate: email.date,
        pdfFilename: email.attachments.first.filename,
        extractedText: maskedText,
        pageCount: extracted.pageCount,
        createdAt: DateTime.now(),
      ));
    } catch (e) {
      print('Sync: skip email ${email.sequenceId}: $e');
    }
  }

  if (rows.isNotEmpty) {
    await StatementsDatabase.insertStatements(account.id, rows);
  }
}
```

So: **historical + new** extraction both use **one password per sender**, stored in the `account` table and keyed by sender email; batch does “all in window minus already extracted,” sync does “only not-yet-extracted.”

### 4.7 References (batch extraction)

| Item | Reference |
|------|-----------|
| Batch process screen | `lib/screens/batch_process_screen.dart` – `_startExtractionPhase`, `_extractPdfText`, password phase |
| Sync new statements | `lib/screens/sync_new_statements_screen.dart` – `_sync`, `_extractPdfText` |
| Statements DB | `lib/services/statements_database.dart` – `insertStatements`, `getExtractedEmailIds`, `insertOrUpdateAccount`, `StatementRow` |
| PII masking | `lib/utils/pii_hash_util.dart` – `hashPiiInText` (used before storing `extracted_text`) |

---

## 5. References

### 5.1 File index

| Topic | Primary files |
|-------|----------------|
| Gmail verification | `lib/screens/login_screen.dart`, `lib/services/gmail_service.dart` |
| Email discovery | `lib/services/gmail_service.dart` (`getSendersWithStatementPdf`, `getLatestEmailFromSender`, `getAllEmailsFromSender`, `downloadAttachment`) |
| Sender list UI | `lib/screens/senders_list_screen.dart` |
| PDF decryption & verification | `lib/screens/batch_process_screen.dart` (`_validateAndProceed`, `_autoValidate`), `lib/screens/manage_accounts_screen.dart` |
| Password storage by sender | `lib/services/statements_database.dart` (`account` table, `insertOrUpdateAccount`, `getPassword`, `updateAccountPassword`) |
| Batch extraction | `lib/screens/batch_process_screen.dart` (`_startExtractionPhase`, `_extractPdfText`), `lib/screens/sync_new_statements_screen.dart` |
| Statement persistence | `lib/services/statements_database.dart` (`insertStatements`, `getExtractedEmailIds`, `statement` table) |

### 5.2 Packages

| Package | Use |
|---------|-----|
| [enough_mail](https://pub.dev/packages/enough_mail) | IMAP client (connect, login, search, fetch, MIME parsing). |
| [syncfusion_flutter_pdf](https://pub.dev/packages/syncfusion_flutter_pdf) | Open password-protected PDFs, extract text. |
| [sqflite](https://pub.dev/packages/sqflite) | SQLite DB for accounts and statements. |
| [path](https://pub.dev/packages/path) | Paths for DB location. |

### 5.3 Data flow summary

1. **Login:** Gmail + App Password → `GmailService.authenticate()` → IMAP connect + login → success → SendersList or MainShell.  
2. **Discovery:** `getSendersWithStatementPdf()` → IMAP search SUBJECT "statement" SINCE date → fetch ENVELOPE+BODYSTRUCTURE → filter by PDF attachment → group by sender → `List<SenderInfo>`.  
3. **Password (per sender):** For each selected sender: get latest email → download PDF → open with user password → on success save to `account` (`sender_email`, `pdf_password`).  
4. **Batch extraction:** For each sender with saved password: get all emails in window (minus `getExtractedEmailIds`) → for each email download PDF → `_extractPdfText(pdfData, password)` → PII mask → `insertStatements(accountId, rows)`.  
5. **Sync:** Same as batch but only for accounts and only for emails not already in `statement` (same password from `account.pdf_password`).

This completes the technical documentation for Gmail verification, email discovery, PDF decryption/password verification/storage by sender, and batch extraction using saved passwords.
