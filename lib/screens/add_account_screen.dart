import 'package:flutter/material.dart';
import '../services/gmail_service.dart';
import '../services/password_storage_service.dart';
import '../services/statements_database.dart';
import '../theme/app_widgets.dart';
import '../utils/debug_probe.dart';
import 'batch_process_screen.dart';

class AddAccountScreen extends StatefulWidget {
  final GmailService gmailService;
  final PasswordStorageService passwordStorage;

  const AddAccountScreen({
    super.key,
    required this.gmailService,
    required this.passwordStorage,
  });

  @override
  State<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends State<AddAccountScreen> {
  List<SenderInfo> _senders = [];
  Set<String> _configuredEmails = {};
  final Set<String> _selectedSenders = {};
  bool _isLoading = true;
  String? _errorMessage;
  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final senders = await widget.gmailService.getSendersWithStatementPdf();
      final accounts = await StatementsDatabase.getAccounts();
      final configured = accounts.map((a) => a.senderEmail.toLowerCase()).toSet();
      setState(() {
        _senders = senders;
        _configuredEmails = configured;
        _isLoading = false;
        _selectedSenders.clear();
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  bool _isConfigured(String email) => _configuredEmails.contains(email.toLowerCase());

  List<SenderInfo> get _selectableSenders =>
      _senders.where((s) => !_isConfigured(s.email)).toList();

  void _toggleSelection(String email) {
    if (_isConfigured(email)) return;
    setState(() {
      if (_selectedSenders.contains(email)) {
        _selectedSenders.remove(email);
      } else {
        _selectedSenders.add(email);
      }
    });
  }

  Future<void> _startAddAndExtract() async {
    if (_selectedSenders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1A1A2E),
          behavior: SnackBarBehavior.floating,
          content: Text('Select at least one new sender to add'),
        ),
      );
      return;
    }
    final selected = _senders.where((s) => _selectedSenders.contains(s.email)).toList();
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BatchProcessScreen(
          gmailService: widget.gmailService,
          selectedSenders: selected,
          passwordStorage: widget.passwordStorage,
          isRerun: false,
        ),
      ),
    );
    // Only pop if BatchProcessScreen returns true (explicit completion)
    // If user went to DatasetViewScreen and came back, refresh the list instead
    // #region agent log
    debugProbe(
      runId: 'run-1',
      hypothesisId: 'H5',
      location: 'add_account_screen.dart:98',
      message: 'add account flow returned from extraction',
      data: {'navResult': result?.toString() ?? 'null', 'selectedCount': selected.length},
    );
    // #endregion
    if (mounted) {
      if (result == true) {
        Navigator.pop(context, true);
      } else {
        // Refresh sender list to show newly configured senders
        _loadData();
      }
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
              if (_selectableSenders.isNotEmpty && _selectedSenders.isNotEmpty) _buildBottomBar(),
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add account',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Select new senders (already added are greyed out)',
                  style: TextStyle(color: Colors.grey[400], fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1))),
      );
    }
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
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_senders.isEmpty) {
      return Center(
        child: Text(
          'No statement senders found.',
          style: TextStyle(color: Colors.grey[400]),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 8, 16, _selectedSenders.isNotEmpty ? 100 : 16),
      itemCount: _senders.length,
      itemBuilder: (context, index) {
        final sender = _senders[index];
        final configured = _isConfigured(sender.email);
        final selected = _selectedSenders.contains(sender.email);
        return _SenderTile(
          sender: sender,
          isConfigured: configured,
          isSelected: selected,
          onTap: () => _toggleSelection(sender.email),
          colorIndex: index,
        );
      },
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        border: Border(top: BorderSide(color: const Color(0xFF3D3D5C).withOpacity(0.5))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _startAddAndExtract,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.play_arrow_rounded),
                const SizedBox(width: 8),
                Text(
                  'Add ${_selectedSenders.length} account${_selectedSenders.length > 1 ? 's' : ''} & extract',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SenderTile extends StatelessWidget {
  final SenderInfo sender;
  final bool isConfigured;
  final bool isSelected;
  final VoidCallback onTap;
  final int colorIndex;

  const _SenderTile({
    required this.sender,
    required this.isConfigured,
    required this.isSelected,
    required this.onTap,
    required this.colorIndex,
  });

  static const _colors = [
    [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    [Color(0xFF10B981), Color(0xFF34D399)],
    [Color(0xFFF59E0B), Color(0xFFFBBF24)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _colors[colorIndex % _colors.length];
    final name = sender.displayName;
    final parts = name.split(RegExp(r'[\s@]')).where((e) => e.isNotEmpty).toList();
    final initials = parts.length >= 2
        ? '${parts[0][0]}${parts[1][0]}'
        : (name.length >= 2 ? name.substring(0, 2) : name.isNotEmpty ? name[0] : '?');
    return Opacity(
      opacity: isConfigured ? 0.5 : 1,
      child: InkWell(
        onTap: isConfigured ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A2E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isConfigured
                  ? Colors.grey.withOpacity(0.3)
                  : isSelected
                      ? const Color(0xFF6366F1)
                      : const Color(0xFF3D3D5C).withOpacity(0.5),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              if (!isConfigured)
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? const Color(0xFF6366F1) : Colors.grey,
                      width: 2,
                    ),
                  ),
                  child: isSelected ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                ),
              if (!isConfigured) const SizedBox(width: 12),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    initials.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sender.displayName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        decoration: isConfigured ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text(
                      sender.email,
                      style: TextStyle(color: Colors.grey[400], fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isConfigured)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('Added', style: TextStyle(color: Colors.grey[400], fontSize: 12)),
                )
              else
                Icon(
                  isSelected ? Icons.check_circle : Icons.circle_outlined,
                  color: isSelected ? const Color(0xFF6366F1) : Colors.grey[500],
                  size: 24,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
