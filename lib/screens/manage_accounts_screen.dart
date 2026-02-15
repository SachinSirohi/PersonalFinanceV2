import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../services/gmail_service.dart';
import '../services/password_storage_service.dart';
import '../services/statements_database.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import 'add_account_screen.dart';
import 'analysis_screen.dart';
import 'dashboard_screen.dart';
import 'sync_new_statements_screen.dart';
import 'view_transactions_screen.dart';

class ManageAccountsScreen extends StatefulWidget {
  final GmailService gmailService;
  final PasswordStorageService passwordStorage;
  /// When set (e.g. from MainShell), tapping Dashboard switches tab instead of pushing.
  final VoidCallback? onOpenDashboard;

  const ManageAccountsScreen({
    super.key,
    required this.gmailService,
    required this.passwordStorage,
    this.onOpenDashboard,
  });

  @override
  State<ManageAccountsScreen> createState() => _ManageAccountsScreenState();
}

class _ManageAccountsScreenState extends State<ManageAccountsScreen> {
  List<AccountRecord> _accounts = [];
  Map<int, int> _statementCounts = {};
  DateTime? _lastSyncDate;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final accounts = await StatementsDatabase.getAccounts();
      final counts = <int, int>{};
      DateTime? lastSync;
      for (final acc in accounts) {
        counts[acc.id] = await StatementsDatabase.getStatementCountForAccount(acc.id);
        final d = await StatementsDatabase.getLastStatementDateForAccount(acc.id);
        if (d != null && (lastSync == null || d.isAfter(lastSync))) lastSync = d;
      }
      setState(() {
        _accounts = accounts;
        _statementCounts = counts;
        _lastSyncDate = lastSync;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _editAccount(AccountRecord account) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _EditAccountSheet(
        account: account,
        gmailService: widget.gmailService,
      ),
    );
    if (result == true && mounted) _loadAccounts();
  }

  Future<void> _removeAccount(AccountRecord account) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Remove account?', style: TextStyle(color: AppColors.textPrimary)),
        content: Text(
          '${account.senderName} (${account.senderEmail})\n\n'
          'This will delete the account and all ${_statementCounts[account.id] ?? 0} stored statements. This cannot be undone.',
          style: AppTextStyles.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await StatementsDatabase.deleteAccountAndStatements(account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            content: Text('Account removed'),
          ),
        );
        _loadAccounts();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            content: Text('Failed: $e'),
          ),
        );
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
          if (widget.onOpenDashboard == null)
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
              ),
              onPressed: () => Navigator.pop(context),
            ),
          if (widget.onOpenDashboard == null) const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Accounts', style: AppTextStyles.heading2),
                Text(
                  'Sync and manage statement sources',
                  style: AppTextStyles.caption,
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
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
        ),
      );
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, color: AppColors.error, size: 48),
              const SizedBox(height: 16),
              Text(_errorMessage!, textAlign: TextAlign.center, style: AppTextStyles.body),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadAccounts, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_accounts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.people_outline_rounded, size: 64, color: AppColors.textTertiary),
              const SizedBox(height: 16),
              Text('No accounts yet', style: AppTextStyles.heading3),
              const SizedBox(height: 8),
              Text(
                'Add an account to start storing statements.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _openAddAccount,
                icon: const Icon(Icons.add_circle_outline, size: 20),
                label: const Text('Add account'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final totalStatements = _statementCounts.values.fold<int>(0, (a, b) => a + b);
    final lastSyncStr = _lastSyncDate != null
        ? '${_lastSyncDate!.day}/${_lastSyncDate!.month}/${_lastSyncDate!.year}'
        : 'Never';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppWidgets.cardDecoration(),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text('${_accounts.length}', style: AppTextStyles.kpiValue.copyWith(fontSize: 22)),
                    Text('Accounts', style: AppTextStyles.kpiLabel),
                  ],
                ),
                Column(
                  children: [
                    Text('$totalStatements', style: AppTextStyles.kpiValue.copyWith(fontSize: 22)),
                    Text('Statements', style: AppTextStyles.kpiLabel),
                  ],
                ),
                Column(
                  children: [
                    Text(lastSyncStr, style: AppTextStyles.bodyBold.copyWith(fontSize: 14)),
                    Text('Last sync', style: AppTextStyles.kpiLabel),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (widget.onOpenDashboard != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openDashboard,
                        icon: const Icon(Icons.dashboard_rounded, size: 20),
                        label: const Text('Dashboard'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          side: const BorderSide(color: AppColors.accent),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  if (widget.onOpenDashboard != null) const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openAddAccount,
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                      label: const Text('Add account'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _openFetchNewStatements,
                      icon: const Icon(Icons.sync_rounded, size: 20),
                      label: const Text('Refresh all'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _openAnalysis,
                icon: const Icon(Icons.analytics_rounded, size: 20),
                label: const Text('Analyze with Gemini'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _openViewTransactions,
                icon: const Icon(Icons.receipt_long_rounded, size: 20),
                label: const Text('View transactions'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.warning,
                  side: const BorderSide(color: AppColors.warning),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _accounts.length,
            itemBuilder: (context, index) {
              final account = _accounts[index];
              final count = _statementCounts[account.id] ?? 0;
              return _AccountCard(
                account: account,
                statementCount: count,
                onEdit: () => _editAccount(account),
                onRemove: () => _removeAccount(account),
                colorIndex: index,
              );
            },
          ),
        ),
      ],
    );
  }

  void _openDashboard() {
    if (widget.onOpenDashboard != null) {
      widget.onOpenDashboard!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DashboardScreen(
          gmailService: widget.gmailService,
          passwordStorage: widget.passwordStorage,
        ),
      ),
    );
  }

  void _openAddAccount() {
    debugPrint('MANAGE_ACCOUNTS: opening add account flow');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddAccountScreen(
          gmailService: widget.gmailService,
          passwordStorage: widget.passwordStorage,
        ),
      ),
    ).then((result) {
      debugPrint('MANAGE_ACCOUNTS: add account flow returned result=$result, reloading accounts');
      _loadAccounts();
    });
  }

  void _openFetchNewStatements() {
    if (_accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1A1A2E),
          behavior: SnackBarBehavior.floating,
          content: Text('No accounts to sync. Add an account first.'),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SyncNewStatementsScreen(
          gmailService: widget.gmailService,
          accounts: _accounts,
        ),
      ),
    ).then((_) => _loadAccounts());
  }

  void _openAnalysis() {
    debugPrint('MANAGE_ACCOUNTS: user tapped Analyze with Gemini');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AnalysisScreen(onDone: _loadAccounts),
      ),
    ).then((result) {
      debugPrint('MANAGE_ACCOUNTS: analysis screen returned result=$result, reloading accounts');
      _loadAccounts();
    });
  }

  void _openViewTransactions() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const ViewTransactionsScreen(),
      ),
    );
  }
}

const List<List<Color>> _cardColors = [
  [AppColors.primary, AppColors.accent],
  [AppColors.success, Color(0xFF34D399)],
  [AppColors.warning, Color(0xFFFBBF24)],
  [AppColors.error, Color(0xFFF87171)],
  [Color(0xFF3B82F6), Color(0xFF60A5FA)],
];

class _AccountCard extends StatelessWidget {
  final AccountRecord account;
  final int statementCount;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final int colorIndex;

  const _AccountCard({
    required this.account,
    required this.statementCount,
    required this.onEdit,
    required this.onRemove,
    required this.colorIndex,
  });

  String get _initials {
    final name = account.displayLabel.isNotEmpty ? account.displayLabel : account.senderEmail;
    final parts = name.split(RegExp(r'[\s@]'));
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '?';
  }

  @override
  Widget build(BuildContext context) {
    final colors = _cardColors[colorIndex % _cardColors.length];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                _initials,
                style: AppTextStyles.bodyBold.copyWith(color: Colors.white, fontSize: 18),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.displayLabel.isNotEmpty ? account.displayLabel : account.senderEmail,
                  style: AppTextStyles.bodyBold,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  account.senderEmail,
                  style: AppTextStyles.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.description_outlined, color: AppColors.primary, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '$statementCount statement${statementCount != 1 ? 's' : ''}',
                        style: AppTextStyles.label.copyWith(color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_rounded, color: AppColors.primary),
            onPressed: onEdit,
            tooltip: 'Edit account',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
            onPressed: onRemove,
            tooltip: 'Remove account',
          ),
        ],
      ),
    );
  }
}

class _EditAccountSheet extends StatefulWidget {
  final AccountRecord account;
  final GmailService gmailService;

  const _EditAccountSheet({
    required this.account,
    required this.gmailService,
  });

  @override
  State<_EditAccountSheet> createState() => _EditAccountSheetState();
}

class _EditAccountSheetState extends State<_EditAccountSheet> {
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _currencyController = TextEditingController();
  final TextEditingController _geographyController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _displayNameController.text = widget.account.displayName;
    _currencyController.text = widget.account.currency;
    _geographyController.text = widget.account.geography;
    _passwordController.text = widget.account.pdfPassword;
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _currencyController.dispose();
    _geographyController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await StatementsDatabase.updateAccountMetadata(
        widget.account.id,
        displayName: _displayNameController.text.trim(),
        currency: _currencyController.text.trim(),
        geography: _geographyController.text.trim(),
      );
      final password = _passwordController.text;
      if (password != widget.account.pdfPassword) {
        final email = await widget.gmailService.getLatestEmailFromSender(widget.account.senderEmail);
        if (email != null && email.attachments.isNotEmpty) {
          final pdfData = await widget.gmailService.downloadAttachment(email, email.attachments.first);
          if (pdfData != null) {
            try {
              if (password.isNotEmpty) {
                PdfDocument(inputBytes: pdfData, password: password).dispose();
              } else {
                PdfDocument(inputBytes: pdfData).dispose();
              }
              await StatementsDatabase.updateAccountPassword(widget.account.id, password);
            } catch (e) {
              setState(() {
                _errorMessage = e.toString().contains('password') ? 'Incorrect PDF password.' : 'Failed to open PDF.';
                _saving = false;
              });
              return;
            }
          }
        } else {
          await StatementsDatabase.updateAccountPassword(widget.account.id, password);
        }
      }
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            content: Text('Account updated'),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).padding.bottom + 24),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.textTertiary, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Edit account', style: AppTextStyles.heading3),
            Text(
              widget.account.senderEmail,
              style: AppTextStyles.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            _textField('Display name', _displayNameController, hint: 'Friendly name (e.g. HDFC NRE)'),
            _textField('Currency', _currencyController, hint: 'e.g. INR, USD'),
            _textField('Geography', _geographyController, hint: 'e.g. India, UAE'),
            const SizedBox(height: 8),
            Text('PDF password', style: AppTextStyles.label),
            const SizedBox(height: 4),
            Container(
              decoration: BoxDecoration(
                color: AppColors.inputFill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                style: AppTextStyles.body,
                decoration: InputDecoration(
                  hintText: 'Leave empty if none',
                  hintStyle: AppTextStyles.caption,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: AppColors.textTertiary),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(_errorMessage!, style: AppTextStyles.caption.copyWith(color: AppColors.error)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline),
                          SizedBox(width: 8),
                          Text('Save', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _textField(String label, TextEditingController controller, {String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.label),
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: controller,
              style: AppTextStyles.body,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: AppTextStyles.caption,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


