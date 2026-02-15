import 'package:flutter/material.dart';
import '../../models/ai_provider_config.dart';
import '../../services/app_state_service.dart';
import '../../theme/app_theme.dart';
import 'onboarding_scaffold.dart';
import 'ai_config_screen.dart';

/// Onboarding step: Choose AI provider
class AIProviderSelectScreen extends StatefulWidget {
  const AIProviderSelectScreen({super.key});

  @override
  State<AIProviderSelectScreen> createState() => _AIProviderSelectScreenState();
}

class _AIProviderSelectScreenState extends State<AIProviderSelectScreen> {
  AIProvider _selectedProvider = AIProvider.gemini;
  final AppStateService _appState = AppStateService();

  Future<void> _continue() async {
    await _appState.setOnboardingStep(3); // AI config is step 3
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => AIConfigScreen(provider: _selectedProvider),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      currentStep: 2,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Continue',
      onContinue: _continue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Choose AI Provider', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            'Select the AI service you want to use for analyzing your statements.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 32),
          ...AIProvider.values.map((provider) => _buildProviderCard(provider)),
        ],
      ),
    );
  }

  Widget _buildProviderCard(AIProvider provider) {
    final isSelected = _selectedProvider == provider;
    final isRecommended = provider == AIProvider.gemini;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? AppColors.primary : AppColors.border,
          width: isSelected ? 2 : 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                )
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _selectedProvider = provider),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? AppColors.primary : AppColors.textTertiary,
                      width: 2,
                    ),
                    color: isSelected ? AppColors.primary : Colors.transparent,
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            provider.displayName,
                            style: AppTextStyles.bodyBold.copyWith(
                              color: isSelected ? AppColors.primary : AppColors.textPrimary,
                            ),
                          ),
                          if (isRecommended) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.success.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'RECOMMENDED',
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        provider.description,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildProviderDetails(provider),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProviderDetails(AIProvider provider) {
    final details = <String>[];

    switch (provider) {
      case AIProvider.gemini:
        details.addAll(['Free tier available', 'Good for beginners', 'Fast responses']);
        break;
      case AIProvider.openai:
        details.addAll(['GPT-4 quality', 'Paid service', 'Excellent accuracy']);
        break;
      case AIProvider.claude:
        details.addAll(['High quality', 'Paid service', 'Good for complex analysis']);
        break;
      case AIProvider.groq:
        details.addAll(['Lightning fast', 'Affordable', 'Open source models']);
        break;
      case AIProvider.ollama:
        details.addAll(['100% Private', 'Free', 'Runs on your device/network']);
        break;
      case AIProvider.customOpenAI:
        details.addAll(['Self-hosted option', 'Full control', 'Requires setup']);
        break;
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: details
          .map(
            (detail) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.textTertiary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                detail,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
