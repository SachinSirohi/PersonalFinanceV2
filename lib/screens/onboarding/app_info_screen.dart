import 'package:flutter/material.dart';

import '../../services/app_state_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_widgets.dart';
import 'ai_provider_select_screen.dart';
import 'onboarding_scaffold.dart';

/// Onboarding step 3: app info and feature highlights.
class AppInfoScreen extends StatelessWidget {
  const AppInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      currentStep: 1,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Continue',
      onContinue: () {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const AIProviderSelectScreen()),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Welcome to FinPulse', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            'Your finances, one pulse away.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 32),
          _FeatureCard(
            icon: Icons.mail_outline_rounded,
            title: 'Auto-extract statements',
            subtitle: 'Connect Gmail and we\'ll pull bank statements from your inbox.',
          ),
          const SizedBox(height: 12),
          _FeatureCard(
            icon: Icons.psychology_rounded,
            title: 'AI-powered categorization',
            subtitle: 'Choose your AI provider: Gemini, OpenAI, Claude, Ollama, or self-hosted.',
          ),
          const SizedBox(height: 12),
          _FeatureCard(
            icon: Icons.dashboard_rounded,
            title: 'Complete dashboard',
            subtitle: 'Net worth, budgets, spending trends, and insights in one place.',
          ),
          const SizedBox(height: 32),
          Center(
            child: Text(
              'by Sachinsirohi.com',
              style: AppTextStyles.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _FeatureCard({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppWidgets.cardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.primary, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold),
                const SizedBox(height: 4),
                Text(subtitle, style: AppTextStyles.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
