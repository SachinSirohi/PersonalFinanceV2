import 'transaction_extraction_schema.dart';

/// Detect currency from statement text (header + column headers).
/// Looks for explicit currency mentions like "INR", "AED", "USD" or currency symbols.
String detectCurrency(String statementText) {
  // Check first 800 chars (header section)
  final header =
      statementText.length > 800 ? statementText.substring(0, 800) : statementText;

  // Check for explicit currency mentions (case-insensitive)
  if (RegExp(r'\b(?:INR|Rs\.?|₹|Rupees?|Indian\s+Rupees?)\b',
          caseSensitive: false)
      .hasMatch(header)) {
    return 'INR';
  }
  if (RegExp(r'\b(?:AED|Dirhams?|UAE\s+Dirham)\b', caseSensitive: false)
      .hasMatch(header)) {
    return 'AED';
  }
  if (RegExp(r'\b(?:USD|US\$|United\s+States\s+Dollar)\b',
          caseSensitive: false)
      .hasMatch(header)) {
    return 'USD';
  }
  if (RegExp(r'\b(?:EUR|€|Euros?)\b', caseSensitive: false).hasMatch(header)) {
    return 'EUR';
  }
  if (RegExp(r'\b(?:GBP|£|Pounds?|Sterling)\b', caseSensitive: false)
      .hasMatch(header)) {
    return 'GBP';
  }
  if (RegExp(r'\b(?:CAD|C\$|Canadian\s+Dollar)\b', caseSensitive: false)
      .hasMatch(header)) {
    return 'CAD';
  }
  if (RegExp(r'\b(?:AUD|A\$|Australian\s+Dollar)\b', caseSensitive: false)
      .hasMatch(header)) {
    return 'AUD';
  }
  if (RegExp(r'\b(?:SGD|S\$|Singapore\s+Dollar)\b', caseSensitive: false)
      .hasMatch(header)) {
    return 'SGD';
  }

  return 'INR'; // Default to INR for India-based app
}

/// Builds the Gemini prompt from the schema (fields, allowed values, format).
/// Now includes currency context for accurate amount parsing.
String buildTransactionExtractionPrompt(String statementText, String currency) {
  // Provide region-specific amount parsing guidance
  final String amountGuidance = currency == 'INR'
      ? '''
AMOUNT FORMAT - INDIAN (CRITICAL):
Currency: $currency (Indian Rupees)
Indian numbering uses LAKH and CRORE separators (NOT thousand):
- 1,00,000 = 100000 (one lakh = 100 thousand)
- 10,00,000 = 1000000 (ten lakh = 1 million) 
- 2,50,000.50 = 250000.50 (2.5 lakh with paise)
- 1,25,00,000 = 12500000 (1.25 crore)

CRITICAL: Comma is NOT a thousand separator in Indian format!
If you see "1,00,000" this is 100000 (NOT 100)

OUTPUT: Plain number ONLY - no commas, no symbols
Examples: 100000, 2500, 8900000, 250000.50
'''
      : '''
AMOUNT FORMAT - WESTERN (CRITICAL):
Currency: $currency
Western numbering uses THOUSAND separators:
- 1,000 = 1000 (one thousand)
- 10,000 = 10000 (ten thousand)
- 1,000.50 = 1000.50 (with decimal cents)
- 1,000,000 = 1000000 (one million)

Comma = thousand separator, Period = decimal point

OUTPUT: Plain number ONLY - no commas, no symbols
Examples: 1000, 10000, 1000.50, 1000000
''';

  return '''
You are a financial data extractor. Extract ONLY individual transactions from this $currency bank statement.

DO NOT EXTRACT:
- Balances (Opening, Closing, Available, Running)
- Totals/Subtotals/Grand totals
- Headers, footers, page numbers

ONLY EXTRACT:
- Individual transaction rows with: date, description, transaction amount

$amountGuidance

VALIDATION HINT:
If amounts don't make sense, check: Opening Balance + Credits - Debits ≈ Closing Balance

CATEGORY vs ATTRIBUTE - CRITICAL:
- category = Transaction MODE/channel (how it was sent)
  Must be one of: ${kCategories.join(', ')}
  Look for: UPI, NEFT, RTGS, IMPS, POS, ATM, CHEQUE in description
  
- attribute = Spending PURPOSE (what it was for)
  Must be one of: ${kAttributes.join(', ')}
  Infer from merchant or context
  Examples: "SALARY" → Salary, "RENT" → Rent, "SUPERMARKET" → Groceries

Example: "UPI-SWIGGY-123"
  category: "UPI" (the channel/mode)
  attribute: "Entertainment" (food delivery purpose)  
  counterparty: "Swiggy"

TRANSFER DETECTION:
If description contains: "TRANSFER TO OWN", "SELF TRANSFER", "INTERNAL", "TO SAVINGS/CURRENT"
  → type: "Transfer", attribute: "Internal Transfer", spending_class: "Transfer"

If description contains: "CREDIT CARD PAYMENT", "CC PAYMENT", "CARD BILL"
  → type: "Transfer", attribute: "Credit Card Payment", spending_class: "Transfer"

OUTPUT FORMAT:
$kOutputFormatSpec

- type: must be exactly one of: ${kTransactionTypes.join(', ')}
- Return ONLY valid JSON array, no markdown wrapper

Example:
[$kExampleJsonRow,$kExampleJsonRow2,$kExampleJsonRow3]

---
Statement text:
---
$statementText
---
''';
}

/// Maximum amount (INR) to accept as a single transaction; larger values are likely balance/total and are skipped.
const double kMaxSaneTransactionAmount = 5000000; // 50 lakh
