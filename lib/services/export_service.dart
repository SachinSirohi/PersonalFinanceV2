import 'dart:io';

import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'statements_database.dart';

/// Service for exporting financial data to CSV and PDF.
class ExportService {
  static final ExportService _instance = ExportService._internal();
  factory ExportService() => _instance;
  ExportService._internal();

  /// Export transactions to CSV file and share.
  Future<String> exportTransactionsToCSV({
    DateTime? dateFrom,
    DateTime? dateTo,
    int? accountId,
  }) async {
    final transactions = await StatementsDatabase.getTransactionsFiltered(
      dateFrom: dateFrom,
      dateTo: dateTo,
      accountId: accountId,
    );

    final List<List<dynamic>> rows = [
      ['Date', 'Type', 'Amount', 'Currency', 'Category', 'Attribute', 'Description', 'Counterparty'],
    ];

    for (final t in transactions) {
      rows.add([
        DateFormat('yyyy-MM-dd').format(t.transactionDate),
        t.type,
        t.amount,
        t.currency,
        t.category,
        t.attribute,
        t.description,
        t.counterparty,
      ]);
    }

    final csvData = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/finpulse_transactions_$dateStr.csv');
    await file.writeAsString(csvData);

    return file.path;
  }

  /// Share the exported CSV file.
  Future<void> shareCSV(String filePath) async {
    await Share.shareXFiles([XFile(filePath)], text: 'FinPulse Transactions Export');
  }

  /// Export transactions and share immediately.
  Future<void> exportAndShareTransactionsCSV({
    DateTime? dateFrom,
    DateTime? dateTo,
    int? accountId,
  }) async {
    final path = await exportTransactionsToCSV(
      dateFrom: dateFrom,
      dateTo: dateTo,
      accountId: accountId,
    );
    await shareCSV(path);
  }

  /// Export a financial report to PDF.
  Future<String> exportReportToPDF({
    required String title,
    required String currency,
    required double totalIncome,
    required double totalExpense,
    required double netWorth,
    required Map<String, double> spendingByCategory,
    required List<({String month, double income, double expense})> monthlyData,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final pdf = pw.Document();

    final dateRange = dateFrom != null && dateTo != null
        ? '${DateFormat('MMM yyyy').format(dateFrom)} - ${DateFormat('MMM yyyy').format(dateTo)}'
        : 'All Time';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // Header
          pw.Header(
            level: 0,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('FinPulse', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                pw.Text(title, style: const pw.TextStyle(fontSize: 16)),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Period: $dateRange', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
          pw.Text('Generated: ${DateFormat('MMM dd, yyyy HH:mm').format(DateTime.now())}', 
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey500)),
          pw.SizedBox(height: 24),

          // Summary Section
          pw.Header(level: 1, text: 'Summary'),
          pw.Table.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
            data: [
              ['Metric', 'Value'],
              ['Total Income', '$currency ${_formatNumber(totalIncome)}'],
              ['Total Expenses', '$currency ${_formatNumber(totalExpense)}'],
              ['Net Savings', '$currency ${_formatNumber(totalIncome - totalExpense)}'],
              ['Savings Rate', '${totalIncome > 0 ? ((totalIncome - totalExpense) / totalIncome * 100).toStringAsFixed(1) : 0}%'],
              ['Net Worth', '$currency ${_formatNumber(netWorth)}'],
            ],
          ),
          pw.SizedBox(height: 24),

          // Spending by Category
          pw.Header(level: 1, text: 'Spending by Category'),
          pw.Table.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
            data: [
              ['Category', 'Amount', 'Percentage'],
              ...spendingByCategory.entries.take(10).map((e) => [
                e.key.isEmpty ? 'Uncategorized' : e.key,
                '$currency ${_formatNumber(e.value)}',
                '${totalExpense > 0 ? (e.value / totalExpense * 100).toStringAsFixed(1) : 0}%',
              ]),
            ],
          ),
          pw.SizedBox(height: 24),

          // Monthly Trend
          if (monthlyData.isNotEmpty) ...[
            pw.Header(level: 1, text: 'Monthly Trend'),
            pw.Table.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellAlignment: pw.Alignment.centerLeft,
              data: [
                ['Month', 'Income', 'Expense', 'Net'],
                ...monthlyData.map((m) => [
                  m.month,
                  '$currency ${_formatNumber(m.income)}',
                  '$currency ${_formatNumber(m.expense)}',
                  '$currency ${_formatNumber(m.income - m.expense)}',
                ]),
              ],
            ),
          ],
        ],
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 16),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount} | FinPulse by Sachinsirohi.com',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
          ),
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/finpulse_report_$dateStr.pdf');
    await file.writeAsBytes(await pdf.save());

    return file.path;
  }

  /// Share the exported PDF file.
  Future<void> sharePDF(String filePath) async {
    await Share.shareXFiles([XFile(filePath)], text: 'FinPulse Financial Report');
  }

  String _formatNumber(double value) {
    if (value.abs() >= 10000000) {
      return '${(value / 10000000).toStringAsFixed(2)}Cr';
    } else if (value.abs() >= 100000) {
      return '${(value / 100000).toStringAsFixed(2)}L';
    } else if (value.abs() >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return value.toStringAsFixed(2);
  }

  /// Export budgets to CSV.
  Future<String> exportBudgetsToCSV() async {
    final budgets = await StatementsDatabase.getAllBudgets();

    final List<List<dynamic>> rows = [
      ['Category', 'Budget Amount', 'Currency'],
    ];

    for (final b in budgets) {
      rows.add([b.bucket, b.amount, b.currency]);
    }

    final csvData = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/finpulse_budgets_$dateStr.csv');
    await file.writeAsString(csvData);

    return file.path;
  }

  /// Export net worth data to CSV.
  Future<String> exportNetWorthToCSV() async {
    final snapshots = await StatementsDatabase.getNetWorthSnapshots();

    final List<List<dynamic>> rows = [
      ['Date', 'Net Worth', 'Total Assets', 'Total Liabilities', 'Currency'],
    ];

    for (final s in snapshots) {
      rows.add([
        DateFormat('yyyy-MM-dd').format(s.date),
        s.netWorth,
        s.totalAssets,
        s.totalLiabilities,
        s.currency,
      ]);
    }

    final csvData = const ListToCsvConverter().convert(rows);
    final dir = await getTemporaryDirectory();
    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/finpulse_networth_$dateStr.csv');
    await file.writeAsString(csvData);

    return file.path;
  }
}
