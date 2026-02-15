/// Single source of truth: what we extract, allowed values, and exact output format.
/// Edit this file to change attributes, categories, or add/remove fields.

// ---------------------------------------------------------------------------
// 1. TRANSACTION TYPE (exactly one of these)
// ---------------------------------------------------------------------------
const List<String> kTransactionTypes = ['Debit', 'Credit', 'Transfer'];

// ---------------------------------------------------------------------------
// 2. ATTRIBUTE (high-level bucket for personal finance – use exactly one)
// ---------------------------------------------------------------------------
const List<String> kAttributes = [
  'Salary',
  'Groceries',
  'Rent',
  'Utilities',
  'Transfer',
  'Credit Card Payment',
  'Internal Transfer',
  'Shopping',
  'Healthcare',
  'Entertainment',
  'Travel',
  'Education',
  'Insurance',
  'Investment',
  'Loan',
  'EMI',
  'Other',
];

// ---------------------------------------------------------------------------
// 3. CATEGORY (bank/transaction channel – use or add as needed)
// ---------------------------------------------------------------------------
const List<String> kCategories = [
  'NEFT',
  'RTGS',
  'IMPS',
  'UPI',
  'POS',
  'ATM',
  'CHEQUE',
  'DD',
  'ECS',
  'SI',
  'Bulk Credit',
  'Interest',
  'Charges',
  'Refund',
  'Other',
];

// ---------------------------------------------------------------------------
// 4. SPENDING CLASS (for budgeting behavior and insights)
// ---------------------------------------------------------------------------
const List<String> kSpendingClasses = [
  'Need',
  'Want',
  'Luxury',
  'Transfer',
  'Unknown',
];

// ---------------------------------------------------------------------------
// 5. EXACT OUTPUT FORMAT (JSON – field names and types Gemini must return)
// ---------------------------------------------------------------------------
String get kOutputFormatSpec => '''
Output: a JSON array of objects. Each object must have exactly these keys (same order not required):

| Field         | Type   | Required | Allowed / Notes |
|---------------|--------|----------|-----------------|
| date          | string | yes      | YYYY-MM-DD only |
| type          | string | yes      | Exactly: "Debit", "Credit", or "Transfer" |
| amount        | number | yes      | Plain number, no commas (e.g. 2500 not 2,500) |
| currency      | string | no       | "INR", "USD", or "" |
| attribute     | string | yes      | One of: ${kAttributes.join(', ')} |
| category      | string | yes      | Transaction mode (NEFT/UPI/POS/etc.), one of: ${kCategories.join(', ')} |
| spending_class| string | yes      | One of: ${kSpendingClasses.join(', ')} |
| description   | string | yes      | Bank narrative/memo as shown (e.g. "NEFT SALARY CR") |
| counterparty  | string | no       | Payee/payer name if clear, else "" |
''';

// ---------------------------------------------------------------------------
// 6. EXAMPLE ROWS (used in prompt)
// ---------------------------------------------------------------------------
String get kExampleJsonRow =>
    '{"date":"2024-01-15","type":"Credit","amount":50000,"currency":"INR","attribute":"Salary","category":"NEFT","spending_class":"Need","description":"SALARY CR","counterparty":""}';

String get kExampleJsonRow2 =>
    '{"date":"2024-01-16","type":"Debit","amount":2500,"currency":"INR","attribute":"Groceries","category":"POS","spending_class":"Need","description":"POS SUPERMARKET","counterparty":"SUPERMARKET"}';

String get kExampleJsonRow3 =>
    '{"date":"2024-01-17","type":"Transfer","amount":10000,"currency":"INR","attribute":"Internal Transfer","category":"NEFT","spending_class":"Transfer","description":"TRANSFER TO OWN ACCOUNT","counterparty":"Savings Account"}';
