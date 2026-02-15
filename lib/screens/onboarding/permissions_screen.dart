import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/app_state_service.dart';
import '../../theme/app_theme.dart';
import '../login_screen.dart';
import 'onboarding_scaffold.dart';

/// Onboarding step 5: request notification and storage permissions.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  bool _notificationGranted = false;
  bool _storageGranted = false;

  Future<void> _requestNotification() async {
    final status = await Permission.notification.request();
    if (mounted) setState(() => _notificationGranted = status.isGranted);
  }

  Future<void> _requestStorage() async {
    final status = await Permission.storage.request();
    if (mounted) setState(() => _storageGranted = status.isGranted);
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      currentStep: 3,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Continue',
      onContinue: () {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen(isOnboarding: true)),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Permissions', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            'Optional: allow notifications and storage for the best experience.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          _PermissionCard(
            icon: Icons.notifications_rounded,
            title: 'Notifications',
            subtitle: 'Get alerts for budget limits and new statements',
            granted: _notificationGranted,
            onTap: _requestNotification,
          ),
          const SizedBox(height: 12),
          _PermissionCard(
            icon: Icons.folder_rounded,
            title: 'Files & storage',
            subtitle: 'Store extracted data locally',
            granted: _storageGranted,
            onTap: _requestStorage,
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final VoidCallback onTap;

  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: granted ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: granted ? AppColors.success : AppColors.primary, size: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.bodyBold),
                    Text(subtitle, style: AppTextStyles.caption),
                  ],
                ),
              ),
              if (granted) const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 28),
              if (!granted)
                TextButton(
                  onPressed: onTap,
                  child: const Text('Allow'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
