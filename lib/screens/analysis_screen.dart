import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/ai_provider_config.dart';
import '../services/app_state_service.dart';
import '../services/ai/ai_service.dart';
import '../services/ai/gemini_ai_service.dart';
import '../services/ai/openai_service.dart';
import '../services/ai/claude_ai_service.dart';
import '../services/ai/groq_ai_service.dart';
import '../services/ai/ollama_ai_service.dart';
import '../services/ai/custom_openai_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/debug_probe.dart';
import '../utils/pii_hash_util.dart';
import '../utils/rate_limiter.dart';
import '../utils/transaction_extraction.dart';
import '../utils/transaction_extraction_schema.dart';

class AnalysisScreen extends StatefulWidget {
  final VoidCallback? onDone;

  const AnalysisScreen({super.key, this.onDone});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  final AppStateService _appState = AppStateService();
  late final UnifiedAIService _aiService;

  bool _loading = true;
  String _status = 'Loading...';
  int _current = 0;
  int _total = 0;
  int _transactionsExtracted = 0;
  String? _errorMessage;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _initializeAIService();
    _startAnalysis();
  }

  void _initializeAIService() {
    _aiService = UnifiedAIService();
    _aiService.registerService(AIProvider.gemini, GeminiAIService());
    _aiService.registerService(AIProvider.openai, OpenAIService());
    _aiService.registerService(AIProvider.claude, ClaudeAIService());
    _aiService.registerService(AIProvider.groq, GroqAIService());
    _aiService.registerService(AIProvider.ollama, OllamaAIService());
    _aiService.registerService(AIProvider.customOpenAI, CustomOpenAIService());
  }

  Future<void> _startAnalysis() async {
    debugPrint('ANALYSIS_START: entered _startAnalysis');
    setState(() {
      _loading = true;
      _errorMessage = null;
      _done = false;
    });

    final config = await _appState.getAIProviderConfig();
    if (config == null || !config.verified) {
      setState(() {
        _loading = false;
        _errorMessage = 'AI provider not configured. Please complete onboarding.';
      });
      return;
    }

    final allStatements = await StatementsDatabase.getAllStatementsWithText();
    debugPrint('ANALYSIS_START: statements_with_text=${allStatements.length}');
    if (allStatements.isEmpty) {
      setState(() {
        _loading = false;
        _errorMessage = 'No extracted statements found. Extract statements first from Manage Accounts.';
      });
      return;
    }

    final existingTxCount = (await StatementsDatabase.getAllTransactions()).length;
    final statements = existingTxCount == 0
        ? allStatements
        : await StatementsDatabase.getStatementsWithoutTransactions();
    debugPrint(
      'ANALYSIS_START: existing_tx_count=$existingTxCount, pending_statements=${statements.length}',
    );
    if (statements.isEmpty) {
      setState(() {
        _loading = false;
        _done = true;
        _status = 'No new statements to analyze.';
      });
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H2',
        location: 'analysis_screen.dart:79',
        message: 'analysis skipped, no pending statements',
        data: {'existingTxCount': existingTxCount, 'allStatements': allStatements.length},
      );
      // #endregion
      return;
    }

    setState(() {
      _loading = false;
      _total = statements.length;
      _current = 0;
      _transactionsExtracted = 0;
      _status = 'Preparing...';
    });

    // Enable wakelock to prevent device sleep during analysis
    developer.log('Enabling wakelock for analysis', name: 'AnalysisScreen');
    await WakelockPlus.enable();

    try {
      await _runAnalysis(statements, config);
    } finally {
      // Always disable wakelock when done
      developer.log('Disabling wakelock', name: 'AnalysisScreen');
      await WakelockPlus.disable();
    }
  }

  Future<void> _runAnalysis(
    List<StatementRecord> statements,
    AIProviderConfig config,
  ) async {
    // #region agent log
    debugProbe(
      runId: 'run-1',
      hypothesisId: 'H2',
      location: 'analysis_screen.dart:91',
      message: 'analysis run started',
      data: {'statementCount': statements.length},
    );
    // #endregion

    final now = DateTime.now();
    int totalTx = 0;
    DateTime? lastRequestTime;
    const minDelayBetweenRequests = Duration.zero; // no fixed delay; rely on retry/backoff only

    developer.log('Starting analysis of ${statements.length} statements', name: 'AnalysisScreen');

    for (int i = 0; i < statements.length; i++) {
      if (!mounted) {
        developer.log('Analysis cancelled - widget unmounted', name: 'AnalysisScreen');
        return;
      }

      final st = statements[i];
      debugPrint('ANALYSIS_RUN: processing_statement_id=${st.id}, account_id=${st.accountId}, text_len=${st.extractedText.length}');
      developer.log('Processing statement ${i + 1}/${statements.length}, id=${st.id}', name: 'AnalysisScreen');
      
      setState(() {
        _current = i + 1;
        _status = 'Analyzing statement ${i + 1} of ${statements.length}...';
      });

      if (st.extractedText.trim().isEmpty) {
        developer.log('Skipping statement ${st.id} - empty text', name: 'AnalysisScreen');
        continue;
      }

      try {
        // Step 1: Detect currency from statement text (before masking)
        final detectedCurrency = detectCurrency(st.extractedText);
        developer.log('Detected currency: $detectedCurrency for statement ${st.id}', name: 'AnalysisScreen');
        
        // Step 2: Apply minimal PII masking (name, phone, email from header only)
        final textForGemini = PiiHashUtil.hashPiiInText(st.extractedText);
        
        // Step 3: Call AI with currency context for accurate amount parsing
        // Use rate limiter with exponential backoff and quota tracking
        developer.log('Calling AI API for statement ${st.id}', name: 'AnalysisScreen');
        final responseText = await RateLimiter.executeWithRetry(
          () => _aiService.generateContent(
            config: config,
            prompt: buildTransactionExtractionPrompt(textForGemini, detectedCurrency),
          ).timeout(
            const Duration(seconds: 60),
            onTimeout: () {
              developer.log('AI API timeout for statement ${st.id}', name: 'AnalysisScreen');
              throw Exception('AI API timeout after 60 seconds');
            },
          ),
          onRetry: (attempt, delay) {
            developer.log('Rate limit retry attempt $attempt, delay ${delay.inSeconds}s for statement ${st.id}', name: 'AnalysisScreen');
            if (mounted) {
              setState(() {
                _status = 'Rate limit hit. Retrying in ${delay.inSeconds}s (attempt $attempt)...';
              });
            }
          },
        );
        
        developer.log('Received AI response for statement ${st.id}', name: 'AnalysisScreen');
        final text = responseText.trim();
        if (text.isEmpty) {
          developer.log('Empty response from AI for statement ${st.id}', name: 'AnalysisScreen');
          // #region agent log
          debugProbe(
            runId: 'run-1',
            hypothesisId: 'H2',
            location: 'analysis_screen.dart:194',
            message: 'ai empty response',
            data: {'statementId': st.id},
          );
          // #endregion
          continue;
        }
        // #region agent log
        debugProbe(
          runId: 'run-1',
          hypothesisId: 'H2',
          location: 'analysis_screen.dart:205',
          message: 'ai response metadata',
          data: {
            'statementId': st.id,
            'textLength': text.length,
            'hasCodeFence': text.contains('```'),
            'startsWithArray': text.trimLeft().startsWith('['),
          },
        );
        // #endregion

        final rows = _parseTransactions(text, st.id, st.accountId, now, detectedCurrency);
        debugPrint('ANALYSIS_RUN: parsed_rows=${rows.length} for statement_id=${st.id}');
        if (rows.isNotEmpty) {
          await StatementsDatabase.insertTransactions(rows);
          totalTx += rows.length;
          // #region agent log
          debugProbe(
            runId: 'run-1',
            hypothesisId: 'H2',
            location: 'analysis_screen.dart:164',
            message: 'statement parsed and inserted',
            data: {
              'statementId': st.id,
              'accountId': st.accountId,
              'rowsInserted': rows.length,
              'detectedCurrency': detectedCurrency,
              'runningTotal': totalTx,
            },
          );
          // #endregion
          developer.log('Extracted ${rows.length} transactions from statement ${st.id}, total so far: $totalTx', name: 'AnalysisScreen');
          if (mounted) setState(() => _transactionsExtracted = totalTx);
        } else {
          developer.log('No transactions parsed from statement ${st.id}', name: 'AnalysisScreen');
          // #region agent log
          debugProbe(
            runId: 'run-1',
            hypothesisId: 'H2',
            location: 'analysis_screen.dart:238',
            message: 'no rows parsed for statement',
            data: {'statementId': st.id, 'detectedCurrency': detectedCurrency},
          );
          // #endregion
        }
      } on QuotaExceededException catch (e) {
        // Daily quota exceeded - stop processing
        developer.log('Quota exceeded: ${e.message}', name: 'AnalysisScreen');
        if (mounted) {
          setState(() {
            _done = true;
            _status = 'Error: ${e.message}';
          });
        }
        return;
      } on RateLimitException catch (e) {
        // Max retries exceeded for this statement - log and continue
        developer.log('Rate limit exception for statement ${st.id}: $e', name: 'AnalysisScreen');
        if (mounted) {
          setState(() {
            _status = 'Skipped statement ${i + 1} due to rate limit. Continuing...';
          });
        }
      } catch (e) {
        developer.log('Analysis error for statement ${st.id}: $e', name: 'AnalysisScreen');
        if (mounted) {
          setState(() {
            _status = 'Error on statement ${i + 1}: ${e.toString().substring(0, 50)}...';
          });
        }
      }

      // Optimized delay: wait only if needed to maintain 15 RPM limit
      if (i < statements.length - 1) {
        if (lastRequestTime != null) {
          final timeSinceLastRequest = DateTime.now().difference(lastRequestTime);
          if (timeSinceLastRequest < minDelayBetweenRequests) {
            final remainingDelay = minDelayBetweenRequests - timeSinceLastRequest;
            developer.log('Waiting ${remainingDelay.inMilliseconds}ms before next request', name: 'AnalysisScreen');
            await Future.delayed(remainingDelay);
          }
        }
        lastRequestTime = DateTime.now();
      }
    }

    developer.log('Analysis complete: $totalTx transactions extracted from $_total statements', name: 'AnalysisScreen');
    final dbTxCount = (await StatementsDatabase.getAllTransactions()).length;
    debugPrint('ANALYSIS_DONE: total_extracted=$totalTx, db_tx_count=$dbTxCount');
    // #region agent log
    debugProbe(
      runId: 'run-1',
      hypothesisId: 'H2',
      location: 'analysis_screen.dart:224',
      message: 'analysis run completed',
      data: {'totalExtracted': totalTx, 'dbTransactionCount': dbTxCount},
    );
    // #endregion
    if (mounted) {
      setState(() {
        _done = true;
        _transactionsExtracted = totalTx;
        _status = 'Done. $totalTx transactions extracted from $_total statements.';
      });
    }
  }

  String _normalizeCategory(String raw, String description) {
    final value = raw.trim();
    if (value.isEmpty) {
      return _inferCategoryFromDescription(description);
    }
    for (final allowed in kCategories) {
      if (allowed.toLowerCase() == value.toLowerCase()) return allowed;
    }
    return _inferCategoryFromDescription('$value $description');
  }

  String _inferCategoryFromDescription(String description) {
    final d = description.toLowerCase();
    if (d.contains('upi')) return 'UPI';
    if (d.contains('neft')) return 'NEFT';
    if (d.contains('rtgs')) return 'RTGS';
    if (d.contains('imps')) return 'IMPS';
    if (d.contains('pos') || d.contains('card') || d.contains('swipe')) return 'POS';
    if (d.contains('atm') || d.contains('cash withdrawal')) return 'ATM';
    if (d.contains('cheque') || d.contains('chq')) return 'CHEQUE';
    if (d.contains('ecs') || d.contains('ach')) return 'ECS';
    if (d.contains('si ') || d.startsWith('si/')) return 'SI';
    if (d.contains('interest')) return 'Interest';
    if (d.contains('charge') || d.contains('fee') || d.contains('penalty')) return 'Charges';
    if (d.contains('refund') || d.contains('reversal')) return 'Refund';
    return 'Other';
  }

  String _normalizeAttribute(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return 'Other';
    for (final allowed in kAttributes) {
      if (allowed.toLowerCase() == value.toLowerCase()) return allowed;
    }
    return 'Other';
  }

  String _normalizeSpendingClass({
    required String raw,
    required String type,
    required String attribute,
  }) {
    if (type == 'Transfer' ||
        attribute == 'Transfer' ||
        attribute == 'Internal Transfer' ||
        attribute == 'Credit Card Payment') {
      return 'Transfer';
    }
    final value = raw.trim();
    if (value.isNotEmpty) {
      for (final allowed in kSpendingClasses) {
        if (allowed.toLowerCase() == value.toLowerCase()) return allowed;
      }
    }
    if (attribute == 'Rent' ||
        attribute == 'Groceries' ||
        attribute == 'Utilities' ||
        attribute == 'Healthcare' ||
        attribute == 'Education' ||
        attribute == 'Insurance' ||
        attribute == 'EMI' ||
        attribute == 'Loan') {
      return 'Need';
    }
    if (attribute == 'Entertainment' || attribute == 'Shopping' || attribute == 'Travel') {
      return 'Want';
    }
    return 'Unknown';
  }

  /// Parse amount from string that may have Indian (1,00,000) or European (1.000,50) formatting.
  double _parseAmountString(String s) {
    if (s.trim().isEmpty) return 0.0;
    String n = s.trim().replaceAll(',', '').replaceAll(' ', '');
    // If period is used as thousand separator (e.g. 1.000 = 1000), last period is decimal (1.50) only when followed by 2 digits at end
    final lastPeriod = n.lastIndexOf('.');
    if (lastPeriod != -1) {
      final after = n.substring(lastPeriod + 1);
      if (after.length == 2 && int.tryParse(after) != null) {
        n = n.substring(0, lastPeriod).replaceAll('.', '') + '.' + after;
      } else {
        n = n.replaceAll('.', '');
      }
    }
    return (double.tryParse(n) ?? 0.0);
  }

  /// Generate a brief reason for why the transaction was classified.
  String _generateClassificationReason({
    required String attribute,
    required String category,
    required String description,
    required String counterparty,
    required String type,
  }) {
    if (type == 'Transfer' || attribute == 'Transfer' || attribute == 'Internal Transfer') {
      return 'Transfer-type transaction';
    }
    if (counterparty.isNotEmpty) {
      return 'Counterparty: $counterparty → $attribute';
    }
    // Try to find keywords in description
    final descLower = description.toLowerCase();
    if (descLower.contains('salary') || descLower.contains('payroll')) {
      return 'Keyword: SALARY → $attribute';
    }
    if (descLower.contains('rent') || descLower.contains('lease')) {
      return 'Keyword: RENT → $attribute';
    }
    if (descLower.contains('grocery') || descLower.contains('supermarket') || descLower.contains('mart')) {
      return 'Keyword: Grocery/Market → $attribute';
    }
    if (category == 'POS') {
      return 'POS transaction → $attribute';
    }
    if (category == 'UPI') {
      return 'UPI transaction → $attribute';
    }
    if (attribute.isNotEmpty && attribute != 'Other') {
      return 'Inferred from narrative → $attribute';
    }
    return 'Default classification';
  }

  List<TransactionRow> _parseTransactions(
      String raw, int statementId, int accountId, DateTime createdAt, String detectedCurrency) {
    String jsonStr = raw;
    final codeBlock = RegExp(r'```(?:json)?\s*([\s\S]*?)```');
    final match = codeBlock.firstMatch(raw);
    if (match != null) jsonStr = match.group(1)!.trim();

    try {
      final list = jsonDecode(jsonStr) as List<dynamic>;
      final rows = <TransactionRow>[];
      int skippedZeroAmount = 0;
      int skippedTooLarge = 0;
      for (final item in list) {
        final map = item as Map<String, dynamic>;
        final dateStr = map['date'] as String?;
        final date = dateStr != null && dateStr.isNotEmpty
            ? DateTime.tryParse(dateStr) ?? createdAt
            : createdAt;
        final typeStr = (map['type'] as String? ?? 'Debit').toLowerCase();
        final type = typeStr.contains('transfer') ? 'Transfer' : (typeStr.contains('credit') ? 'Credit' : 'Debit');
        double amount = 0.0;
        if (map['amount'] is num) {
          amount = (map['amount'] as num).toDouble();
        } else if (map['amount'] is String) {
          amount = _parseAmountString(map['amount'] as String);
        }
        if (amount == 0) {
          skippedZeroAmount++;
          continue;
        }
        if (amount > kMaxSaneTransactionAmount) {
          debugPrint('Analysis: skipping likely balance/total amount $amount (max ${kMaxSaneTransactionAmount.toInt()})');
          skippedTooLarge++;
          continue;
        }
        final description = (map['description'] as String? ?? '').toString().trim();
        final attribute = _normalizeAttribute((map['attribute'] as String? ?? '').toString());
        final category = _normalizeCategory((map['category'] as String? ?? '').toString(), description);
        final counterparty = (map['counterparty'] as String? ?? '').toString().trim();
        final classificationReason = _generateClassificationReason(
          attribute: attribute,
          category: category,
          description: description,
          counterparty: counterparty,
          type: type,
        );
        
        // Use detected currency as fallback if Gemini didn't provide it
        final currencyFromGemini = (map['currency'] as String? ?? '').toString().trim();
        final finalCurrency = currencyFromGemini.isNotEmpty ? currencyFromGemini : detectedCurrency;
        
        rows.add(TransactionRow(
          statementId: statementId,
          accountId: accountId,
          transactionDate: date,
          type: type,
          amount: amount,
          currency: finalCurrency,
          attribute: attribute,
          category: category,
          spendingClass: _normalizeSpendingClass(
            raw: (map['spending_class'] as String? ?? '').toString(),
            type: type,
            attribute: attribute,
          ),
          classificationReason: classificationReason,
          description: description,
          counterparty: counterparty,
          createdAt: createdAt,
        ));
      }
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H2',
        location: 'analysis_screen.dart:512',
        message: 'parse summary',
        data: {
          'statementId': statementId,
          'decodedItems': list.length,
          'rowsBuilt': rows.length,
          'skippedZeroAmount': skippedZeroAmount,
          'skippedTooLarge': skippedTooLarge,
        },
      );
      // #endregion
      return rows;
    } catch (e) {
      print('Parse transactions error: $e');
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H2',
        location: 'analysis_screen.dart:526',
        message: 'parse failed',
        data: {
          'statementId': statementId,
          'error': e.toString(),
          'rawLength': raw.length,
          'jsonLength': jsonStr.length,
        },
      );
      // #endregion
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
            ),
            onPressed: () {
              widget.onDone?.call();
              Navigator.maybePop(context);
            },
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Analysis',
              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.red[300], size: 48),
              const SizedBox(height: 16),
              Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[400])),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.maybePop(context),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      );
    }

    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1))),
      );
    }

    if (_done) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle_rounded, color: const Color(0xFF10B981), size: 64),
              const SizedBox(height: 24),
              Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: () {
                  widget.onDone?.call();
                  Navigator.maybePop(context);
                },
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Back to Manage Accounts'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6366F1),
                  side: const BorderSide(color: Color(0xFF6366F1)),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1))),
            const SizedBox(height: 24),
            Text(_status, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[400], fontSize: 15)),
            if (_total > 0) ...[
              const SizedBox(height: 8),
              Text('Statement $_current of $_total', style: TextStyle(color: Colors.grey[500], fontSize: 13)),
              if (_transactionsExtracted > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '$_transactionsExtracted transactions so far',
                    style: TextStyle(color: const Color(0xFF10B981), fontSize: 13),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
