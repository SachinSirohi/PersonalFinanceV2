import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_state_service.dart';
import '../services/currency_service.dart';
import '../services/export_service.dart';
import '../services/gmail_service.dart';
import '../services/notification_service.dart';
import '../services/password_storage_service.dart';
import '../theme/app_theme.dart';
import '../theme/app_widgets.dart';
import '../utils/rate_limiter.dart';
import 'onboarding/ai_provider_select_screen.dart';
import 'login_screen.dart';
import 'debug_logs_screen.dart';

/// Settings tab: currency, AI provider, about, reset.
class SettingsScreen extends StatefulWidget {
  final GmailService gmailService;
  final PasswordStorageService passwordStorage;

  const SettingsScreen({
    super.key,
    required this.gmailService,
    required this.passwordStorage,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final CurrencyService _currencyService = CurrencyService();
  final AppStateService _appState = AppStateService();
  final NotificationService _notificationService = NotificationService();
  final ExportService _exportService = ExportService();
  String _preferredCurrency = CurrencyService.defaultPreferred;
  String _geminiModel = AppStateService.defaultModel;
  int _geminiUsed = 0;
  int _geminiLimit = 1500;
  bool _budgetAlerts = true;
  bool _weeklySummary = true;
  bool _loading = true;
  bool _exporting = false;
  bool _refreshingRates = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final currency = await _currencyService.getPreferredCurrency();
    final model = await _appState.getGeminiModel();
    final usage = await RateLimiter.getUsageStats();
    final budgetAlerts = await _notificationService.areBudgetAlertsEnabled();
    final weeklySummary = await _notificationService.isWeeklySummaryEnabled();
    if (mounted) {
      setState(() {
        _preferredCurrency = currency;
        _geminiModel = model;
        _geminiUsed = usage.used;
        _geminiLimit = usage.limit;
        _budgetAlerts = budgetAlerts;
        _weeklySummary = weeklySummary;
        _loading = false;
      });
    }
  }

  Future<void> _pickCurrency() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Preferred currency', style: AppTextStyles.heading3),
            const SizedBox(height: 16),
            ...CurrencyService.supportedCurrencies.map((code) => ListTile(
                  title: Text(code, style: AppTextStyles.body),
                  trailing: _preferredCurrency == code
                      ? const Icon(Icons.check_rounded, color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.pop(context, code),
                )),
          ],
        ),
      ),
    );
    if (chosen != null && chosen != _preferredCurrency) {
      await _currencyService.setPreferredCurrency(chosen);
      _load();
    }
  }

  Future<void> _changeAIProvider() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AIProviderSelectScreen()),
    );
    if (mounted) _load();
  }

  Future<void> _resetOnboarding() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset onboarding?', style: TextStyle(color: AppColors.textPrimary)),
        content: const Text(
          'You will need to configure your AI provider and go through setup again. Your data (accounts, transactions) will not be deleted.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await _appState.clearAIConfig();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _logout() async {
    await widget.gmailService.disconnect();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
        ),
      );
    }
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Settings', style: AppTextStyles.heading1),
              const SizedBox(height: 4),
              Text(
                'Preferences and account',
                style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              _sectionHeader('Preferences'),
              _settingsTile(
                icon: Icons.attach_money_rounded,
                title: 'Preferred currency',
                subtitle: _preferredCurrency,
                onTap: _pickCurrency,
              ),
              _settingsTile(
                icon: Icons.sync_rounded,
                title: 'Refresh exchange rates',
                subtitle: 'Fetch latest rates from the internet',
                onTap: _refreshingRates ? null : _refreshRates,
                trailing: _refreshingRates ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
              ),
              _settingsTile(
                icon: Icons.psychology_rounded,
                title: 'AI Provider',
                subtitle: _geminiModel, // Will update to show current provider
                onTap: _changeAIProvider,
              ),
              _settingsTile(
                icon: Icons.data_usage_rounded,
                title: 'API Usage Today',
                subtitle: '$_geminiUsed / $_geminiLimit requests',
                trailing: _geminiUsed > _geminiLimit * 0.8
                    ? const Icon(Icons.warning_rounded, color: AppColors.warning, size: 20)
                    : null,
              ),
              const SizedBox(height: 24),
              _sectionHeader('Account'),
              _settingsTile(
                icon: Icons.logout_rounded,
                title: 'Sign out',
                subtitle: 'Disconnect Gmail',
                onTap: _logout,
              ),
              const SizedBox(height: 24),
              _sectionHeader('Notifications'),
              _toggleTile(
                icon: Icons.notifications_rounded,
                title: 'Budget alerts',
                subtitle: 'Get notified when approaching budget limits',
                value: _budgetAlerts,
                onChanged: (value) async {
                  await _notificationService.setBudgetAlertsEnabled(value);
                  setState(() => _budgetAlerts = value);
                },
              ),
              _toggleTile(
                icon: Icons.calendar_today_rounded,
                title: 'Weekly summary',
                subtitle: 'Receive weekly spending summary',
                value: _weeklySummary,
                onChanged: (value) async {
                  await _notificationService.setWeeklySummaryEnabled(value);
                  setState(() => _weeklySummary = value);
                },
              ),
              const SizedBox(height: 24),
              _sectionHeader('Data'),
              _settingsTile(
                icon: Icons.download_rounded,
                title: 'Export transactions',
                subtitle: 'Download as CSV file',
                onTap: _exporting ? null : () => _exportData('transactions'),
                trailing: _exporting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
              ),
              _settingsTile(
                icon: Icons.picture_as_pdf_rounded,
                title: 'Export report',
                subtitle: 'Download as PDF',
                onTap: _exporting ? null : () => _exportData('report'),
              ),
              _settingsTile(
                icon: Icons.refresh_rounded,
                title: 'Reset onboarding',
                subtitle: 'Re-enter Gemini key and setup',
                onTap: _resetOnboarding,
              ),
              const SizedBox(height: 32),
              _sectionHeader('Developer'),
              _settingsTile(
                icon: Icons.bug_report_outlined,
                title: 'Debug logs',
                subtitle: 'View and export detailed logs',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const DebugLogsScreen()),
                  );
                },
              ),
              const SizedBox(height: 32),
              _sectionHeader('About'),
              Center(
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Image.asset(
                      'assets/images/logo.png',
                      width: 72,
                      height: 72,
                      errorBuilder: (_, __, ___) => Icon(Icons.account_balance_wallet_rounded, size: 72, color: AppColors.primary),
                    ),
                    const SizedBox(height: 8),
                    Text('FinPulse', style: AppTextStyles.heading3),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: () => launchUrl(Uri.parse('https://sachinsirohi.com')),
                      child: Text(
                        'by Sachinsirohi.com',
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Version 1.0.0', style: AppTextStyles.caption),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              AppWidgets.brandingFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: EdgeInsets.only(
        top: AppSpacing.sm,
        bottom: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
          ),
          SizedBox(width: AppSpacing.sm),
          Text(
            title,
            style: AppTextStyles.heading3.copyWith(fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, color: AppColors.primary, size: 20),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTextStyles.bodyBold),
                      Text(subtitle, style: AppTextStyles.caption),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing
                else if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textTertiary,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.bodyBold),
                    Text(subtitle, style: AppTextStyles.caption),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                activeColor: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refreshRates() async {
    setState(() => _refreshingRates = true);
    try {
      final ok = await CurrencyService().forceRefreshRates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? 'Rates updated' : 'Could not refresh rates (check connection)')),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshingRates = false);
    }
  }

  Future<void> _exportData(String type) async {
    setState(() => _exporting = true);
    try {
      if (type == 'transactions') {
        final path = await _exportService.exportTransactionsToCSV();
        await _exportService.shareCSV(path);
      } else if (type == 'report') {
        // Gather data for report
        final now = DateTime.now();
        final start = DateTime(now.year, now.month - 6, 1);
        final transactions = await _exportService.exportTransactionsToCSV(dateFrom: start, dateTo: now);
        await _exportService.shareCSV(transactions);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Export ready for sharing')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
