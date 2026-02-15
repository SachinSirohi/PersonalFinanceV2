import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../services/debug_logger.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';

/// Screen to view and export debug logs.
class DebugLogsScreen extends StatefulWidget {
  const DebugLogsScreen({super.key});

  @override
  State<DebugLogsScreen> createState() => _DebugLogsScreenState();
}

class _DebugLogsScreenState extends State<DebugLogsScreen> {
  List<File> _logFiles = [];
  File? _selectedFile;
  String _logContent = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLogFiles();
  }

  Future<void> _loadLogFiles() async {
    setState(() => _loading = true);
    final files = await DebugLogger.instance.getLogFiles();
    setState(() {
      _logFiles = files;
      _loading = false;
      if (files.isNotEmpty && _selectedFile == null) {
        _selectFile(files.first);
      }
    });
  }

  Future<void> _selectFile(File file) async {
    setState(() {
      _selectedFile = file;
      _loading = true;
    });
    
    final content = await DebugLogger.instance.readLogFile(file);
    
    setState(() {
      _logContent = content;
      _loading = false;
    });
  }

  Future<void> _exportLog() async {
    if (_selectedFile == null) return;
    
    await DebugLogger.instance.flush();
    
    try {
      await Share.shareXFiles(
        [XFile(_selectedFile!.path)],
        subject: 'FinPulse Debug Log',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to share log: $e')),
        );
      }
    }
  }

  Future<void> _clearLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Logs'),
        content: const Text('Are you sure you want to delete all debug logs? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      await DebugLogger.instance.clearLogs();
      await _loadLogFiles();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All logs cleared')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug Logs'),
        actions: [
          if (_selectedFile != null)
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: _exportLog,
              tooltip: 'Export log',
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _logFiles.isEmpty ? null : _clearLogs,
            tooltip: 'Clear all logs',
          ),
        ],
      ),
      body: _loading && _logFiles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _logFiles.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.description_outlined, size: 64, color: AppColors.textTertiary),
                      const SizedBox(height: 16),
                      Text('No logs yet', style: AppTextStyles.heading2),
                      const SizedBox(height: 8),
                      Text(
                        'Logs will appear here after you use the app',
                        style: AppTextStyles.caption,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    // File list sidebar
                    Container(
                      width: 180,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border(right: BorderSide(color: AppColors.border)),
                      ),
                      child: ListView.builder(
                        itemCount: _logFiles.length,
                        itemBuilder: (context, index) {
                          final file = _logFiles[index];
                          final filename = file.path.split('/').last;
                          final isSelected = file.path == _selectedFile?.path;
                          
                          return ListTile(
                            dense: true,
                            selected: isSelected,
                            selectedTileColor: AppColors.primary.withOpacity(0.1),
                            title: Text(
                              filename.replaceAll('debug_', '').replaceAll('.log', ''),
                              style: AppTextStyles.caption.copyWith(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                            onTap: () => _selectFile(file),
                          );
                        },
                      ),
                    ),
                    
                    // Log content
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: SelectableText(
                                _logContent,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}
