import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'debug_logger.dart';

class AccountRecord {
  final int id;
  final String senderEmail;
  final String senderName;
  final String pdfPassword;
  final DateTime createdAt;
  final String displayName;
  final String currency;
  final String geography;

  AccountRecord({
    required this.id,
    required this.senderEmail,
    required this.senderName,
    required this.pdfPassword,
    required this.createdAt,
    this.displayName = '',
    this.currency = '',
    this.geography = '',
  });

  String get displayLabel => displayName.isNotEmpty ? displayName : senderName;

  Map<String, dynamic> toMap() => {
        'id': id,
        'sender_email': senderEmail,
        'sender_name': senderName,
        'pdf_password': pdfPassword,
        'created_at': createdAt.toIso8601String(),
        'display_name': displayName,
        'currency': currency,
        'geography': geography,
      };

  static AccountRecord fromMap(Map<String, dynamic> map) => AccountRecord(
        id: map['id'] as int,
        senderEmail: map['sender_email'] as String,
        senderName: map['sender_name'] as String,
        pdfPassword: map['pdf_password'] as String? ?? '',
        createdAt: DateTime.parse(map['created_at'] as String),
        displayName: map['display_name'] as String? ?? '',
        currency: map['currency'] as String? ?? '',
        geography: map['geography'] as String? ?? '',
      );
}

class StatementRecord {
  final int id;
  final int accountId;
  final int emailSequenceId;
  final String subject;
  final DateTime statementDate;
  final String pdfFilename;
  final String extractedText;
  final int pageCount;
  final DateTime createdAt;

  StatementRecord({
    required this.id,
    required this.accountId,
    required this.emailSequenceId,
    required this.subject,
    required this.statementDate,
    required this.pdfFilename,
    required this.extractedText,
    required this.pageCount,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'account_id': accountId,
        'email_sequence_id': emailSequenceId,
        'subject': subject,
        'statement_date': statementDate.toIso8601String(),
        'pdf_filename': pdfFilename,
        'extracted_text': extractedText,
        'page_count': pageCount,
        'created_at': createdAt.toIso8601String(),
      };

  static StatementRecord fromMap(Map<String, dynamic> map) => StatementRecord(
        id: map['id'] as int,
        accountId: map['account_id'] as int,
        emailSequenceId: map['email_sequence_id'] as int,
        subject: map['subject'] as String,
        statementDate: DateTime.parse(map['statement_date'] as String),
        pdfFilename: map['pdf_filename'] as String,
        extractedText: map['extracted_text'] as String,
        pageCount: map['page_count'] as int,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class TransactionRecord {
  final int id;
  final int statementId;
  final int accountId;
  final DateTime transactionDate;
  final String type;
  final double amount;
  final String currency;
  final String attribute;
  final String category;
  final String spendingClass;
  final String classificationReason;
  final String description;
  final String counterparty;
  final DateTime createdAt;

  TransactionRecord({
    required this.id,
    required this.statementId,
    required this.accountId,
    required this.transactionDate,
    required this.type,
    required this.amount,
    required this.currency,
    required this.attribute,
    required this.category,
    this.spendingClass = 'Unknown',
    this.classificationReason = '',
    required this.description,
    required this.counterparty,
    required this.createdAt,
  });

  static TransactionRecord fromMap(Map<String, dynamic> map) => TransactionRecord(
        id: map['id'] as int,
        statementId: map['statement_id'] as int,
        accountId: map['account_id'] as int,
        transactionDate: DateTime.parse(map['transaction_date'] as String),
        type: map['type'] as String,
        amount: (map['amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? '',
        attribute: map['attribute'] as String? ?? '',
        category: map['category'] as String? ?? '',
        spendingClass: map['spending_class'] as String? ?? 'Unknown',
        classificationReason: map['classification_reason'] as String? ?? '',
        description: map['description'] as String? ?? '',
        counterparty: map['counterparty'] as String? ?? '',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class TransactionRow {
  final int statementId;
  final int accountId;
  final DateTime transactionDate;
  final String type;
  final double amount;
  final String currency;
  final String attribute;
  final String category;
  final String spendingClass;
  final String classificationReason;
  final String description;
  final String counterparty;
  final DateTime createdAt;

  TransactionRow({
    required this.statementId,
    required this.accountId,
    required this.transactionDate,
    required this.type,
    required this.amount,
    required this.currency,
    required this.attribute,
    required this.category,
    this.spendingClass = 'Unknown',
    this.classificationReason = '',
    required this.description,
    required this.counterparty,
    required this.createdAt,
  });
}

class StatementsDatabase {
  static Database? _db;
  static const String _dbName = 'statements.db';
  static const int _version = 10;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _init();
    return _db!;
  }

  static Future<Database> _init() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _version,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onOpen: (db) async {
        // Self-heal for installs where DB was created at v10 but missed later columns.
        await _migrateV7AddSpendingClass(db);
        await _migrateV10AddClassificationReason(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createTransactionTable(db);
        if (oldVersion < 3) await _migrateV3AccountColumns(db);
        if (oldVersion < 4) await _createBudgetTable(db);
        if (oldVersion < 5) await _createNetWorthTables(db);
        if (oldVersion < 6) await _createGoalsAndSnapshotTables(db);
        if (oldVersion < 7) await _migrateV7AddSpendingClass(db);
        if (oldVersion < 8) await _createBudgetRuleTable(db);
        if (oldVersion < 9) await _createBudgetRolloverTable(db);
        if (oldVersion < 10) await _migrateV10AddClassificationReason(db);
      },
    );
  }

  static Future<void> _createTables(Database db) async {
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
    await db.execute('''
      CREATE TABLE statement (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL,
        email_sequence_id INTEGER NOT NULL,
        subject TEXT NOT NULL,
        statement_date TEXT NOT NULL,
        pdf_filename TEXT NOT NULL,
        extracted_text TEXT NOT NULL,
        page_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (account_id) REFERENCES account(id) ON DELETE CASCADE,
        UNIQUE(account_id, email_sequence_id)
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_statement_account ON statement(account_id)');
    await _createTransactionTable(db);
    await _createBudgetTable(db);
    await _createBudgetRuleTable(db);
    await _createBudgetRolloverTable(db);
    await _createNetWorthTables(db);
    await _createGoalsAndSnapshotTables(db);
  }

  static Future<void> _createGoalsAndSnapshotTables(Database db) async {
    // Financial goals
    await db.execute('''
      CREATE TABLE IF NOT EXISTS financial_goal (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        current_amount REAL NOT NULL DEFAULT 0,
        target_date TEXT,
        category TEXT NOT NULL DEFAULT 'savings',
        status TEXT NOT NULL DEFAULT 'active',
        icon TEXT DEFAULT 'savings',
        color TEXT DEFAULT '#6366F1',
        created_at TEXT NOT NULL
      )
    ''');
    // Net worth daily snapshots
    await db.execute('''
      CREATE TABLE IF NOT EXISTS net_worth_snapshot (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL UNIQUE,
        net_worth REAL NOT NULL,
        total_assets REAL NOT NULL,
        total_liabilities REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        created_at TEXT NOT NULL
      )
    ''');
    // Recurring transactions (detected patterns)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_transaction (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        description TEXT NOT NULL,
        counterparty TEXT,
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        frequency TEXT NOT NULL DEFAULT 'monthly',
        category TEXT,
        attribute TEXT,
        type TEXT NOT NULL DEFAULT 'Debit',
        last_occurrence TEXT,
        next_expected TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createNetWorthTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS account_balance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL,
        balance REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        as_of_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (account_id) REFERENCES account(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS manual_asset (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        type TEXT NOT NULL DEFAULT 'Other',
        as_of_date TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS manual_liability (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        type TEXT NOT NULL DEFAULT 'Other',
        as_of_date TEXT,
        created_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createTransactionTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS finance_transaction (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        statement_id INTEGER NOT NULL,
        account_id INTEGER NOT NULL,
        transaction_date TEXT NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        currency TEXT DEFAULT '',
        attribute TEXT DEFAULT '',
        category TEXT DEFAULT '',
        spending_class TEXT DEFAULT 'Unknown',
        classification_reason TEXT DEFAULT '',
        description TEXT DEFAULT '',
        counterparty TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (statement_id) REFERENCES statement(id) ON DELETE CASCADE,
        FOREIGN KEY (account_id) REFERENCES account(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transaction_statement ON finance_transaction(statement_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transaction_account ON finance_transaction(account_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transaction_date ON finance_transaction(transaction_date)');
  }

  static Future<void> _migrateV3AccountColumns(Database db) async {
    try {
      await db.execute('ALTER TABLE account ADD COLUMN display_name TEXT DEFAULT ""');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE account ADD COLUMN currency TEXT DEFAULT ""');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE account ADD COLUMN geography TEXT DEFAULT ""');
    } catch (_) {}
  }

  static Future<void> _migrateV7AddSpendingClass(Database db) async {
    try {
      await db.execute("ALTER TABLE finance_transaction ADD COLUMN spending_class TEXT DEFAULT 'Unknown'");
    } catch (_) {}
  }

  static Future<void> _migrateV10AddClassificationReason(Database db) async {
    try {
      await db.execute("ALTER TABLE finance_transaction ADD COLUMN classification_reason TEXT DEFAULT ''");
    } catch (_) {}
  }

  static Future<void> _createBudgetTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budget (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bucket TEXT NOT NULL,
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        created_at TEXT NOT NULL,
        UNIQUE(bucket)
      )
    ''');
  }

  static Future<void> _createBudgetRuleTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budget_rule (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bucket TEXT NOT NULL,
        rule_type TEXT NOT NULL DEFAULT 'percentage',
        value REAL NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        UNIQUE(bucket)
      )
    ''');
  }

  static Future<void> _createBudgetRolloverTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budget_rollover (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bucket TEXT NOT NULL,
        period_key TEXT NOT NULL,
        carry_amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        created_at TEXT NOT NULL,
        UNIQUE(bucket, period_key)
      )
    ''');
  }

  static Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }

  // --- Account ---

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

  static Future<void> updateAccountPassword(int accountId, String password) async {
    final db = await database;
    await db.update(
      'account',
      {'pdf_password': password},
      where: 'id = ?',
      whereArgs: [accountId],
    );
  }

  static Future<void> updateAccountMetadata(int accountId, {String? displayName, String? currency, String? geography}) async {
    final db = await database;
    final m = <String, dynamic>{};
    if (displayName != null) m['display_name'] = displayName;
    if (currency != null) m['currency'] = currency;
    if (geography != null) m['geography'] = geography;
    if (m.isEmpty) return;
    await db.update('account', m, where: 'id = ?', whereArgs: [accountId]);
  }

  static Future<List<AccountRecord>> getAccounts() async {
    final db = await database;
    final maps = await db.query('account', orderBy: 'sender_name ASC');
    return maps.map((m) => AccountRecord.fromMap(m)).toList();
  }

  static Future<int> getStatementCountForAccount(int accountId) async {
    final db = await database;
    final r = await db.rawQuery(
      'SELECT COUNT(*) as c FROM statement WHERE account_id = ?',
      [accountId],
    );
    return Sqflite.firstIntValue(r) ?? 0;
  }

  static Future<DateTime?> getLastStatementDateForAccount(int accountId) async {
    final db = await database;
    final maps = await db.query(
      'statement',
      columns: ['statement_date'],
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'statement_date DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return DateTime.tryParse(maps.first['statement_date'] as String);
  }

  static Future<Set<int>> getExtractedEmailIds(String senderEmail) async {
    final acc = await getAccountByEmail(senderEmail);
    if (acc == null) return {};
    final db = await database;
    final maps = await db.query(
      'statement',
      columns: ['email_sequence_id'],
      where: 'account_id = ?',
      whereArgs: [acc.id],
    );
    return maps.map((m) => m['email_sequence_id'] as int).toSet();
  }

  static Future<void> deleteAccountAndStatements(int accountId) async {
    final db = await database;
    await db.delete('finance_transaction', where: 'account_id = ?', whereArgs: [accountId]);
    await db.delete('statement', where: 'account_id = ?', whereArgs: [accountId]);
    await db.delete('account', where: 'id = ?', whereArgs: [accountId]);
  }

  // --- Transactions (Phase 2) ---

  static Future<void> insertTransactions(List<TransactionRow> rows) async {
    if (rows.isEmpty) {
      await DebugLogger.instance.logDatabase('insertTransactions called with empty list');
      return;
    }
    
    await DebugLogger.instance.logDatabase('Inserting transactions', data: {
      'count': rows.length,
      'first_date': rows.first.transactionDate.toIso8601String(),
      'last_date': rows.last.transactionDate.toIso8601String(),
      'sample_description': rows.first.description.length > 50 
          ? rows.first.description.substring(0, 50) 
          : rows.first.description,
    });
    
    final db = await database;
    for (final row in rows) {
      await db.insert('finance_transaction', {
        'statement_id': row.statementId,
        'account_id': row.accountId,
        'transaction_date': row.transactionDate.toIso8601String(),
        'type': row.type,
        'amount': row.amount,
        'currency': row.currency,
        'attribute': row.attribute,
        'category': row.category,
        'spending_class': row.spendingClass,
        'classification_reason': row.classificationReason,
        'description': row.description,
        'counterparty': row.counterparty,
        'created_at': row.createdAt.toIso8601String(),
      });
    }
    
    await DebugLogger.instance.logDatabase('Transactions inserted successfully', data: {
      'count': rows.length,
    });
  }

  static Future<void> deleteTransactionsForStatement(int statementId) async {
    final db = await database;
    await db.delete('finance_transaction', where: 'statement_id = ?', whereArgs: [statementId]);
  }

  static Future<void> deleteAllTransactions() async {
    final db = await database;
    await db.delete('finance_transaction');
  }

  static Future<void> updateTransaction(TransactionRecord t) async {
    final db = await database;
    await db.update(
      'finance_transaction',
      {
        'transaction_date': t.transactionDate.toIso8601String(),
        'type': t.type,
        'amount': t.amount,
        'currency': t.currency,
        'attribute': t.attribute,
        'category': t.category,
        'spending_class': t.spendingClass,
        'description': t.description,
        'counterparty': t.counterparty,
      },
      where: 'id = ?',
      whereArgs: [t.id],
    );
  }

  static Future<TransactionRecord?> getTransactionById(int id) async {
    final db = await database;
    final maps = await db.query('finance_transaction', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return TransactionRecord.fromMap(maps.first);
  }

  static Future<List<TransactionRecord>> getTransactionsForAccount(int accountId) async {
    final db = await database;
    final maps = await db.query(
      'finance_transaction',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'transaction_date DESC',
    );
    return maps.map((m) => TransactionRecord.fromMap(m)).toList();
  }

  static Future<List<TransactionRecord>> getAllTransactions() async {
    await DebugLogger.instance.logDatabase('getAllTransactions called');
    final db = await database;
    final maps = await db.query(
      'finance_transaction',
      orderBy: 'transaction_date DESC, id DESC',
    );
    await DebugLogger.instance.logDatabase('getAllTransactions result', data: {
      'count': maps.length,
    });
    return maps.map((m) => TransactionRecord.fromMap(m)).toList();
  }

  /// Paginated list (no filters). Use for View Transactions "Load more".
  static Future<List<TransactionRecord>> getTransactionsPaginated({
    required int limit,
    required int offset,
  }) async {
    final db = await database;
    final maps = await db.query(
      'finance_transaction',
      orderBy: 'transaction_date DESC, id DESC',
      limit: limit,
      offset: offset,
    );
    return maps.map((m) => TransactionRecord.fromMap(m)).toList();
  }

  /// Filter: dateFrom/dateTo (inclusive), accountId, category (exact), type (exact), keyword (description/counterparty).
  /// Optional [limit] and [offset] for pagination.
  static Future<List<TransactionRecord>> getTransactionsFiltered({
    DateTime? dateFrom,
    DateTime? dateTo,
    int? accountId,
    String? category,
    String? attribute,
    String? type,
    String? keyword,
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <dynamic>[];
    if (dateFrom != null) {
      where.add('transaction_date >= ?');
      args.add(dateFrom.toIso8601String().substring(0, 10));
    }
    if (dateTo != null) {
      where.add('transaction_date <= ?');
      args.add(dateTo.toIso8601String().substring(0, 10));
    }
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    if (category != null && category.isNotEmpty) {
      where.add('category = ?');
      args.add(category);
    }
    if (attribute != null && attribute.isNotEmpty) {
      where.add('attribute = ?');
      args.add(attribute);
    }
    if (type != null && type.isNotEmpty) {
      where.add('type = ?');
      args.add(type);
    }
    if (keyword != null && keyword.isNotEmpty) {
      where.add('(description LIKE ? OR counterparty LIKE ?)');
      args.add('%$keyword%');
      args.add('%$keyword%');
    }
    final whereClause = where.isEmpty ? null : where.join(' AND ');
    var query = 'SELECT * FROM finance_transaction';
    if (whereClause != null) query += ' WHERE $whereClause';
    query += ' ORDER BY transaction_date DESC, id DESC';
    if (limit != null) query += ' LIMIT $limit';
    if (offset != null) query += ' OFFSET $offset';
    final maps = await db.rawQuery(query, args.isEmpty ? null : args);
    return maps.map((m) => TransactionRecord.fromMap(m)).toList();
  }

  /// Total count for current filter set (same params as getTransactionsFiltered, without limit/offset).
  static Future<int> getTransactionsFilteredCount({
    DateTime? dateFrom,
    DateTime? dateTo,
    int? accountId,
    String? category,
    String? attribute,
    String? type,
    String? keyword,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <dynamic>[];
    if (dateFrom != null) {
      where.add('transaction_date >= ?');
      args.add(dateFrom.toIso8601String().substring(0, 10));
    }
    if (dateTo != null) {
      where.add('transaction_date <= ?');
      args.add(dateTo.toIso8601String().substring(0, 10));
    }
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    if (category != null && category.isNotEmpty) {
      where.add('category = ?');
      args.add(category);
    }
    if (attribute != null && attribute.isNotEmpty) {
      where.add('attribute = ?');
      args.add(attribute);
    }
    if (type != null && type.isNotEmpty) {
      where.add('type = ?');
      args.add(type);
    }
    if (keyword != null && keyword.isNotEmpty) {
      where.add('(description LIKE ? OR counterparty LIKE ?)');
      args.add('%$keyword%');
      args.add('%$keyword%');
    }
    final whereClause = where.isEmpty ? null : where.join(' AND ');
    final result = await db.rawQuery(
      'SELECT COUNT(*) as c FROM finance_transaction${whereClause != null ? ' WHERE $whereClause' : ''}',
      args.isEmpty ? null : args,
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Sum amount by category for given period. type: Credit/Debit or null for both.
  static Future<Map<String, double>> getSpendingByCategory({
    required DateTime dateFrom,
    required DateTime dateTo,
    String? type,
    int? accountId,
  }) async {
    final db = await database;
    final where = ['transaction_date >= ?', 'transaction_date <= ?'];
    final args = <dynamic>[
      dateFrom.toIso8601String().substring(0, 10),
      dateTo.toIso8601String().substring(0, 10),
    ];
    if (type != null && type.isNotEmpty) {
      where.add('type = ?');
      args.add(type);
    }
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    final maps = await db.rawQuery(
      'SELECT category, SUM(amount) as total FROM finance_transaction WHERE ${where.join(' AND ')} GROUP BY category ORDER BY total DESC',
      args,
    );
    return {for (final m in maps) (m['category'] as String? ?? 'Uncategorized'): (m['total'] as num?)?.toDouble() ?? 0};
  }

  /// Sum amount by account for given period. type: Credit/Debit or null for both.
  static Future<Map<int, double>> getSpendingByAccount({
    required DateTime dateFrom,
    required DateTime dateTo,
    String? type,
  }) async {
    final db = await database;
    final where = ['transaction_date >= ?', 'transaction_date <= ?'];
    final args = <dynamic>[
      dateFrom.toIso8601String().substring(0, 10),
      dateTo.toIso8601String().substring(0, 10),
    ];
    if (type != null && type.isNotEmpty) {
      where.add('type = ?');
      args.add(type);
    }
    final maps = await db.rawQuery(
      'SELECT account_id, SUM(amount) as total FROM finance_transaction WHERE ${where.join(' AND ')} GROUP BY account_id ORDER BY total DESC',
      args,
    );
    return {for (final m in maps) m['account_id'] as int: (m['total'] as num?)?.toDouble() ?? 0};
  }

  /// Income (Credit sum) and Expense (Debit sum) for period.
  static Future<({double income, double expense})> getIncomeAndExpense({
    required DateTime dateFrom,
    required DateTime dateTo,
    int? accountId,
  }) async {
    final db = await database;
    final where = ['transaction_date >= ?', 'transaction_date <= ?'];
    final args = <dynamic>[
      dateFrom.toIso8601String().substring(0, 10),
      dateTo.toIso8601String().substring(0, 10),
    ];
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    final w = where.join(' AND ');
    final credit = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) as s FROM finance_transaction WHERE $w AND (LOWER(type) LIKE ? OR type = ?)',
      [...args, '%credit%', 'Credit'],
    );
    final debit = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) as s FROM finance_transaction WHERE $w AND (LOWER(type) LIKE ? OR type = ?)',
      [...args, '%debit%', 'Debit'],
    );
    final income = (credit.isNotEmpty && credit.first['s'] != null) ? (credit.first['s'] as num).toDouble() : 0.0;
    final expense = (debit.isNotEmpty && debit.first['s'] != null) ? (debit.first['s'] as num).toDouble() : 0.0;
    return (income: income, expense: expense);
  }

  /// Monthly totals for trend (e.g. last 12 months). Returns map of "yyyy-MM" -> total amount (by type: Credit/Debit or null for net).
  static Future<Map<String, double>> getMonthlyTrend({
    required DateTime dateFrom,
    required DateTime dateTo,
    String? type,
    int? accountId,
  }) async {
    final db = await database;
    final where = ['transaction_date >= ?', 'transaction_date <= ?'];
    final args = <dynamic>[
      dateFrom.toIso8601String().substring(0, 10),
      dateTo.toIso8601String().substring(0, 10),
    ];
    if (type != null && type.isNotEmpty) {
      where.add('type = ?');
      args.add(type);
    }
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    final maps = await db.rawQuery(
      "SELECT strftime('%Y-%m', transaction_date) as month, SUM(amount) as total FROM finance_transaction WHERE ${where.join(' AND ')} GROUP BY month ORDER BY month",
      args,
    );
    return {for (final m in maps) m['month'] as String: (m['total'] as num?)?.toDouble() ?? 0};
  }

  static Future<int> getTransactionCount() async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) as c FROM finance_transaction');
    return Sqflite.firstIntValue(r) ?? 0;
  }

  static Future<List<StatementRecord>> getAllStatementsWithText() async {
    final db = await database;
    final maps = await db.query(
      'statement',
      orderBy: 'account_id, statement_date DESC',
    );
    return maps.map((m) => StatementRecord.fromMap(m)).toList();
  }

  /// Returns statements that do not have any parsed transactions yet.
  /// Used for incremental Gemini analysis to avoid reprocessing all history.
  static Future<List<StatementRecord>> getStatementsWithoutTransactions() async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT s.*
      FROM statement s
      LEFT JOIN finance_transaction t ON t.statement_id = s.id
      WHERE t.id IS NULL
      ORDER BY s.statement_date DESC, s.id DESC
    ''');
    return maps.map((m) => StatementRecord.fromMap(m)).toList();
  }

  static Future<StatementRecord?> getStatementById(int id) async {
    final db = await database;
    final maps = await db.query('statement', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return StatementRecord.fromMap(maps.first);
  }

  // --- Statements ---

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

  // --- Budget (Phase 4) ---

  static Future<List<BudgetRecord>> getAllBudgets() async {
    final db = await database;
    final maps = await db.query('budget', orderBy: 'bucket');
    return maps.map((m) => BudgetRecord.fromMap(m)).toList();
  }

  static Future<void> upsertBudget(String bucket, double amount, String currency) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final count = await db.update(
      'budget',
      {'amount': amount, 'currency': currency},
      where: 'bucket = ?',
      whereArgs: [bucket],
    );
    if (count == 0) {
      await db.insert('budget', {
        'bucket': bucket,
        'amount': amount,
        'currency': currency,
        'created_at': now,
      });
    }
  }

  static Future<void> deleteBudget(String bucket) async {
    final db = await database;
    await db.delete('budget', where: 'bucket = ?', whereArgs: [bucket]);
  }

  // --- Budget rules ---

  static Future<List<BudgetRuleRecord>> getAllBudgetRules() async {
    final db = await database;
    final maps = await db.query('budget_rule', where: 'is_active = 1', orderBy: 'bucket');
    return maps.map((m) => BudgetRuleRecord.fromMap(m)).toList();
  }

  static Future<void> upsertBudgetRule(String bucket, String ruleType, double value) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final count = await db.update(
      'budget_rule',
      {'rule_type': ruleType, 'value': value, 'is_active': 1},
      where: 'bucket = ?',
      whereArgs: [bucket],
    );
    if (count == 0) {
      await db.insert('budget_rule', {
        'bucket': bucket,
        'rule_type': ruleType,
        'value': value,
        'is_active': 1,
        'created_at': now,
      });
    }
  }

  static Future<void> deleteBudgetRule(String bucket) async {
    final db = await database;
    await db.update('budget_rule', {'is_active': 0}, where: 'bucket = ?', whereArgs: [bucket]);
  }

  // --- Budget rollover ---

  /// Get all rollovers for a given period (e.g. '2025-01').
  static Future<List<BudgetRolloverRecord>> getRolloversForPeriod(String periodKey) async {
    final db = await database;
    final maps = await db.query('budget_rollover', where: 'period_key = ?', whereArgs: [periodKey]);
    return maps.map((m) => BudgetRolloverRecord.fromMap(m)).toList();
  }

  /// Get rollover for a specific bucket and period.
  static Future<BudgetRolloverRecord?> getRollover(String bucket, String periodKey) async {
    final db = await database;
    final maps = await db.query('budget_rollover',
        where: 'bucket = ? AND period_key = ?', whereArgs: [bucket, periodKey]);
    if (maps.isEmpty) return null;
    return BudgetRolloverRecord.fromMap(maps.first);
  }

  /// Upsert rollover for a bucket and period.
  static Future<void> upsertRollover(String bucket, String periodKey, double carryAmount, String currency) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final count = await db.update(
      'budget_rollover',
      {'carry_amount': carryAmount, 'currency': currency},
      where: 'bucket = ? AND period_key = ?',
      whereArgs: [bucket, periodKey],
    );
    if (count == 0) {
      await db.insert('budget_rollover', {
        'bucket': bucket,
        'period_key': periodKey,
        'carry_amount': carryAmount,
        'currency': currency,
        'created_at': now,
      });
    }
  }

  /// Delete rollover for a bucket and period.
  static Future<void> deleteRollover(String bucket, String periodKey) async {
    final db = await database;
    await db.delete('budget_rollover',
        where: 'bucket = ? AND period_key = ?', whereArgs: [bucket, periodKey]);
  }

  // --- Net worth (Phase 5) ---

  static Future<void> setAccountBalance(int accountId, double balance, String currency, DateTime asOfDate) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final dateStr = asOfDate.toIso8601String().substring(0, 10);
    await db.insert('account_balance', {
      'account_id': accountId,
      'balance': balance,
      'currency': currency,
      'as_of_date': dateStr,
      'created_at': now,
    });
  }

  /// Latest balance per account (most recent as_of_date per account_id).
  static Future<Map<int, AccountBalanceRecord>> getLatestAccountBalances() async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT ab.* FROM account_balance ab
      INNER JOIN (SELECT account_id, MAX(as_of_date) as md FROM account_balance GROUP BY account_id) t
      ON ab.account_id = t.account_id AND ab.as_of_date = t.md
      ORDER BY ab.account_id
    ''');
    final result = <int, AccountBalanceRecord>{};
    for (final m in maps) {
      final r = AccountBalanceRecord.fromMap(m as Map<String, dynamic>);
      result[r.accountId] = r;
    }
    return result;
  }

  static Future<List<ManualAssetRecord>> getManualAssets() async {
    final db = await database;
    final maps = await db.query('manual_asset', orderBy: 'type, name');
    return maps.map((m) => ManualAssetRecord.fromMap(m)).toList();
  }

  static Future<int> insertManualAsset(ManualAssetRecord a) async {
    final db = await database;
    return db.insert('manual_asset', {
      'name': a.name,
      'amount': a.amount,
      'currency': a.currency,
      'type': a.type,
      'as_of_date': a.asOfDate?.toIso8601String().substring(0, 10),
      'created_at': a.createdAt.toIso8601String(),
    });
  }

  static Future<void> updateManualAsset(ManualAssetRecord a) async {
    final db = await database;
    await db.update('manual_asset', {
      'name': a.name,
      'amount': a.amount,
      'currency': a.currency,
      'type': a.type,
      'as_of_date': a.asOfDate?.toIso8601String().substring(0, 10),
    }, where: 'id = ?', whereArgs: [a.id]);
  }

  static Future<void> deleteManualAsset(int id) async {
    final db = await database;
    await db.delete('manual_asset', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<ManualLiabilityRecord>> getManualLiabilities() async {
    final db = await database;
    final maps = await db.query('manual_liability', orderBy: 'type, name');
    return maps.map((m) => ManualLiabilityRecord.fromMap(m)).toList();
  }

  static Future<int> insertManualLiability(ManualLiabilityRecord l) async {
    final db = await database;
    return db.insert('manual_liability', {
      'name': l.name,
      'amount': l.amount,
      'currency': l.currency,
      'type': l.type,
      'as_of_date': l.asOfDate?.toIso8601String().substring(0, 10),
      'created_at': l.createdAt.toIso8601String(),
    });
  }

  static Future<void> updateManualLiability(ManualLiabilityRecord l) async {
    final db = await database;
    await db.update('manual_liability', {
      'name': l.name,
      'amount': l.amount,
      'currency': l.currency,
      'type': l.type,
      'as_of_date': l.asOfDate?.toIso8601String().substring(0, 10),
    }, where: 'id = ?', whereArgs: [l.id]);
  }

  static Future<void> deleteManualLiability(int id) async {
    final db = await database;
    await db.delete('manual_liability', where: 'id = ?', whereArgs: [id]);
  }

  // --- Financial Goals ---

  static Future<List<FinancialGoalRecord>> getAllGoals() async {
    final db = await database;
    final maps = await db.query('financial_goal', orderBy: 'status ASC, target_date ASC');
    return maps.map((m) => FinancialGoalRecord.fromMap(m)).toList();
  }

  static Future<List<FinancialGoalRecord>> getActiveGoals() async {
    final db = await database;
    final maps = await db.query('financial_goal', where: 'status = ?', whereArgs: ['active'], orderBy: 'target_date ASC');
    return maps.map((m) => FinancialGoalRecord.fromMap(m)).toList();
  }

  static Future<int> insertGoal(FinancialGoalRecord goal) async {
    final db = await database;
    return db.insert('financial_goal', {
      'name': goal.name,
      'target_amount': goal.targetAmount,
      'current_amount': goal.currentAmount,
      'target_date': goal.targetDate?.toIso8601String().substring(0, 10),
      'category': goal.category,
      'status': goal.status,
      'icon': goal.icon,
      'color': goal.color,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> updateGoal(FinancialGoalRecord goal) async {
    final db = await database;
    await db.update('financial_goal', {
      'name': goal.name,
      'target_amount': goal.targetAmount,
      'current_amount': goal.currentAmount,
      'target_date': goal.targetDate?.toIso8601String().substring(0, 10),
      'category': goal.category,
      'status': goal.status,
      'icon': goal.icon,
      'color': goal.color,
    }, where: 'id = ?', whereArgs: [goal.id]);
  }

  static Future<void> updateGoalProgress(int goalId, double currentAmount) async {
    final db = await database;
    await db.update('financial_goal', {'current_amount': currentAmount}, where: 'id = ?', whereArgs: [goalId]);
  }

  static Future<void> updateGoalStatus(int goalId, String status) async {
    final db = await database;
    await db.update('financial_goal', {'status': status}, where: 'id = ?', whereArgs: [goalId]);
  }

  static Future<void> deleteGoal(int id) async {
    final db = await database;
    await db.delete('financial_goal', where: 'id = ?', whereArgs: [id]);
  }

  // --- Net Worth Snapshots ---

  static Future<void> saveNetWorthSnapshot({
    required double netWorth,
    required double totalAssets,
    required double totalLiabilities,
    required String currency,
  }) async {
    final db = await database;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final now = DateTime.now().toIso8601String();
    // Upsert: replace if exists for today
    await db.insert(
      'net_worth_snapshot',
      {
        'date': today,
        'net_worth': netWorth,
        'total_assets': totalAssets,
        'total_liabilities': totalLiabilities,
        'currency': currency,
        'created_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<List<NetWorthSnapshotRecord>> getNetWorthSnapshots({int? limit}) async {
    final db = await database;
    final maps = await db.query('net_worth_snapshot', orderBy: 'date DESC', limit: limit);
    return maps.map((m) => NetWorthSnapshotRecord.fromMap(m)).toList();
  }

  static Future<List<NetWorthSnapshotRecord>> getNetWorthSnapshotsInRange({
    required DateTime dateFrom,
    required DateTime dateTo,
  }) async {
    final db = await database;
    final maps = await db.query(
      'net_worth_snapshot',
      where: 'date >= ? AND date <= ?',
      whereArgs: [dateFrom.toIso8601String().substring(0, 10), dateTo.toIso8601String().substring(0, 10)],
      orderBy: 'date ASC',
    );
    return maps.map((m) => NetWorthSnapshotRecord.fromMap(m)).toList();
  }

  // --- Recurring Transactions ---

  static Future<List<RecurringTransactionRecord>> getRecurringTransactions({bool activeOnly = true}) async {
    final db = await database;
    final maps = await db.query(
      'recurring_transaction',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'next_expected ASC',
    );
    return maps.map((m) => RecurringTransactionRecord.fromMap(m)).toList();
  }

  static Future<int> insertRecurringTransaction(RecurringTransactionRecord rec) async {
    final db = await database;
    return db.insert('recurring_transaction', {
      'description': rec.description,
      'counterparty': rec.counterparty,
      'amount': rec.amount,
      'currency': rec.currency,
      'frequency': rec.frequency,
      'category': rec.category,
      'attribute': rec.attribute,
      'type': rec.type,
      'last_occurrence': rec.lastOccurrence?.toIso8601String().substring(0, 10),
      'next_expected': rec.nextExpected?.toIso8601String().substring(0, 10),
      'is_active': rec.isActive ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> updateRecurringTransaction(RecurringTransactionRecord rec) async {
    final db = await database;
    await db.update('recurring_transaction', {
      'description': rec.description,
      'counterparty': rec.counterparty,
      'amount': rec.amount,
      'currency': rec.currency,
      'frequency': rec.frequency,
      'category': rec.category,
      'attribute': rec.attribute,
      'type': rec.type,
      'last_occurrence': rec.lastOccurrence?.toIso8601String().substring(0, 10),
      'next_expected': rec.nextExpected?.toIso8601String().substring(0, 10),
      'is_active': rec.isActive ? 1 : 0,
    }, where: 'id = ?', whereArgs: [rec.id]);
  }

  static Future<void> deleteRecurringTransaction(int id) async {
    final db = await database;
    await db.delete('recurring_transaction', where: 'id = ?', whereArgs: [id]);
  }

  /// Detects recurring transactions from transaction history.
  /// Groups by similar description/counterparty and amount, then identifies patterns.
  static Future<List<({String description, String? counterparty, double amount, String currency, int count, String frequency})>> detectRecurringPatterns() async {
    final db = await database;
    // Group transactions by rounded amount and description prefix
    final maps = await db.rawQuery('''
      SELECT 
        SUBSTR(description, 1, 30) as desc_prefix,
        counterparty,
        ROUND(amount, 0) as rounded_amount,
        currency,
        COUNT(*) as occurrences,
        MIN(transaction_date) as first_date,
        MAX(transaction_date) as last_date
      FROM finance_transaction
      WHERE (LOWER(type) = 'debit' OR LOWER(type) = 'credit')
        AND LOWER(COALESCE(type, '')) != 'transfer'
        AND COALESCE(attribute, '') NOT IN ('Transfer', 'Internal Transfer', 'Credit Card Payment')
      GROUP BY desc_prefix, ROUND(amount, 0), currency
      HAVING COUNT(*) >= 2
      ORDER BY occurrences DESC
    ''');
    
    final results = <({String description, String? counterparty, double amount, String currency, int count, String frequency})>[];
    for (final m in maps) {
      final first = DateTime.tryParse(m['first_date'] as String? ?? '');
      final last = DateTime.tryParse(m['last_date'] as String? ?? '');
      String frequency = 'monthly';
      if (first != null && last != null) {
        final days = last.difference(first).inDays;
        final count = m['occurrences'] as int;
        if (count > 1) {
          final avgDays = days / (count - 1);
          if (avgDays <= 10) frequency = 'weekly';
          else if (avgDays <= 40) frequency = 'monthly';
          else if (avgDays <= 100) frequency = 'quarterly';
          else frequency = 'yearly';
        }
      }
      results.add((
        description: m['desc_prefix'] as String? ?? '',
        counterparty: m['counterparty'] as String?,
        amount: (m['rounded_amount'] as num?)?.toDouble() ?? 0,
        currency: m['currency'] as String? ?? 'INR',
        count: m['occurrences'] as int,
        frequency: frequency,
      ));
    }
    return results;
  }
}

class AccountBalanceRecord {
  final int id;
  final int accountId;
  final double balance;
  final String currency;
  final DateTime asOfDate;
  final DateTime createdAt;

  AccountBalanceRecord({
    required this.id,
    required this.accountId,
    required this.balance,
    required this.currency,
    required this.asOfDate,
    required this.createdAt,
  });

  static AccountBalanceRecord fromMap(Map<String, dynamic> map) => AccountBalanceRecord(
        id: map['id'] as int,
        accountId: map['account_id'] as int,
        balance: (map['balance'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        asOfDate: DateTime.parse(map['as_of_date'] as String),
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class ManualAssetRecord {
  final int id;
  final String name;
  final double amount;
  final String currency;
  final String type;
  final DateTime? asOfDate;
  final DateTime createdAt;

  ManualAssetRecord({
    required this.id,
    required this.name,
    required this.amount,
    required this.currency,
    required this.type,
    this.asOfDate,
    required this.createdAt,
  });

  static ManualAssetRecord fromMap(Map<String, dynamic> map) => ManualAssetRecord(
        id: map['id'] as int,
        name: map['name'] as String,
        amount: (map['amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        type: map['type'] as String? ?? 'Other',
        asOfDate: map['as_of_date'] != null ? DateTime.tryParse(map['as_of_date'] as String) : null,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class ManualLiabilityRecord {
  final int id;
  final String name;
  final double amount;
  final String currency;
  final String type;
  final DateTime? asOfDate;
  final DateTime createdAt;

  ManualLiabilityRecord({
    required this.id,
    required this.name,
    required this.amount,
    required this.currency,
    required this.type,
    this.asOfDate,
    required this.createdAt,
  });

  static ManualLiabilityRecord fromMap(Map<String, dynamic> map) => ManualLiabilityRecord(
        id: map['id'] as int,
        name: map['name'] as String,
        amount: (map['amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        type: map['type'] as String? ?? 'Other',
        asOfDate: map['as_of_date'] != null ? DateTime.tryParse(map['as_of_date'] as String) : null,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class BudgetRecord {
  final int id;
  final String bucket;
  final double amount;
  final String currency;
  final DateTime createdAt;

  BudgetRecord({
    required this.id,
    required this.bucket,
    required this.amount,
    required this.currency,
    required this.createdAt,
  });

  static BudgetRecord fromMap(Map<String, dynamic> map) => BudgetRecord(
        id: map['id'] as int,
        bucket: map['bucket'] as String,
        amount: (map['amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class BudgetRuleRecord {
  final int id;
  final String bucket;
  final String ruleType; // 'percentage' | 'fixed'
  final double value;
  final bool isActive;
  final DateTime createdAt;

  BudgetRuleRecord({
    required this.id,
    required this.bucket,
    required this.ruleType,
    required this.value,
    required this.isActive,
    required this.createdAt,
  });

  static BudgetRuleRecord fromMap(Map<String, dynamic> map) => BudgetRuleRecord(
        id: map['id'] as int,
        bucket: map['bucket'] as String,
        ruleType: map['rule_type'] as String? ?? 'percentage',
        value: (map['value'] as num).toDouble(),
        isActive: (map['is_active'] as int?) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class BudgetRolloverRecord {
  final int id;
  final String bucket;
  final String periodKey; // e.g. '2025-01'
  final double carryAmount; // positive = surplus, negative = deficit
  final String currency;
  final DateTime createdAt;

  BudgetRolloverRecord({
    required this.id,
    required this.bucket,
    required this.periodKey,
    required this.carryAmount,
    required this.currency,
    required this.createdAt,
  });

  static BudgetRolloverRecord fromMap(Map<String, dynamic> map) => BudgetRolloverRecord(
        id: map['id'] as int,
        bucket: map['bucket'] as String,
        periodKey: map['period_key'] as String,
        carryAmount: (map['carry_amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class StatementRow {
  final int emailSequenceId;
  final String subject;
  final DateTime statementDate;
  final String pdfFilename;
  final String extractedText;
  final int pageCount;
  final DateTime createdAt;

  StatementRow({
    required this.emailSequenceId,
    required this.subject,
    required this.statementDate,
    required this.pdfFilename,
    required this.extractedText,
    required this.pageCount,
    required this.createdAt,
  });
}

class FinancialGoalRecord {
  final int id;
  final String name;
  final double targetAmount;
  final double currentAmount;
  final DateTime? targetDate;
  final String category; // savings, debt_payoff, purchase, emergency
  final String status; // active, achieved, cancelled
  final String icon;
  final String color;
  final DateTime createdAt;

  FinancialGoalRecord({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.currentAmount,
    this.targetDate,
    required this.category,
    required this.status,
    required this.icon,
    required this.color,
    required this.createdAt,
  });

  double get progress => targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;
  bool get isAchieved => currentAmount >= targetAmount;

  static FinancialGoalRecord fromMap(Map<String, dynamic> map) => FinancialGoalRecord(
        id: map['id'] as int,
        name: map['name'] as String,
        targetAmount: (map['target_amount'] as num).toDouble(),
        currentAmount: (map['current_amount'] as num?)?.toDouble() ?? 0,
        targetDate: map['target_date'] != null ? DateTime.tryParse(map['target_date'] as String) : null,
        category: map['category'] as String? ?? 'savings',
        status: map['status'] as String? ?? 'active',
        icon: map['icon'] as String? ?? 'savings',
        color: map['color'] as String? ?? '#6366F1',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class NetWorthSnapshotRecord {
  final int id;
  final DateTime date;
  final double netWorth;
  final double totalAssets;
  final double totalLiabilities;
  final String currency;
  final DateTime createdAt;

  NetWorthSnapshotRecord({
    required this.id,
    required this.date,
    required this.netWorth,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.currency,
    required this.createdAt,
  });

  static NetWorthSnapshotRecord fromMap(Map<String, dynamic> map) => NetWorthSnapshotRecord(
        id: map['id'] as int,
        date: DateTime.parse(map['date'] as String),
        netWorth: (map['net_worth'] as num).toDouble(),
        totalAssets: (map['total_assets'] as num).toDouble(),
        totalLiabilities: (map['total_liabilities'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

class RecurringTransactionRecord {
  final int id;
  final String description;
  final String? counterparty;
  final double amount;
  final String currency;
  final String frequency; // daily, weekly, monthly, yearly
  final String? category;
  final String? attribute;
  final String type; // Debit, Credit
  final DateTime? lastOccurrence;
  final DateTime? nextExpected;
  final bool isActive;
  final DateTime createdAt;

  RecurringTransactionRecord({
    required this.id,
    required this.description,
    this.counterparty,
    required this.amount,
    required this.currency,
    required this.frequency,
    this.category,
    this.attribute,
    required this.type,
    this.lastOccurrence,
    this.nextExpected,
    required this.isActive,
    required this.createdAt,
  });

  static RecurringTransactionRecord fromMap(Map<String, dynamic> map) => RecurringTransactionRecord(
        id: map['id'] as int,
        description: map['description'] as String,
        counterparty: map['counterparty'] as String?,
        amount: (map['amount'] as num).toDouble(),
        currency: map['currency'] as String? ?? 'INR',
        frequency: map['frequency'] as String? ?? 'monthly',
        category: map['category'] as String?,
        attribute: map['attribute'] as String?,
        type: map['type'] as String? ?? 'Debit',
        lastOccurrence: map['last_occurrence'] != null ? DateTime.tryParse(map['last_occurrence'] as String) : null,
        nextExpected: map['next_expected'] != null ? DateTime.tryParse(map['next_expected'] as String) : null,
        isActive: (map['is_active'] as int?) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}
