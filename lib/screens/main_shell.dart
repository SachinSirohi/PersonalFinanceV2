import 'package:flutter/material.dart';

import '../services/gmail_service.dart';
import '../services/password_storage_service.dart';
import '../theme/app_theme.dart';
import 'add_transaction_screen.dart';
import 'analytics_hub_screen.dart';
import 'dashboard_screen.dart';
import 'manage_accounts_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

/// Bottom navigation shell: Home, Accounts, Analytics, Settings.
class MainShell extends StatefulWidget {
  final GmailService gmailService;
  final PasswordStorageService passwordStorage;

  const MainShell({
    super.key,
    required this.gmailService,
    required this.passwordStorage,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  final GlobalKey<DashboardScreenState> _dashboardKey = GlobalKey<DashboardScreenState>();

  static const List<_NavItem> _tabs = [
    _NavItem(icon: Icons.home_rounded, label: 'Home'),
    _NavItem(icon: Icons.account_balance_rounded, label: 'Accounts'),
    _NavItem(icon: Icons.analytics_rounded, label: 'Analytics'),
    _NavItem(icon: Icons.settings_rounded, label: 'Settings'),
  ];

  void _openSearch() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));
  }

  void _openAddTransaction() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AddTransactionScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(
            key: _dashboardKey,
            gmailService: widget.gmailService,
            passwordStorage: widget.passwordStorage,
          ),
          ManageAccountsScreen(
            gmailService: widget.gmailService,
            passwordStorage: widget.passwordStorage,
            onOpenDashboard: () => setState(() => _currentIndex = 0),
          ),
          const AnalyticsHubScreen(),
          SettingsScreen(
            gmailService: widget.gmailService,
            passwordStorage: widget.passwordStorage,
          ),
        ],
      ),
      floatingActionButton: _currentIndex == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'search',
                  onPressed: _openSearch,
                  backgroundColor: AppColors.surface,
                  child: const Icon(Icons.search_rounded, color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                FloatingActionButton(
                  heroTag: 'add',
                  onPressed: _openAddTransaction,
                  backgroundColor: AppColors.primary,
                  child: const Icon(Icons.add_rounded),
                ),
              ],
            )
          : null,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(color: AppColors.border, width: 1),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_tabs.length, (index) {
                final item = _tabs[index];
                final selected = _currentIndex == index;
                return InkWell(
                  onTap: () {
                    setState(() => _currentIndex = index);
                    // Refresh dashboard when switching to Home tab
                    if (index == 0) {
                      _dashboardKey.currentState?.refresh();
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.icon,
                          size: 26,
                          color: selected ? AppColors.primary : AppColors.textTertiary,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                            color: selected ? AppColors.primary : AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}
