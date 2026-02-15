import 'dart:io';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:developer' as developer;

/// Comprehensive debug logger that writes to file and console.
/// Logs every operation: API calls, DB operations, email/PDF extraction, PII handling, etc.
class DebugLogger {
  static DebugLogger? _instance;
  static DebugLogger get instance => _instance ??= DebugLogger._();
  
  DebugLogger._();

  File? _logFile;
  bool _initialized = false;
  final List<String> _buffer = [];
  static const int maxBufferSize = 100;

  /// Initialize logger - call once at app start
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final logDir = Directory('${dir.path}/logs');
      if (!await logDir.exists()) {
        await logDir.create(recursive: true);
      }
      
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      _logFile = File('${logDir.path}/debug_$timestamp.log');
      
      await _logFile!.writeAsString('=== FinPulse Debug Log ===\n');
      await _logFile!.writeAsString('Started: ${DateTime.now().toIso8601String()}\n\n', mode: FileMode.append);
      
      _initialized = true;
      developer.log('Debug logger initialized: ${_logFile!.path}', name: 'DebugLogger');
    } catch (e) {
      developer.log('Failed to initialize debug logger: $e', name: 'DebugLogger');
    }
  }

  /// Log with category and optional data
  Future<void> log(
    String category,
    String message, {
    Map<String, dynamic>? data,
    bool sensitive = false,
  }) async {
    final timestamp = DateFormat('yyyy-MM-dd HH:mm:ss.SSS').format(DateTime.now());
    final logEntry = StringBuffer();
    logEntry.writeln('[$timestamp] [$category] $message');
    
    if (data != null && data.isNotEmpty) {
      if (sensitive) {
        logEntry.writeln('  Data: <sensitive - not logged>');
      } else {
        try {
          final json = JsonEncoder.withIndent('  ').convert(data);
          logEntry.writeln('  Data: $json');
        } catch (e) {
          logEntry.writeln('  Data: $data');
        }
      }
    }
    
    final entry = logEntry.toString();
    
    // Console log
    developer.log(message, name: category);
    if (data != null && !sensitive) {
      developer.log('Data: $data', name: category);
    }
    
    // File log
    _buffer.add(entry);
    if (_buffer.length >= maxBufferSize) {
      await _flush();
    }
  }

  /// Flush buffer to file
  Future<void> _flush() async {
    if (!_initialized || _logFile == null || _buffer.isEmpty) return;
    
    try {
      final content = _buffer.join('\n');
      await _logFile!.writeAsString('$content\n', mode: FileMode.append);
      _buffer.clear();
    } catch (e) {
      developer.log('Failed to flush log buffer: $e', name: 'DebugLogger');
    }
  }

  /// Force flush (call before app exit or before reading logs)
  Future<void> flush() async {
    await _flush();
  }

  /// Get current log file path
  String? get logFilePath => _logFile?.path;

  /// Get all log files
  Future<List<File>> getLogFiles() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final logDir = Directory('${dir.path}/logs');
      if (!await logDir.exists()) return [];
      
      final files = await logDir.list().where((f) => f is File && f.path.endsWith('.log')).cast<File>().toList();
      files.sort((a, b) => b.path.compareTo(a.path)); // newest first
      return files;
    } catch (e) {
      developer.log('Failed to get log files: $e', name: 'DebugLogger');
      return [];
    }
  }

  /// Read log file content
  Future<String> readLogFile(File file) async {
    try {
      await flush(); // flush current buffer first
      return await file.readAsString();
    } catch (e) {
      return 'Error reading log: $e';
    }
  }

  /// Clear all logs
  Future<void> clearLogs() async {
    try {
      final files = await getLogFiles();
      for (final file in files) {
        await file.delete();
      }
      _buffer.clear();
      await initialize(); // create new log file
    } catch (e) {
      developer.log('Failed to clear logs: $e', name: 'DebugLogger');
    }
  }

  // Category-specific logging helpers

  Future<void> logOnboarding(String message, {Map<String, dynamic>? data}) =>
      log('ONBOARDING', message, data: data);

  Future<void> logApiCall(String message, {Map<String, dynamic>? data, bool sensitive = false}) =>
      log('API_CALL', message, data: data, sensitive: sensitive);

  Future<void> logEmail(String message, {Map<String, dynamic>? data}) =>
      log('EMAIL', message, data: data);

  Future<void> logPdfExtraction(String message, {Map<String, dynamic>? data}) =>
      log('PDF_EXTRACT', message, data: data);

  Future<void> logPii(String message, {Map<String, dynamic>? data, bool sensitive = false}) =>
      log('PII', message, data: data, sensitive: sensitive);

  Future<void> logDatabase(String message, {Map<String, dynamic>? data}) =>
      log('DATABASE', message, data: data);

  Future<void> logGemini(String message, {Map<String, dynamic>? data, bool sensitive = false}) =>
      log('GEMINI', message, data: data, sensitive: sensitive);

  Future<void> logNavigation(String message, {Map<String, dynamic>? data}) =>
      log('NAVIGATION', message, data: data);

  Future<void> logError(String message, {Map<String, dynamic>? data}) =>
      log('ERROR', message, data: data);

  Future<void> logCurrency(String message, {Map<String, dynamic>? data}) =>
      log('CURRENCY', message, data: data);

  Future<void> logAnalysis(String message, {Map<String, dynamic>? data}) =>
      log('ANALYSIS', message, data: data);
}
