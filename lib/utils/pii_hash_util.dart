/// Two-phase PII masking for bank statement text.
///
/// Phase 1: Extract the user's actual PII values from the statement header
///          (name, account number, phone, address, CRN/CIF, PAN, email).
/// Phase 2: Surgically replace those exact values throughout the document.
/// Phase 3: Apply safety-net patterns for universally sensitive data (PAN, Aadhaar).
///
/// This avoids false positives on transaction descriptions, reference numbers,
/// and bank contact info while catching the user's real PII everywhere it appears.

import '../services/debug_logger.dart';

class PiiHashUtil {
  static const String _mask = '[MASKED]';

  // ---------------------------------------------------------------------------
  // Public API (signature unchanged -- all 8 call sites continue to work)
  // ---------------------------------------------------------------------------

  /// Returns [text] with MINIMAL PII masking: only user's name, phone, and email
  /// from LABELED fields in the header section. All transaction data remains intact.
  /// 
  /// USER REQUIREMENT: "Just remove my name, phone number, and email ID from 
  /// information section. Keep everything else as-is."
  static String hashPiiInText(String text) {
    if (text.trim().isEmpty) return text;

    DebugLogger.instance.logPii('Starting PII masking', data: {
      'input_length': text.length,
      'input_preview': text.length > 200 ? text.substring(0, 200) : text,
    }, sensitive: true);

    // Phase 1: Extract PII from header
    final pii = _extractPiiFromHeader(text);
    
    DebugLogger.instance.logPii('PII extracted from header', data: {
      'extracted_keys': pii.keys.toList(),
      'has_name': pii.containsKey('name'),
      'has_phone': pii.containsKey('phone'),
      'has_email': pii.containsKey('email'),
    });

    // Phase 2: Separate header from transactions
    final headerSection = _getHeaderSection(text);
    final transactionSection = text.substring(headerSection.length);

    String maskedHeader = headerSection;

    // ONLY mask name, phone, email when they appear in LABELED fields
    // This preserves merchant names, counterparties, and transaction references

    // Mask name ONLY in header when labeled
    if (pii.containsKey('name') && pii['name']!.length >= 3) {
      final name = pii['name']!;
      // Match only when labeled (Account Holder, Customer Name, Dear Mr/Mrs, etc.)
      final namePattern = RegExp(
        r'(?:(?:Account\s*)?Holder[\u2019\u0027]?s?\s*(?:Name)?|'
        r'Customer\s*Name|'
        r'Name\s*of\s*(?:Account\s*)?Holder|'
        r'Name|'
        r'Dear\s+(?:Mr\.?|Mrs\.?|Ms\.?|Dr\.?|Shri\.?|Smt\.?)?)\s*:?\s*' +
            RegExp.escape(name),
        caseSensitive: false,
      );
      maskedHeader =
          maskedHeader.replaceAll(namePattern, 'Name: $_mask\_name');
    }

    // Mask phone ONLY in header when labeled
    if (pii.containsKey('phone') && pii['phone']!.length >= 10) {
      final phone = pii['phone']!;
      // Build pattern for phone with or without spaces/dashes
      final phoneDigits = phone.split('');
      final phonePattern = RegExp(
        r'(?:Mobile|Phone|Contact\s*(?:No\.?|Number)?|Tel)\s*:?\s*' +
            phoneDigits.map(RegExp.escape).join(r'[\s\-\.]*'),
        caseSensitive: false,
      );
      maskedHeader =
          maskedHeader.replaceAll(phonePattern, 'Phone: $_mask\_phone');
    }

    // Mask email ONLY in header when labeled
    if (pii.containsKey('email') && pii['email']!.isNotEmpty) {
      final email = pii['email']!;
      final emailPattern = RegExp(
        r'(?:Email|E-mail|Mail)\s*:?\s*' + RegExp.escape(email),
        caseSensitive: false,
      );
      maskedHeader =
          maskedHeader.replaceAll(emailPattern, 'Email: $_mask\_email');
    }

    // Additional fallback for header-only masking:
    // if extractor misses labeled fields, still remove obvious contact tokens from header.
    maskedHeader = maskedHeader.replaceAll(
      RegExp(r'\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b'),
      '${_mask}_email',
    );
    maskedHeader = maskedHeader.replaceAll(
      RegExp(r'(?<!\d)(?:\+?\d[\d\-\s]{8,}\d)(?!\d)'),
      '${_mask}_phone',
    );

    // Reconstruct: masked header + untouched transactions
    final result = maskedHeader + transactionSection;
    // Lightweight runtime signal for debugging masking coverage (no PII payload).
    final hasEmailPattern = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}').hasMatch(result);
    final hasPhonePattern = RegExp(r'\b(?:\+?\d[\d\-\s]{8,}\d)\b').hasMatch(result);
    
    DebugLogger.instance.logPii('PII masking completed', data: {
      'result_length': result.length,
      'masked_keys': pii.keys.join(','),
      'has_email_pattern_in_result': hasEmailPattern,
      'has_phone_pattern_in_result': hasPhonePattern,
      'result_preview': result.length > 200 ? result.substring(0, 200) : result,
    }, sensitive: true);
    
    // ignore: avoid_print
    print(
      'PII_MASK: keys=${pii.keys.join(",")} result_len=${result.length} hasEmailPattern=$hasEmailPattern hasPhonePattern=$hasPhonePattern',
    );
    return result;
  }

  // ---------------------------------------------------------------------------
  // Phase 1: Extract PII dictionary from the statement header
  // ---------------------------------------------------------------------------

  /// Bank statements have a header section (account holder details) followed by
  /// a transaction table.  We parse the header to learn the user's exact PII.
  static Map<String, String> _extractPiiFromHeader(String text) {
    final header = _getHeaderSection(text);
    final pii = <String, String>{};

    // -- Name --
    final nameRe = RegExp(
      r'(?:(?:Account\s*)?Holder[\u2019\u0027]?s?\s*(?:Name)?|'
      r'Customer\s*Name|'
      r'Name\s*of\s*(?:Account\s*)?Holder|'
      r'Name|'
      r'Dear\s+(?:Mr\.?|Mrs\.?|Ms\.?|Dr\.?|Shri\.?|Smt\.?)?)'
      r'\s*:?\s*'
      r"([A-Za-z][A-Za-z\s\.\-']{2,60})",
      caseSensitive: false,
    );
    final nameMatch = nameRe.firstMatch(header);
    if (nameMatch != null) {
      final raw = nameMatch.group(1)!.trim();
      // Trim trailing common words that are not part of the name
      final cleaned = raw.replaceAll(RegExp(r'\s+(Statement|Account|Page|Date|Branch).*', caseSensitive: false), '').trim();
      if (cleaned.length >= 3) pii['name'] = cleaned;
    }

    // -- Account Number --
    final acctRe = RegExp(
      r'(?:Account\s*(?:No\.?|Number|#)|A/?C\s*(?:No\.?)?|Acct\s*(?:No\.?)?)\s*:?\s*(\d[\d\s\-]{5,20}\d)',
      caseSensitive: false,
    );
    final acctMatch = acctRe.firstMatch(header);
    if (acctMatch != null) {
      pii['account_no'] = acctMatch.group(1)!.replaceAll(RegExp(r'[\s\-]'), '');
    }

    // -- Phone / Mobile --
    final phoneRe = RegExp(
      r'(?:Mobile|Phone|Contact\s*(?:No\.?|Number)?|Tel)\s*:?\s*(\+?[\d][\d\s\-\.]{7,16}\d)',
      caseSensitive: false,
    );
    final phoneMatch = phoneRe.firstMatch(header);
    if (phoneMatch != null) {
      pii['phone'] = phoneMatch.group(1)!.replaceAll(RegExp(r'[\s\-\.]'), '');
    }

    // -- CRN / CIF / Customer ID (NEW -- was completely missing) --
    // Capture ALL matching IDs (statement may have both CRN and Customer ID)
    final crnRe = RegExp(
      r'(?:CRN|CIF|CIF\s*(?:No\.?|Number)|'
      r'Customer\s*(?:ID|No\.?|Number|Relationship\s*(?:No\.?|Number))|'
      r'Relationship\s*(?:No\.?|Number)|'
      r'Client\s*(?:ID|No\.?|Code))\s*:?\s*([A-Za-z0-9\-]{4,20})',
      caseSensitive: false,
    );
    final crnMatches = crnRe.allMatches(header).toList();
    final crnValues = <String>[];
    for (final m in crnMatches) {
      final v = m.group(1)!.trim();
      if (v.isNotEmpty) crnValues.add(v);
    }
    if (crnValues.isNotEmpty) {
      pii['crn'] = crnValues.join('|'); // store pipe-separated for multiple values
    }

    // -- PAN --
    final panRe = RegExp(
      r'(?:PAN|PAN\s*(?:No\.?|Number))\s*:?\s*([A-Z]{5}\d{4}[A-Z])',
      caseSensitive: false,
    );
    final panMatch = panRe.firstMatch(header);
    if (panMatch != null) {
      pii['pan'] = panMatch.group(1)!.trim().toUpperCase();
    }

    // -- Email --
    final emailRe = RegExp(
      r'(?:E[\-\s]?mail|Email\s*(?:ID|Address)?)\s*:?\s*([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})',
      caseSensitive: false,
    );
    final emailMatch = emailRe.firstMatch(header);
    if (emailMatch != null) {
      pii['email'] = emailMatch.group(1)!.trim().toLowerCase();
    }

    // -- Aadhaar (labeled) --
    final aadhaarRe = RegExp(
      r'(?:Aadhaar|Aadhar|UID)\s*(?:No\.?|Number)?\s*:?\s*(\d{4}\s?\d{4}\s?\d{4})',
      caseSensitive: false,
    );
    final aadhaarMatch = aadhaarRe.firstMatch(header);
    if (aadhaarMatch != null) {
      pii['aadhaar'] = aadhaarMatch.group(1)!.replaceAll(RegExp(r'\s'), '');
    }

    // -- Address block --
    final addrRe = RegExp(
      r'(?:Address|Correspondence\s*Address|Mailing\s*Address|'
      r'Communication\s*Address|Residential\s*Address|Registered\s*Address)'
      r'\s*:?\s*\n?'
      r'([\s\S]{10,500}?)'
      r'(?=\n\s*\n'
      r'|\n(?:Phone|Mobile|Email|Date|Account|IFSC|Name|Customer|Statement|Branch|PAN|CRN|CIF)\s*:'
      r'|\n\d{2}[-/]\d{2}[-/]\d{2,4}'
      r'|$)',
      caseSensitive: false,
    );
    final addrMatch = addrRe.firstMatch(header);
    if (addrMatch != null) {
      pii['address'] = addrMatch.group(1)!.trim();
    }

    return pii;
  }

  /// Returns the header portion of the statement (before the transaction table).
  /// Uses heuristics: column headers, separator lines, or first date-formatted row.
  static String _getHeaderSection(String text) {
    final lines = text.split('\n');

    // Heuristic 1: Look for transaction table column headers
    final columnHeaderRe = RegExp(
      r'^\s*(Date|Txn\s*Date|Trans(action)?\s*Date|Value\s*Date)'
      r'[\s\|]+.*(Description|Particulars|Narration|Details)'
      r'[\s\|]+.*(Debit|Withdrawal|Dr|Amount|Credit|Deposit|Cr|Balance)',
      caseSensitive: false,
    );

    // Heuristic 2: Separator lines
    final separatorRe = RegExp(r'^[\s]*[-=_]{20,}\s*$');

    // Heuristic 3: First line that starts with a transaction date
    // DD/MM/YYYY, DD-MM-YYYY, DD-Mon-YYYY, YYYY-MM-DD
    final dateStartRe = RegExp(
      r'^\s*(\d{1,2}[-/\.]\d{1,2}[-/\.]\d{2,4}|'
      r'\d{1,2}[-/\s](?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[-/\s]\d{2,4}|'
      r'\d{4}[-/]\d{2}[-/]\d{2})',
      caseSensitive: false,
    );

    int headerEnd = -1;
    bool foundColumnHeader = false;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];

      // Column header found → header ends here
      if (columnHeaderRe.hasMatch(line)) {
        headerEnd = i;
        foundColumnHeader = true;
        break;
      }

      // After first 5 lines, a heavy separator line likely marks the table start
      if (i > 5 && separatorRe.hasMatch(line)) {
        // Check if next non-empty line looks like a date row
        for (int j = i + 1; j < lines.length && j < i + 3; j++) {
          if (dateStartRe.hasMatch(lines[j])) {
            headerEnd = i;
            foundColumnHeader = true;
            break;
          }
        }
        if (foundColumnHeader) break;
      }

      // A line starting with a date (after some header lines) signals transactions
      if (i > 8 && dateStartRe.hasMatch(line)) {
        headerEnd = i;
        break;
      }
    }

    // Fallback: use first 1500 characters or first 40 lines
    if (headerEnd <= 0) {
      final charLimit = text.length < 1500 ? text.length : 1500;
      return text.substring(0, charLimit);
    }

    return lines.sublist(0, headerEnd).join('\n');
  }

  // ---------------------------------------------------------------------------
  // Phase 2: Replace known PII values throughout the entire document
  // ---------------------------------------------------------------------------

  static String _maskFromDictionary(String text, Map<String, String> pii) {
    String result = text;

    // -- Mask address block first (longest match, avoids partial replacements) --
    if (pii.containsKey('address')) {
      final addr = pii['address']!;
      // Replace the exact address text
      result = result.replaceAll(addr, '${_mask}_address');
      // Also mask individual address lines (address may be reformatted across pages)
      for (final line in addr.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.length >= 10) {
          result = result.replaceAll(trimmed, '${_mask}_address');
        }
      }
    }

    // -- Mask user name (case-insensitive, everywhere in document) --
    if (pii.containsKey('name') && pii['name']!.length >= 3) {
      final name = pii['name']!;
      // Replace full name first
      result = result.replaceAll(
        RegExp(RegExp.escape(name), caseSensitive: false),
        '${_mask}_name',
      );
      // Replace individual name parts (first name, last name)
      // Only for parts >= 3 chars to avoid masking initials like "Mr", "Dr"
      final parts = name.split(RegExp(r'\s+'));
      if (parts.length > 1) {
        for (final part in parts) {
          if (part.length >= 3) {
            result = result.replaceAll(
              RegExp(r'\b' + RegExp.escape(part) + r'\b', caseSensitive: false),
              '${_mask}_name',
            );
          }
        }
      }
    }

    // -- Mask account number (exact digits, preserve last 4) --
    if (pii.containsKey('account_no')) {
      final acct = pii['account_no']!;
      if (acct.length >= 6) {
        final last4 = acct.substring(acct.length - 4);
        // Match with or without spaces/dashes between digits
        final acctPattern = acct.split('').map(RegExp.escape).join(r'[\s\-]?');
        result = result.replaceAll(
          RegExp(acctPattern),
          '${_mask}_xxxx$last4',
        );
        // Also match the raw string exactly
        result = result.replaceAll(acct, '${_mask}_xxxx$last4');
      }
    }

    // -- Mask phone number (exact digits, with/without formatting) --
    if (pii.containsKey('phone')) {
      final phone = pii['phone']!;
      if (phone.length >= 8) {
        // Build pattern: each digit with optional separator between them
        // Escape each char to handle + safely
        final escapedDigits = phone.split('').map(RegExp.escape).join(r'[\s\-\.]?');
        // Also match with optional country code prefix (+91, +971, etc.)
        final phonePattern = r'(?:\+[\d]{1,3}[\s\-\.]?)?' + escapedDigits;
        result = result.replaceAll(RegExp(phonePattern), '${_mask}_phone');
        // Also replace the raw digit string as a simple fallback
        result = result.replaceAll(phone, '${_mask}_phone');
      }
    }

    // -- Mask CRN / CIF / Customer ID (may be multiple values) --
    if (pii.containsKey('crn')) {
      for (final crn in pii['crn']!.split('|')) {
        if (crn.length >= 4) {
          result = result.replaceAll(
            RegExp(r'\b' + RegExp.escape(crn) + r'\b'),
            '${_mask}_crn',
          );
        }
      }
    }

    // -- Mask PAN (exact value from header) --
    if (pii.containsKey('pan')) {
      result = result.replaceAll(pii['pan']!, '${_mask}_pan');
    }

    // -- Mask email (exact value from header) --
    if (pii.containsKey('email')) {
      result = result.replaceAll(
        RegExp(RegExp.escape(pii['email']!), caseSensitive: false),
        '${_mask}_email',
      );
    }

    // -- Mask Aadhaar (exact value from header, with/without spaces) --
    if (pii.containsKey('aadhaar')) {
      final aadhaar = pii['aadhaar']!;
      final aadhaarPattern = aadhaar.split('').join(r'\s?');
      result = result.replaceAll(RegExp(aadhaarPattern), '${_mask}_aadhaar');
    }

    return result;
  }

  // ---------------------------------------------------------------------------
  // Phase 3: Universal safety-net patterns (always PII regardless of context)
  // ---------------------------------------------------------------------------

  static String _maskUniversalPatterns(String text, Map<String, String> pii) {
    String result = text;

    // -- PAN format: AAAAA9999A (5 alpha + 4 digit + 1 alpha) --
    // Only if not already masked from Phase 2
    final panRe = RegExp(r'\b([A-Z]{5}\d{4}[A-Z])\b');
    result = result.replaceAllMapped(panRe, (m) {
      final value = m.group(1)!;
      if (value.contains(_mask)) return value;
      return '${_mask}_pan';
    });

    // -- Aadhaar format: 4-4-4 digits (possibly spaced) --
    // Aadhaar is always 12 digits; avoid matching amounts/dates by requiring
    // it to NOT be immediately preceded/followed by other digits or letters.
    final aadhaarRe = RegExp(r'(?<![A-Za-z0-9])(\d{4}\s\d{4}\s\d{4})(?![A-Za-z0-9])');
    result = result.replaceAllMapped(aadhaarRe, (m) {
      final value = m.group(0)!;
      if (value.contains(_mask)) return value;
      return '${_mask}_aadhaar';
    });

    // -- Labeled address blocks (always user's address, even in footers) --
    final addrBlockRe = RegExp(
      r'(Address|Correspondence\s*Address|Mailing\s*Address|'
      r'Communication\s*Address|Residential\s*Address|Registered\s*Address)'
      r'\s*:?\s*\n?'
      r'([\s\S]{10,500}?)'
      r'(?=\n\s*\n'
      r'|\n(?:Phone|Mobile|Email|Date|Account|IFSC|Name|Customer|Statement|Branch|PAN|CRN|CIF)\s*:'
      r'|\n\d{2}[-/]\d{2}[-/]\d{2,4}'
      r'|$)',
      caseSensitive: false,
    );
    result = result.replaceAllMapped(addrBlockRe, (m) {
      final label = m.group(1)!;
      final content = m.group(2)!;
      // Only mask if content doesn't look already masked
      if (content.contains(_mask)) return m.group(0)!;
      return '$label: ${_mask}_address ';
    });

    // -- Labeled PIN / Pincode --
    final pinRe = RegExp(
      r'(PIN|Pincode|P\.?O\.?\s*Code)\s*:?\s*\d{3}\s?\d{3}',
      caseSensitive: false,
    );
    result = result.replaceAll(pinRe, '${_mask}_pin');

    // -- Emails that appear anywhere (not just header-extracted ones) --
    // Only mask if the email looks like the user's (not bank domains)
    final bankDomains = {
      'hdfcbank.com', 'icicibank.com', 'sbi.co.in', 'axisbank.com',
      'kotak.com', 'yesbank.in', 'bankofbaroda.co.in', 'pnb.co.in',
      'canarabank.com', 'unionbankofindia.co.in', 'indusind.com',
      'rbl.bank', 'idfcfirstbank.com', 'sc.com', 'hsbc.co.in',
      'citi.com', 'enbd.com', 'adcb.com', 'fab.com', 'mashreqbank.com',
      'nbad.com', 'rakbank.ae', 'dib.ae',
    };
    final emailAllRe = RegExp(
      r'\b([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})\b',
      caseSensitive: false,
    );
    result = result.replaceAllMapped(emailAllRe, (m) {
      final email = m.group(1)!;
      if (email.contains(_mask)) return email;
      final domain = email.split('@').last.toLowerCase();
      // Don't mask bank emails -- they're not user PII
      if (bankDomains.contains(domain)) return email;
      return '${_mask}_email';
    });

    return result;
  }
}
