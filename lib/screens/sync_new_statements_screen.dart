import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../services/gmail_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/pii_hash_util.dart';

class SyncNewStatementsScreen extends StatefulWidget {
  final GmailService gmailService;
  final List<AccountRecord> accounts;

  const SyncNewStatementsScreen({
    super.key,
    required this.gmailService,
    required this.accounts,
  });

  @override
  State<SyncNewStatementsScreen> createState() => _SyncNewStatementsScreenState();
}

class _SyncNewStatementsScreenState extends State<SyncNewStatementsScreen> {
  String _status = 'Connecting...';
  int _accountIndex = 0;
  int _totalNew = 0;
  String? _errorMessage;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    setState(() {
      _errorMessage = null;
      _totalNew = 0;
      _done = false;
    });

    try {
      for (int i = 0; i < widget.accounts.length; i++) {
        final account = widget.accounts[i];
        setState(() {
          _accountIndex = i + 1;
          _status = 'Checking ${account.senderName} for new statements...';
        });

        final excludeIds = await StatementsDatabase.getExtractedEmailIds(account.senderEmail);
        final emails = await widget.gmailService.getAllEmailsFromSender(
          account.senderEmail,
          excludeIds: excludeIds.isEmpty ? null : excludeIds,
        );

        if (emails.isEmpty) continue;

        setState(() {
          _status = 'Processing ${emails.length} new from ${account.senderName}...';
        });

        final password = account.pdfPassword;
        final rows = <StatementRow>[];

        for (final email in emails) {
          if (email.attachments.isEmpty) continue;
          try {
            final pdfData = await widget.gmailService.downloadAttachment(
              email,
              email.attachments.first,
            );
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
          setState(() => _totalNew += rows.length);
        }
      }

      setState(() {
        _done = true;
        _status = _totalNew > 0
            ? 'Added $_totalNew new statement${_totalNew > 1 ? 's' : ''}'
            : 'No new statements found';
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    }
  }

  Future<({String text, int pageCount})?> _extractPdfText(Uint8List pdfData, String password) async {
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
      final text = buffer.toString();
      document.dispose();
      return (text: text, pageCount: pageCount);
    } catch (e) {
      print('Sync PDF extract error: $e');
      return null;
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
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Fetch new statements',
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
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[400]),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _sync(),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_done) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _totalNew > 0 ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                color: _totalNew > 0 ? const Color(0xFF10B981) : Colors.grey[400],
                size: 64,
              ),
              const SizedBox(height: 24),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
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
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
            ),
            const SizedBox(height: 24),
            Text(
              _status,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[400], fontSize: 15),
            ),
            if (widget.accounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Account $_accountIndex of ${widget.accounts.length}',
                  style: TextStyle(color: Colors.grey[500], fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
